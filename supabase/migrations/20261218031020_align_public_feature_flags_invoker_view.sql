-- Production remediation: match the reviewed invoker-safe feature-flags view contract.
-- Applied to production as 20261218031020_align_public_feature_flags_invoker_view.

drop policy if exists "Public can read Amora feature settings" on public.amora_global_settings;
drop policy if exists "amora_public_settings_read" on public.amora_global_settings;
create policy "amora_public_settings_read"
on public.amora_global_settings
for select
to anon, authenticated
using (setting_key = any (array[
  'discover_enabled',
  'moments_enabled',
  'communities_enabled',
  'group_dates_enabled',
  'events_enabled',
  'music_enabled',
  'premium_memberships_enabled',
  'maintenance_mode'
]::text[]));

revoke select on table public.amora_global_settings from anon, authenticated;
grant select (setting_key, setting_value) on table public.amora_global_settings to anon, authenticated;

create or replace view public.amora_public_feature_flags
with (security_invoker = true)
as
select setting_key, setting_value
from public.amora_global_settings
where setting_key = any (array[
  'discover_enabled',
  'moments_enabled',
  'communities_enabled',
  'group_dates_enabled',
  'events_enabled',
  'music_enabled',
  'premium_memberships_enabled',
  'maintenance_mode'
]::text[]);

grant select on public.amora_public_feature_flags to anon, authenticated;

create or replace function public.get_amora_public_settings()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $function$
 select jsonb_build_object(
  'discover_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='discover_enabled'),true),
  'moments_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='moments_enabled'),true),
  'communities_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='communities_enabled'),true),
  'group_dates_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='group_dates_enabled'),true),
  'events_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='events_enabled'),true),
  'music_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='music_enabled'),true),
  'premium_memberships_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='premium_memberships_enabled'),true),
  'maintenance_mode',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='maintenance_mode'),false)
 );
$function$;
grant execute on function public.get_amora_public_settings() to anon, authenticated, service_role;
