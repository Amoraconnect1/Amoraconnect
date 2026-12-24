\set ON_ERROR_STOP on

INSERT INTO auth.users(id) VALUES
 ('00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-000000000005'),
 ('00000000-0000-0000-0000-000000000006')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.profiles(id,username,display_name,visibility,is_discoverable) VALUES
 ('00000000-0000-0000-0000-000000000002','host_user','Host User','public',true),
 ('00000000-0000-0000-0000-000000000003','match_user','Match User','public',true),
 ('00000000-0000-0000-0000-000000000004','blocked_user','Blocked User','public',true),
 ('00000000-0000-0000-0000-000000000005','pair_block_user','Pair Block User','public',true),
 ('00000000-0000-0000-0000-000000000006','other_user','Other User','public',true)
ON CONFLICT(id) DO UPDATE SET
 username=excluded.username,display_name=excluded.display_name,
 visibility=excluded.visibility,is_discoverable=excluded.is_discoverable;

INSERT INTO public.matches(user_a,user_b) VALUES
 ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000005')
ON CONFLICT DO NOTHING;

INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000003')
ON CONFLICT DO NOTHING;

-- Host creates a group date for one existing match.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.create_amora_group_date(
 'Double date','Nairobi Coffee House',now()+interval '2 days',
 'Meet for coffee and conversation.',
 ARRAY['00000000-0000-0000-0000-000000000003'::uuid]
) AS group_date_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.group_date_id', :'group_date_id', false);

DO $invite_notification$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000003'
    AND group_date_id=current_setting('test.group_date_id')::uuid
    AND type='group_date_invite'
 ) THEN RAISE EXCEPTION 'Group date invite must notify the invited member'; END IF;
END
$invite_notification$;

-- Matched invitee can read the event and roster, then accept the invitation.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $invitee$
DECLARE v_id uuid := current_setting('test.group_date_id')::uuid;
BEGIN
 IF (SELECT count(*) FROM public.amora_group_dates WHERE id=v_id)<>1 THEN
  RAISE EXCEPTION 'Invited match must see the group date';
 END IF;
 IF (SELECT count(*) FROM public.get_amora_group_date_roster(v_id))<>2 THEN
  RAISE EXCEPTION 'Group date roster must contain host and invitee';
 END IF;
 PERFORM public.respond_amora_group_date(v_id,'accepted');
 IF NOT EXISTS (SELECT 1 FROM public.amora_group_date_members WHERE group_date_id=v_id AND user_id=auth.uid() AND status='accepted') THEN
  RAISE EXCEPTION 'Invitee response must be saved';
 END IF;
END
$invitee$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $response_notification$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000002'
    AND group_date_id=current_setting('test.group_date_id')::uuid
    AND type='group_date_response'
 ) THEN RAISE EXCEPTION 'Group date response must notify the host'; END IF;
END
$response_notification$;

-- A member cannot accept an invitation if another existing participant has blocked them.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.create_amora_group_date(
 'Participant safety check','Nairobi Coffee House',now()+interval '5 days',
 'Check pairwise block behavior.',
 ARRAY['00000000-0000-0000-0000-000000000003'::uuid]
) AS blocked_group_date_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.blocked_group_date_id', :'blocked_group_date_id', false);
INSERT INTO public.amora_group_date_members(group_date_id,user_id,status)
VALUES(current_setting('test.blocked_group_date_id')::uuid,'00000000-0000-0000-0000-000000000005','invited');

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $blocked_participant$
BEGIN
 BEGIN
  PERFORM public.respond_amora_group_date(current_setting('test.blocked_group_date_id')::uuid,'accepted');
  RAISE EXCEPTION 'Invitee must not accept a group date with another participant who blocked them';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$blocked_participant$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- A host block also suppresses the cancellation notice to that member.
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003')
ON CONFLICT DO NOTHING;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.cancel_amora_group_date(current_setting('test.blocked_group_date_id')::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
DO $blocked_cancel_notice$
BEGIN
 IF EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000003'
    AND group_date_id=current_setting('test.blocked_group_date_id')::uuid
    AND type='group_date_cancelled'
 ) THEN RAISE EXCEPTION 'Blocked invitee must not receive group date cancellation notice'; END IF;
 IF NOT EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000005'
    AND group_date_id=current_setting('test.blocked_group_date_id')::uuid
    AND type='group_date_cancelled'
 ) THEN RAISE EXCEPTION 'Unblocked participant should receive group date cancellation notice'; END IF;
END
$blocked_cancel_notice$;

-- Blocked matched member cannot read the original group date or roster.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $blocked_reader$
DECLARE v_id uuid := current_setting('test.group_date_id')::uuid;
BEGIN
 IF (SELECT count(*) FROM public.amora_group_dates WHERE id=v_id)<>0 THEN
  RAISE EXCEPTION 'Blocked member must not see the group date';
 END IF;
 BEGIN
  PERFORM * FROM public.get_amora_group_date_roster(v_id);
  RAISE EXCEPTION 'Blocked member must not retrieve the group date roster';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$blocked_reader$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Host cannot invite a blocked match or an unmatched account.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $invite_guards$
BEGIN
 BEGIN
  PERFORM public.create_amora_group_date('Blocked invite','Nairobi Venue',now()+interval '3 days','',ARRAY['00000000-0000-0000-0000-000000000004'::uuid]);
  RAISE EXCEPTION 'Blocked match invitation must be rejected';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  PERFORM public.create_amora_group_date('Unmatched invite','Nairobi Venue',now()+interval '3 days','',ARRAY['00000000-0000-0000-0000-000000000006'::uuid]);
  RAISE EXCEPTION 'Unmatched account invitation must be rejected';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  PERFORM public.create_amora_group_date('Blocked pair','Nairobi Venue',now()+interval '4 days','',ARRAY[
   '00000000-0000-0000-0000-000000000003'::uuid,
   '00000000-0000-0000-0000-000000000005'::uuid
  ]);
  RAISE EXCEPTION 'Two matches who blocked one another must not share a group date';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$invite_guards$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Feature and maintenance gates must block writes even if the page is still open.
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='group_dates_enabled';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $feature_gate$
BEGIN
 BEGIN
  PERFORM public.create_amora_group_date('Feature off','Nairobi Venue',now()+interval '3 days','',ARRAY['00000000-0000-0000-0000-000000000003'::uuid]);
  RAISE EXCEPTION 'Disabled Group Dates feature must reject writes';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
 END;
END
$feature_gate$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='group_dates_enabled';

UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='maintenance_mode';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $maintenance_gate$
BEGIN
 BEGIN
  PERFORM public.create_amora_group_date('Maintenance on','Nairobi Venue',now()+interval '3 days','',ARRAY['00000000-0000-0000-0000-000000000003'::uuid]);
  RAISE EXCEPTION 'Maintenance mode must reject Group Dates writes';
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
 IF has_table_privilege('authenticated','public.amora_group_dates','INSERT')
    OR has_table_privilege('authenticated','public.amora_group_date_members','UPDATE')
    OR has_function_privilege('anon','public.create_amora_group_date(text,text,timestamptz,text,uuid[])','EXECUTE')
    OR has_function_privilege('anon','public.get_amora_group_date_roster(uuid)','EXECUTE') THEN
  RAISE EXCEPTION 'Group Dates direct writes or anonymous RPC grants are too broad';
 END IF;
END
$acl$;

-- Host cancels the planned group date; participants retain their own membership row.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.cancel_amora_group_date(:'group_date_id'::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $cancelled$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.amora_group_dates WHERE id=current_setting('test.group_date_id')::uuid AND status='cancelled') THEN
  RAISE EXCEPTION 'Only the host should be able to cancel their planned group date';
 END IF;
 IF EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000003'
    AND group_date_id=current_setting('test.group_date_id')::uuid
    AND type='group_date_cancelled'
 ) THEN RAISE EXCEPTION 'Blocked participant must not receive cancellation notice'; END IF;
END
$cancelled$;
