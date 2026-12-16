-- DRAFT ONLY — do not run until reviewed and placed in the production migration sequence.
-- Purpose: unblock non-match notification events without weakening recipient ownership.
-- Apply BEFORE installing any non-match notification triggers.
begin;

do $$
begin
  if to_regclass('public.notifications') is null then
    raise exception 'public.notifications is missing; aborting notification compatibility patch';
  end if;
end;
$$;

-- Match-linked notices continue to use match_id. Moment/community/event/music
-- notices are linked by their own nullable foreign-key columns instead.
alter table public.notifications
  alter column match_id drop not null;

-- The base schema allowed only new_match, but later source migrations emit
-- these additional types. Keep the type domain explicit and finite.
alter table public.notifications
  drop constraint if exists notifications_type_check;

alter table public.notifications
  add constraint notifications_type_check
  check (type = any (array[
    'new_match',
    'new_message',
    'moment_like',
    'moment_comment',
    'community_post',
    'event_rsvp',
    'event_cancelled',
    'music_share'
  ]::text[]));

commit;

-- Source inventory completed 2026-12-16: all 80 post-baseline SQL migrations and all six Edge Function entry points were checked.
-- The current SQL producers emit exactly the eight types listed above; Edge Functions consume notifications but do not insert them.
-- send-push-notification has future routing branches for community_join/group_* types, but no current producer emits them.
-- Pre-deployment checks still required:
-- 1. Re-run the producer scan if notification-producing client/server code changes before rollout.
-- 2. Confirm the event-specific columns/FKs and partial unique indexes are created
--    by the subsequent ordered migrations before their triggers are enabled.
-- 3. Verify existing rows all satisfy the new type constraint.
-- 4. Exercise each notification trigger in a disposable test database before production.
