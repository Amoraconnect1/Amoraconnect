-- AmoraConnect production existing-routine reconciliation — DRAFT ONLY.
-- Reconcile current production SECURITY DEFINER wrappers with the reviewed
-- development invoker/helper design. Requires a production-shaped clone first.
-- Do not execute against production as a standalone patch.

begin;

do $preflight$
begin
  if to_regclass('public.user_blocks') is null then
    raise exception 'Missing prerequisite table public.user_blocks';
  end if;
  if to_regclass('public.amora_global_settings') is null then
    raise exception 'Missing prerequisite table public.amora_global_settings';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='amora_global_settings'
      and column_name in ('setting_key','setting_value')
    group by table_name having count(*)=2
  ) then
    raise exception 'amora_global_settings is missing allowlisted settings columns';
  end if;
  if not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relname='amora_global_settings'
      and c.relkind in ('r','p') and c.relrowsecurity
  ) then
    raise exception 'amora_global_settings must have RLS enabled before exposing allowlisted flags';
  end if;
  if to_regprocedure('public.are_users_blocked(uuid,uuid)') is null then
    raise exception 'Expected production public.are_users_blocked(uuid,uuid)';
  end if;
  if to_regprocedure('public.get_amora_public_settings()') is null then
    raise exception 'Expected production public.get_amora_public_settings()';
  end if;
end;
$preflight$;

-- Match the source private helper: only a caller who is one of the two
-- supplied users may check whether those two users have blocked each other.
create or replace function private.are_users_blocked(user_one uuid, user_two uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
begin
  if user_one is null or user_two is null then
    raise exception 'Two member IDs are required.' using errcode = '22023';
  end if;
  if user_one = user_two then
    return false;
  end if;
  if (select auth.uid()) is null
     or ((select auth.uid()) <> user_one and (select auth.uid()) <> user_two) then
    raise exception 'You may only check block status involving your own account.' using errcode = '42501';
  end if;
  return exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = user_one and b.blocked_user_id = user_two)
       or (b.blocker_id = user_two and b.blocked_user_id = user_one)
  );
end;
$function$;

revoke all on schema private from public, anon;
grant usage on schema private to authenticated;
revoke all on function private.are_users_blocked(uuid,uuid) from public, anon, service_role;
grant execute on function private.are_users_blocked(uuid,uuid) to authenticated;

-- Preserve the public RPC signature but make it an invoker wrapper. The
-- private helper validates that the caller is a participant in the pair.
create or replace function public.are_users_blocked(user_one uuid, user_two uuid)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $function$
  select private.are_users_blocked(user_one,user_two);
$function$;
revoke all on function public.are_users_blocked(uuid,uuid) from public, anon, service_role;
grant execute on function public.are_users_blocked(uuid,uuid) to authenticated;

-- Public settings must expose only the eight approved booleans through an
-- invoker-secure view and an allowlist RLS policy, never a SECURITY DEFINER
-- read of the entire settings table.
-- Expose only the allowlisted settings columns to API roles. The settings
-- write path remains server/admin controlled through the existing RPC.
revoke all on table public.amora_global_settings from public, anon, authenticated, service_role;
grant select (setting_key,setting_value)
  on public.amora_global_settings to anon, authenticated, service_role;

drop policy if exists amora_maintenance_gate on public.amora_global_settings;
drop policy if exists amora_public_settings_read on public.amora_global_settings;
create policy amora_public_settings_read
on public.amora_global_settings
for select to anon, authenticated
using (setting_key in (
  'discover_enabled','moments_enabled','communities_enabled',
  'group_dates_enabled','events_enabled','music_enabled',
  'premium_memberships_enabled','maintenance_mode'
));

create or replace view public.amora_public_feature_flags
with (security_invoker=true)
as
select setting_key,setting_value
from public.amora_global_settings
where setting_key in (
  'discover_enabled','moments_enabled','communities_enabled',
  'group_dates_enabled','events_enabled','music_enabled',
  'premium_memberships_enabled','maintenance_mode'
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
revoke all on function public.get_amora_public_settings() from public;
grant execute on function public.get_amora_public_settings() to anon, authenticated, service_role;

commit;

-- Staging verification:
-- 1. anon/authenticated can read only the eight allowlisted key/value pairs
--    through amora_public_feature_flags and get_amora_public_settings().
-- 2. Direct reads of non-allowlisted settings remain denied.
-- 3. public.are_users_blocked() rejects anon and callers not in the supplied pair.
-- 4. private.are_users_blocked() is executable only by authenticated callers
--    and is guarded by the participant check.
-- 5. get_amora_public_settings() is SECURITY INVOKER with empty search_path.
