-- Notification grouping and quiet-hours preferences.
-- Pre-launch only: validate in a separate development database before launch.

begin;

alter table public.member_notification_preferences
  add column if not exists group_notifications boolean not null default true,
  add column if not exists quiet_hours_enabled boolean not null default false,
  add column if not exists quiet_hours_start time not null default time '22:00',
  add column if not exists quiet_hours_end time not null default time '08:00',
  add column if not exists quiet_hours_timezone text not null default 'UTC';

alter table public.member_notification_preferences
  drop constraint if exists member_notification_preferences_quiet_hours_timezone_check;
alter table public.member_notification_preferences
  add constraint member_notification_preferences_quiet_hours_timezone_check
  check (length(quiet_hours_timezone) between 1 and 64);

alter table public.member_notification_preferences
  drop constraint if exists member_notification_preferences_quiet_hours_distinct_check;
alter table public.member_notification_preferences
  add constraint member_notification_preferences_quiet_hours_distinct_check
  check (quiet_hours_start <> quiet_hours_end);

create or replace function private.amora_notification_quiet_hours(p_user_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  preference record;
  local_clock time;
begin
  select quiet_hours_enabled, quiet_hours_start, quiet_hours_end, quiet_hours_timezone
    into preference
  from public.member_notification_preferences
  where user_id = p_user_id;

  if not found or preference.quiet_hours_enabled is not true then
    return false;
  end if;

  if exists (select 1 from pg_catalog.pg_timezone_names where name = preference.quiet_hours_timezone) then
    local_clock := (now() at time zone preference.quiet_hours_timezone)::time;
  else
    local_clock := (now() at time zone 'UTC')::time;
  end if;

  if preference.quiet_hours_start < preference.quiet_hours_end then
    return local_clock >= preference.quiet_hours_start
       and local_clock < preference.quiet_hours_end;
  end if;

  return local_clock >= preference.quiet_hours_start
      or local_clock < preference.quiet_hours_end;
end;
$function$;

revoke all on function private.amora_notification_quiet_hours(uuid)
  from public, anon, authenticated;

create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    (case
      when p_type = 'new_match' then coalesce(
        (select pref.likes_matches from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      when p_type = 'new_message' then coalesce(
        (select pref.messages from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      when p_type in ('moment_like','moment_comment') then coalesce(
        (select pref.moments from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      when p_type in ('community_post','event_rsvp','event_cancelled') then coalesce(
        (select pref.community_activity from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      when p_type = 'music_share' then coalesce(
        (select pref.music_discovery from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      else true
    end)
    and case
      when p_type in (
        'new_match','new_message','moment_like','moment_comment',
        'community_post','event_rsvp','event_cancelled','music_share'
      ) then not private.amora_notification_quiet_hours(p_user_id)
      else true
    end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text)
  from public, anon, authenticated;

commit;
