\set ON_ERROR_STOP on

INSERT INTO auth.users(id) VALUES
 ('00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-000000000005')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.profiles(id,username,display_name,visibility,is_discoverable) VALUES
 ('00000000-0000-0000-0000-000000000002','event_host','Event Host','public',true),
 ('00000000-0000-0000-0000-000000000003','event_guest_one','Event Guest One','public',true),
 ('00000000-0000-0000-0000-000000000004','event_blocked','Event Blocked','public',true),
 ('00000000-0000-0000-0000-000000000005','event_guest_two','Event Guest Two','public',true)
ON CONFLICT(id) DO UPDATE SET
 username=excluded.username,display_name=excluded.display_name,
 visibility=excluded.visibility,is_discoverable=excluded.is_discoverable;

-- Host creates an event.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.create_amora_event(
 'Community picnic','Outdoor & Adventure','Nairobi Arboretum',
 now()+interval '4 days','A relaxed outdoor meetup.',10
) AS event_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.event_id', :'event_id', false);

-- First attendee RSVPs; the host receives a notice.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT public.rsvp_amora_event(current_setting('test.event_id')::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $rsvp_notice$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000002'
    AND event_id=current_setting('test.event_id')::uuid
    AND type='event_rsvp'
 ) THEN RAISE EXCEPTION 'Event RSVP must notify the host'; END IF;
END
$rsvp_notice$;

-- A second attendee RSVPs; the first attendee then becomes blocked by the host.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
SELECT public.rsvp_amora_event(current_setting('test.event_id')::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003')
ON CONFLICT DO NOTHING;

-- Host cancellation notifies the unblocked attendee, not the blocked attendee.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.cancel_amora_event(current_setting('test.event_id')::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $cancel_notice$
BEGIN
 IF EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000003'
    AND event_id=current_setting('test.event_id')::uuid
    AND type='event_cancelled'
 ) THEN RAISE EXCEPTION 'Blocked attendee must not receive event cancellation notice'; END IF;
 IF NOT EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000005'
    AND event_id=current_setting('test.event_id')::uuid
    AND type='event_cancelled'
 ) THEN RAISE EXCEPTION 'Unblocked attendee must receive event cancellation notice'; END IF;
END
$cancel_notice$;
