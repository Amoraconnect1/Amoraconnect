\set ON_ERROR_STOP on

INSERT INTO auth.users(id) VALUES
 ('00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-000000000005'),
 ('00000000-0000-0000-0000-000000000006')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.profiles(id,username,display_name,visibility,is_discoverable) VALUES
 ('00000000-0000-0000-0000-000000000002','event_host','Event Host','public',true),
 ('00000000-0000-0000-0000-000000000003','event_member','Event Member','public',true),
 ('00000000-0000-0000-0000-000000000004','blocked_host','Blocked Host','public',true),
 ('00000000-0000-0000-0000-000000000005','blocked_attendee','Blocked Attendee','public',true),
 ('00000000-0000-0000-0000-000000000006','event_guest','Event Guest','public',true)
ON CONFLICT(id) DO UPDATE SET
 username=excluded.username,display_name=excluded.display_name,
 visibility=excluded.visibility,is_discoverable=excluded.is_discoverable;

INSERT INTO public.user_blocks(blocker_id,blocked_user_id) VALUES
 ('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000003')
ON CONFLICT DO NOTHING;

-- Host creates a capacity-two event; the host occupies the first place.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.create_amora_event(
 'Community coffee','Social & Coffee','Nairobi Coffee House',
 now()+interval '3 days','Meet local members for coffee.',2
) AS event_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.event_id', :'event_id', false);

DO $host_rsvp$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.amora_event_rsvps
  WHERE event_id=current_setting('test.event_id')::uuid
    AND user_id='00000000-0000-0000-0000-000000000002' AND status='going'
 ) THEN RAISE EXCEPTION 'Event host must occupy one attendee place'; END IF;
END
$host_rsvp$;

-- A normal member RSVPs; the count includes host and attendee.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT public.rsvp_amora_event(current_setting('test.event_id')::uuid);
DO $member_rsvp$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.amora_event_rsvps
  WHERE event_id=current_setting('test.event_id')::uuid AND user_id=auth.uid() AND status='going'
 ) THEN RAISE EXCEPTION 'Member RSVP must be saved'; END IF;
 IF (SELECT going_count FROM public.get_amora_event_rsvp_counts(ARRAY[current_setting('test.event_id')::uuid]) WHERE event_id=current_setting('test.event_id')::uuid)<>2 THEN
  RAISE EXCEPTION 'RSVP count must include host and member';
 END IF;
 IF (SELECT count(*) FROM public.amora_event_rsvps WHERE event_id=current_setting('test.event_id')::uuid)<>1 THEN
  RAISE EXCEPTION 'Members may read only their own RSVP rows';
 END IF;
END
$member_rsvp$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- A blocked host is hidden; a member blocked with an existing attendee cannot RSVP.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $blocked_host$
BEGIN
 IF (SELECT count(*) FROM public.amora_events WHERE id=current_setting('test.event_id')::uuid)<>0 THEN
  RAISE EXCEPTION 'Blocked host event must be hidden';
 END IF;
 BEGIN
  PERFORM public.rsvp_amora_event(current_setting('test.event_id')::uuid);
  RAISE EXCEPTION 'Member blocked by event host must not RSVP';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$blocked_host$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $blocked_attendee$
BEGIN
 BEGIN
  PERFORM public.rsvp_amora_event(current_setting('test.event_id')::uuid);
  RAISE EXCEPTION 'Member blocked by an existing attendee must not RSVP';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$blocked_attendee$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Capacity is enforced under the event row lock.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
DO $full_event$
BEGIN
 BEGIN
  PERFORM public.rsvp_amora_event(current_setting('test.event_id')::uuid);
  RAISE EXCEPTION 'Event at capacity must reject another RSVP';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'This event is full.' THEN RAISE; END IF;
 END;
END
$full_event$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Attendee can leave, freeing a place for another member.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT public.leave_amora_event(current_setting('test.event_id')::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
SELECT public.rsvp_amora_event(current_setting('test.event_id')::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
DO $new_count$
BEGIN
 IF (SELECT going_count FROM public.get_amora_event_rsvp_counts(ARRAY[current_setting('test.event_id')::uuid]) WHERE event_id=current_setting('test.event_id')::uuid)<>2 THEN
  RAISE EXCEPTION 'A freed place should allow the next RSVP';
 END IF;
END
$new_count$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Non-host cannot cancel; host cannot leave their own event; host can cancel it.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
DO $non_host_cancel$
BEGIN
 BEGIN
  PERFORM public.cancel_amora_event(current_setting('test.event_id')::uuid);
  RAISE EXCEPTION 'Only the event host can cancel';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$non_host_cancel$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $host_leave$
BEGIN
 BEGIN
  PERFORM public.leave_amora_event(current_setting('test.event_id')::uuid);
  RAISE EXCEPTION 'Host must cancel instead of leaving their own event';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$host_leave$;
SELECT public.cancel_amora_event(current_setting('test.event_id')::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $cancelled$
BEGIN
 IF EXISTS (SELECT 1 FROM public.amora_events WHERE id=current_setting('test.event_id')::uuid AND status='planned') THEN
  RAISE EXCEPTION 'Host cancellation must update event status';
 END IF;
END
$cancelled$;

-- Feature and maintenance gates block new event creation.
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='events_enabled';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $feature_gate$
BEGIN
 BEGIN
  PERFORM public.create_amora_event('Feature off event','Other','Nairobi Venue',now()+interval '4 days','This event should not be created.',null);
  RAISE EXCEPTION 'Disabled Events feature must reject writes';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
 END;
END
$feature_gate$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='events_enabled';

UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='maintenance_mode';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $maintenance_gate$
BEGIN
 BEGIN
  PERFORM public.create_amora_event('Maintenance event','Other','Nairobi Venue',now()+interval '4 days','This event should not be created.',null);
  RAISE EXCEPTION 'Maintenance mode must reject event writes';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
 END;
END
$maintenance_gate$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='maintenance_mode';

DO $acl$
BEGIN
 IF has_table_privilege('authenticated','public.amora_events','INSERT')
    OR has_table_privilege('authenticated','public.amora_event_rsvps','DELETE')
    OR has_function_privilege('anon','public.create_amora_event(text,text,text,timestamptz,text,integer)','EXECUTE')
    OR has_function_privilege('anon','public.rsvp_amora_event(uuid)','EXECUTE') THEN
  RAISE EXCEPTION 'Events direct-write or anonymous RPC privileges are too broad';
 END IF;
END
$acl$;
