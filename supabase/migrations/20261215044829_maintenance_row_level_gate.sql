-- When maintenance is enabled, deny authenticated member access to every RLS-protected
-- public table. Owner RPCs continue to work; service_role Edge Functions bypass RLS.
begin;

create or replace function public.is_amora_feature_enabled(p_feature text)
returns boolean
language sql stable security definer set search_path=''
as $$
 select case
  when p_feature not in (
   'discover_enabled','moments_enabled','communities_enabled',
   'group_dates_enabled','events_enabled','music_enabled',
   'premium_memberships_enabled','maintenance_mode'
  ) then false
  else coalesce((
   select s.setting_value from public.amora_global_settings s
   where s.setting_key=p_feature
  ), p_feature <> 'maintenance_mode')
 end;
$$;
revoke all on function public.is_amora_feature_enabled(text) from public,anon;
grant execute on function public.is_amora_feature_enabled(text) to authenticated,service_role;

create or replace function public.is_amora_app_available()
returns boolean
language sql stable security definer set search_path=''
as $$
 select public.is_amora_admin()
     or not public.is_amora_feature_enabled('maintenance_mode');
$$;
revoke all on function public.is_amora_app_available() from public,anon;
grant execute on function public.is_amora_app_available() to authenticated,service_role;

do $$
declare item record;
begin
 for item in
  select c.relname as table_name
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r' and c.relrowsecurity
 loop
  execute format('drop policy if exists amora_maintenance_gate on public.%I',item.table_name);
  execute format(
   'create policy amora_maintenance_gate on public.%I as restrictive for all to authenticated using (public.is_amora_app_available()) with check (public.is_amora_app_available())',
   item.table_name
  );
 end loop;
end;
$$;

commit;
