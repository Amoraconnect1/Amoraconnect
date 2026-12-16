-- AMORA GROUP 1 — SPEED DATING FEATURE-OFF / MAINTENANCE DRAIN
-- DRAFT ONLY. DO NOT RUN AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Policy decision:
--   * Turning Discover off or enabling maintenance stops new queue joins.
--   * A session that was already created is allowed to finish/expire normally.
--   * Participants may still read status, finish the active call, and submit their
--     Like/Pass decision during the existing decision window.
--   * Existing queued users are removed from the queue and receive "unavailable"
--     unless a previous terminal session result should be displayed.
--   * Realtime signaling remains available only to the two authenticated session
--     participants while that session is active and neither has blocked the other.
-- This avoids stranding people mid-call while ensuring no new sessions are created.
--
-- join_amora_speed_date_queue() already enforces both app availability and
-- discover_enabled in 20261215214357_add_secure_speed_dating_sessions.sql.
-- finish_amora_speed_date() and respond_amora_speed_date() intentionally remain
-- usable for existing sessions under the drain policy above.
--
-- This patch replaces only get_amora_speed_date_status() so queued users are
-- removed when the feature is disabled, without hiding or terminating an existing
-- active/awaiting-decision/terminal session.
--
-- Preconditions:
--   1. Confirm the exact current function signature and grants in target catalog.
--   2. Confirm user_blocks, profiles and both speed-date tables exist.
--   3. Confirm is_amora_app_available() and is_amora_feature_enabled(text) definitions.
--   4. Test both feature-off transitions and concurrent queue/session state in an
--      isolated database before considering any deployment.

begin;

create or replace function public.get_amora_speed_date_status()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_partner uuid;
  v_partner_name text;
  v_partner_avatar text;
  v_has_session boolean := false;
begin
  if v_user is null then
    raise exception 'Please sign in first.';
  end if;

  -- A block always cancels the pair's active or decision-pending session.
  update public.amora_speed_date_sessions s
  set status='cancelled', decision_expires_at=null
  where s.status in ('active','awaiting_decision')
    and (s.participant_a=v_user or s.participant_b=v_user)
    and exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=s.participant_a and b.blocked_user_id=s.participant_b)
         or (b.blocker_id=s.participant_b and b.blocked_user_id=s.participant_a)
    );

  -- Natural call end starts the decision window.
  update public.amora_speed_date_sessions
  set status='awaiting_decision', decision_expires_at=now()+interval '2 minutes'
  where status='active' and ends_at<=now()
    and (participant_a=v_user or participant_b=v_user);

  update public.amora_speed_date_sessions
  set status='expired'
  where status='awaiting_decision' and decision_expires_at<=now()
    and (participant_a=v_user or participant_b=v_user);

  select * into v_session
  from public.amora_speed_date_sessions s
  where s.participant_a=v_user or s.participant_b=v_user
  order by s.created_at desc
  limit 1;
  v_has_session := found;

  -- Existing sessions drain even after maintenance or Discover is switched off.
  if v_has_session and v_session.status in ('active','awaiting_decision') then
    v_partner := case
      when v_session.participant_a=v_user then v_session.participant_b
      else v_session.participant_a
    end;
    select p.display_name,p.avatar_url
      into v_partner_name,v_partner_avatar
    from public.profiles p
    where p.id=v_partner;

    return jsonb_build_object(
      'state','session',
      'session_id',v_session.id,
      'status',v_session.status,
      'participant_a',v_session.participant_a,
      'partner_id',v_partner,
      'partner_name',v_partner_name,
      'partner_avatar_url',v_partner_avatar,
      'ends_at',v_session.ends_at,
      'decision_expires_at',v_session.decision_expires_at,
      'liked_by_me',case when v_session.participant_a=v_user
        then v_session.participant_a_liked else v_session.participant_b_liked end,
      'liked_by_them',case when v_session.participant_a=v_user
        then v_session.participant_b_liked else v_session.participant_a_liked end
    );
  end if;

  -- When new sessions are disabled, remove any queued entry. Preserve a
  -- previous terminal result for the member instead of hiding it.
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('discover_enabled') then
    delete from public.amora_speed_date_queue where user_id=v_user;
    if v_has_session then
      return jsonb_build_object(
        'state',v_session.status,
        'session_id',v_session.id,
        'match_id',v_session.match_id
      );
    end if;
    return jsonb_build_object('state','unavailable');
  end if;

  -- If the feature is available, a current queue entry takes precedence over an
  -- older terminal session result; this preserves the original waiting behavior.
  if exists (
    select 1 from public.amora_speed_date_queue q
    where q.user_id=v_user and q.expires_at>now()
  ) then
    return jsonb_build_object('state','waiting');
  end if;

  delete from public.amora_speed_date_queue where user_id=v_user;

  -- Preserve a completed/matched/passed/expired/cancelled result for the member.
  if v_has_session then
    return jsonb_build_object(
      'state',v_session.status,
      'session_id',v_session.id,
      'match_id',v_session.match_id
    );
  end if;

  return jsonb_build_object('state','idle');
end;
$function$;

revoke all on function public.get_amora_speed_date_status() from public,anon;
grant execute on function public.get_amora_speed_date_status() to authenticated;

commit;

-- CLIENT CONTRACT REQUIREMENT (must be implemented with the matching client release):
--   The current amora-prelaunch app.js does not handle state='unavailable'; it
--   falls through to its generic idle branch and exposes the Join button. Add an
--   explicit unavailable branch that hides/disables Join/Leave/Start/Decision,
--   stops polling/countdowns and displays a temporary-unavailable message. Do not
--   merge this RPC draft without that client change. The current production-release
--   app.js is older and contains no Speed Dating UI yet, so verify the feature
--   integration when the client feature is brought into the release branch.
--
-- TEST CASES (isolated DB only):
-- A. Feature enabled + app available + queued user -> state waiting.
-- B. Feature disabled or maintenance on + queued user -> queue row deleted,
--    state unavailable; subsequent join RPC rejects.
-- C. Feature disabled or maintenance on + active session -> state session;
--    Realtime continues only while session active, both participants, no block.
-- D. Existing awaiting_decision session -> state session; finish/respond behavior
--    remains available until the decision deadline.
-- E. Block either direction -> session cancelled; Realtime policy rejects signals.
-- F. Matched/passed/expired/cancelled prior session -> terminal result still returned
--    even if the feature is currently disabled; any stale queue row is removed.
-- G. Feature enabled + prior terminal session + a new live queue entry -> waiting
--    takes precedence over the older terminal result, matching the original RPC.
-- H. Two participants polling concurrently around ends_at/deadline does not extend
--    the decision window repeatedly or create duplicate matches.
-- I. Admin and service-role behavior and all function grants match intended access.
