-- Owner-managed central Amora platform feature settings.
-- Feature flags are stored centrally; application/server enforcement is a separate required launch task.
-- Stage on amora-prelaunch. Apply only to an isolated development database.
begin;
create table if not exists public.amora_global_settings (
 setting_key text primary key check(setting_key in (
  'discover_enabled','moments_enabled','communities_enabled','group_dates_enabled',
  'events_enabled','music_enabled','premium_memberships_enabled'
 )),
 setting_value boolean not null default true,
 updated_by uuid not null references auth.users(id) on delete restrict,
 updated_at timestamptz not null default now()
);
alter table public.amora_global_settings enable row level security;
revoke all on public.amora_global_settings from public,anon,authenticated;
grant all on public.amora_global_settings to service_role;

create or replace function public.admin_get_global_settings()
returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare result jsonb;
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 select coalesce(jsonb_object_agg(setting_key,setting_value),'{}'::jsonb) into result from public.amora_global_settings;
 return result;
end;
$$;
revoke all on function public.admin_get_global_settings() from public,anon;
grant execute on function public.admin_get_global_settings() to authenticated;

create or replace function public.admin_set_global_settings(p_settings jsonb)
returns void
language plpgsql security definer set search_path=''
as $$
declare entry record;
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_settings is null or jsonb_typeof(p_settings)<>'object' then raise exception 'Settings must be a JSON object'; end if;
 if (select count(*) from jsonb_each(p_settings))>7 then raise exception 'Too many settings supplied'; end if;
 for entry in select key,value from jsonb_each(p_settings) loop
  if entry.key not in ('discover_enabled','moments_enabled','communities_enabled','group_dates_enabled','events_enabled','music_enabled','premium_memberships_enabled')
     or jsonb_typeof(entry.value)<>'boolean' then
    raise exception 'Invalid setting: %',entry.key;
  end if;
  insert into public.amora_global_settings(setting_key,setting_value,updated_by,updated_at)
  values(entry.key,(entry.value #>> '{}')::boolean,(select auth.uid()),now())
  on conflict(setting_key) do update set setting_value=excluded.setting_value,updated_by=excluded.updated_by,updated_at=now();
 end loop;
end;
$$;
revoke all on function public.admin_set_global_settings(jsonb) from public,anon;
grant execute on function public.admin_set_global_settings(jsonb) to authenticated;
commit;
