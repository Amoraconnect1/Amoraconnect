-- Public-safe feature availability and owner-controlled maintenance mode.
-- This migration is for the isolated development database only.
begin;

alter table public.amora_global_settings
  drop constraint if exists amora_global_settings_setting_key_check;
alter table public.amora_global_settings
  add constraint amora_global_settings_setting_key_check
  check (setting_key in (
    'discover_enabled','moments_enabled','communities_enabled',
    'group_dates_enabled','events_enabled','music_enabled',
    'premium_memberships_enabled','maintenance_mode'
  ));

create or replace function public.admin_set_global_settings(p_settings jsonb)
returns void
language plpgsql security definer set search_path=''
as $$
declare entry record;
begin
 if not public.is_amora_admin() then
  raise exception 'Owner administrator access required' using errcode='42501';
 end if;
 if p_settings is null or jsonb_typeof(p_settings)<>'object' then
  raise exception 'Settings must be a JSON object';
 end if;
 if (select count(*) from jsonb_each(p_settings))>8 then
  raise exception 'Too many settings supplied';
 end if;
 for entry in select key,value from jsonb_each(p_settings) loop
  if entry.key not in (
    'discover_enabled','moments_enabled','communities_enabled',
    'group_dates_enabled','events_enabled','music_enabled',
    'premium_memberships_enabled','maintenance_mode'
  ) or jsonb_typeof(entry.value)<>'boolean' then
    raise exception 'Invalid setting: %',entry.key;
  end if;
  insert into public.amora_global_settings(setting_key,setting_value,updated_by,updated_at)
  values(entry.key,(entry.value #>> '{}')::boolean,(select auth.uid()),now())
  on conflict(setting_key) do update
    set setting_value=excluded.setting_value,updated_by=excluded.updated_by,updated_at=now();
 end loop;
end;
$$;
revoke all on function public.admin_set_global_settings(jsonb) from public,anon;
grant execute on function public.admin_set_global_settings(jsonb) to authenticated;

create or replace function public.get_amora_public_settings()
returns jsonb
language sql stable security definer set search_path=''
as $$
 select jsonb_build_object(
  'discover_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='discover_enabled'),true),
  'moments_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='moments_enabled'),true),
  'communities_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='communities_enabled'),true),
  'group_dates_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='group_dates_enabled'),true),
  'events_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='events_enabled'),true),
  'music_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='music_enabled'),true),
  'premium_memberships_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='premium_memberships_enabled'),true),
  'maintenance_mode',coalesce((select setting_value from public.amora_global_settings where setting_key='maintenance_mode'),false)
 );
$$;
revoke all on function public.get_amora_public_settings() from public;
grant execute on function public.get_amora_public_settings() to anon,authenticated;

commit;
