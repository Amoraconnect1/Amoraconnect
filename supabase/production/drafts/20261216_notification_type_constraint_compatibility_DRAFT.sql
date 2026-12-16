-- AmoraConnect production notification type compatibility — DRAFT ONLY.
-- The current production and development notifications_type_check permits only
-- new_match, but checked-in event triggers insert seven additional event types.
-- Apply after the notifications table/schema is ready, but BEFORE any event-producer trigger is installed or enabled. Run before candidate bundle 02 as a whole.

begin;

do $preflight$
declare
  v_types text[];
begin
  if to_regclass('public.notifications') is null then
    raise exception 'public.notifications is missing';
  end if;
  select array_agg(distinct type order by type) into v_types
  from public.notifications;
  if exists (
    select 1 from unnest(coalesce(v_types,array[]::text[])) as existing_type
    where existing_type not in (
      'new_match','new_message','moment_like','moment_comment',
      'community_post','event_rsvp','event_cancelled','music_share'
    )
  ) then
    raise exception 'Unexpected existing notification type; review before replacing CHECK';
  end if;
end;
$preflight$;

alter table public.notifications
  drop constraint if exists notifications_type_check;

alter table public.notifications
  add constraint notifications_type_check
  check (type in (
    'new_match',
    'new_message',
    'moment_like',
    'moment_comment',
    'community_post',
    'event_rsvp',
    'event_cancelled',
    'music_share'
  ));

commit;

-- Verification: every type emitted by the current event-trigger source is
-- accepted, unknown types are rejected, and all existing rows remain valid.
