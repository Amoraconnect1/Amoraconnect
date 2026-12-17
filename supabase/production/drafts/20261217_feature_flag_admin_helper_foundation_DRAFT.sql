-- AMORA GROUP 1 — PRODUCTION FEATURE-FLAG / ADMIN HELPER FOUNDATION
-- DRAFT ONLY — DO NOT EXECUTE AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Built against the live production baseline checked 2026-12-17:
--   public.amora_global_settings exists with setting_key text,
--   setting_value boolean, updated_by uuid, updated_at timestamptz.
--   public.amora_admins and public.amora_public_feature_flags are absent.
--   is_amora_admin(), is_amora_feature_enabled(text), and
--   is_amora_app_available() are absent.
--
-- This is intentionally only the helper foundation. It does NOT seed an owner
-- admin account, create the missing admin/support tables, or apply the
-- feature/maintenance restrictive policies. Those require their own reviewed
-- migration wave and an explicit verified owner account bootstrap.
--
-- Preconditions for isolated staging:
--   1. Confirm the exact amora_global_settings columns and key constraints.
--   2. Confirm no concurrent release migration creates amora_admins or the view.
--   3. Confirm the intended owner Auth user exists before the separate admin
--      bootstrap step. Never guess or hardcode an Auth UUID in this migration.
--   4. Run anonymous/authenticated/service_role view tests and function ACL tests.
--   5. Confirm maintenance banner reads remain available while member tables
--      are gated; do not put the maintenance gate on amora_global_settings.
--
-- Admin bootstrap remains a separate controlled step after owner identity
-- verification. An empty amora_admins table intentionally means nobody is admin.

begin;

create table if not exists public.amora_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.amora_admins enable row level security;
revoke all on public.amora_admins from public, anon, authenticated;
grant select, insert, update, delete on public.amora_admins to service_role;

create or replace function public.is_amora_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.amora_admins a
    where a.user_id = (select auth.uid())
  );
$function$;

revoke all on function public.is_amora_admin() from public, anon;
grant execute on function public.is_amora_admin() to authenticated, service_role;

create or replace function public.is_amora_feature_enabled(p_feature text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select case
    when p_feature is null or p_feature not in (
      'discover_enabled',
      'moments_enabled',
      'communities_enabled',
      'group_dates_enabled',
      'events_enabled',
      'music_enabled',
      'premium_memberships_enabled',
      'maintenance_mode'
    ) then false
    else coalesce(
      (
        select s.setting_value
        from public.amora_global_settings s
        where s.setting_key = p_feature
      ),
      p_feature <> 'maintenance_mode'
    )
  end;
$function$;

revoke all on function public.is_amora_feature_enabled(text) from public, anon;
grant execute on function public.is_amora_feature_enabled(text) to authenticated, service_role;

create or replace function public.is_amora_app_available()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select public.is_amora_admin()
      or not public.is_amora_feature_enabled('maintenance_mode');
$function$;

revoke all on function public.is_amora_app_available() from public, anon;
grant execute on function public.is_amora_app_available() to authenticated, service_role;

-- Expose only the eight public boolean settings. The view runs with caller
-- privileges, so the base-table column grants and allowlist RLS policy are
-- required and must be installed before the public RPC is switched to invoker.
grant select (setting_key, setting_value)
  on public.amora_global_settings to anon, authenticated;
grant select on public.amora_global_settings to service_role;

drop policy if exists amora_public_settings_read on public.amora_global_settings;
create policy amora_public_settings_read
  on public.amora_global_settings
  for select to anon, authenticated
  using (
    setting_key in (
      'discover_enabled',
      'moments_enabled',
      'communities_enabled',
      'group_dates_enabled',
      'events_enabled',
      'music_enabled',
      'premium_memberships_enabled',
      'maintenance_mode'
    )
  );

create or replace view public.amora_public_feature_flags
with (security_invoker = true)
as
select setting_key, setting_value
from public.amora_global_settings
where setting_key in (
  'discover_enabled',
  'moments_enabled',
  'communities_enabled',
  'group_dates_enabled',
  'events_enabled',
  'music_enabled',
  'premium_memberships_enabled',
  'maintenance_mode'
);

revoke all on public.amora_public_feature_flags from public;
grant select on public.amora_public_feature_flags to anon, authenticated, service_role;

create or replace function public.get_amora_public_settings()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $function$
  select jsonb_build_object(
    'discover_enabled', coalesce((select setting_value from public.amora_public_feature_flags where setting_key='discover_enabled'), true),
    'moments_enabled', coalesce((select setting_value from public.amora_public_feature_flags where setting_key='moments_enabled'), true),
    'communities_enabled', coalesce((select setting_value from public.amora_public_feature_flags where setting_key='communities_enabled'), true),
    'group_dates_enabled', coalesce((select setting_value from public.amora_public_feature_flags where setting_key='group_dates_enabled'), true),
    'events_enabled', coalesce((select setting_value from public.amora_public_feature_flags where setting_key='events_enabled'), true),
    'music_enabled', coalesce((select setting_value from public.amora_public_feature_flags where setting_key='music_enabled'), true),
    'premium_memberships_enabled', coalesce((select setting_value from public.amora_public_feature_flags where setting_key='premium_memberships_enabled'), true),
    'maintenance_mode', coalesce((select setting_value from public.amora_public_feature_flags where setting_key='maintenance_mode'), false)
  );
$function$;

revoke all on function public.get_amora_public_settings() from public;
grant execute on function public.get_amora_public_settings() to anon, authenticated, service_role;

commit;

-- STAGING ASSERTIONS (run only after applying this draft to disposable staging):
-- 1. amora_admins exists, has RLS enabled, and has no anon/authenticated table grants.
-- 2. is_amora_admin() is SECURITY DEFINER with empty search_path; anon cannot execute.
-- 3. is_amora_feature_enabled(text) and is_amora_app_available() are SECURITY
--    DEFINER with empty search_path; only authenticated/service_role can execute.
-- 4. amora_public_feature_flags has security_invoker=true and exposes only 8 keys.
-- 5. anon/authenticated can read only the 8 allowlisted key/value pairs through
--    the invoker view; direct access to updated_by/updated_at is denied.
-- 6. get_amora_public_settings() works for anon, authenticated and service_role
--    and is SECURITY INVOKER (not SECURITY DEFINER).
-- 7. Missing feature keys use source-compatible defaults; maintenance defaults false.
-- 8. Admin status remains false for every account until the separate verified
--    owner bootstrap inserts the approved Auth user ID.
