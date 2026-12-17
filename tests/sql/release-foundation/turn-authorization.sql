\set ON_ERROR_STOP on

-- This is a disposable test identity only; the real owner bootstrap is separate.
INSERT INTO public.amora_admins(user_id)
VALUES ('00000000-0000-0000-0000-000000000005')
ON CONFLICT (user_id) DO NOTHING;

INSERT INTO public.matches(id,user_a,user_b) VALUES
('70000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002'),
('70000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000006'),
('70000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000005');

INSERT INTO public.conversations(id,match_id) VALUES
('71000000-0000-0000-0000-000000000001','70000000-0000-0000-0000-000000000001'),
('71000000-0000-0000-0000-000000000002','70000000-0000-0000-0000-000000000002'),
('71000000-0000-0000-0000-000000000003','70000000-0000-0000-0000-000000000003');

INSERT INTO public.amora_speed_date_sessions(id,participant_a,participant_b,status,starts_at,ends_at) VALUES
('72000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','active',now()-interval '1 minute',now()+interval '2 minutes'),
('72000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','active',now()-interval '3 minutes',now()-interval '1 second'),
('72000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','awaiting_decision',now()-interval '1 minute',now()+interval '2 minutes'),
('72000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','matched',now()-interval '1 minute',now()+interval '2 minutes'),
('72000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','cancelled',now()-interval '1 minute',now()+interval '2 minutes');

DO $privileges$
BEGIN
  IF has_function_privilege('anon','public.reserve_amora_turn_credentials(uuid,text,uuid,uuid)','EXECUTE')
     OR has_function_privilege('authenticated','public.reserve_amora_turn_credentials(uuid,text,uuid,uuid)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.reserve_amora_turn_credentials(uuid,text,uuid,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'TURN reservation RPC must be service_role-only';
  END IF;
  IF has_table_privilege('anon','public.amora_turn_credential_issuance','SELECT')
     OR has_table_privilege('authenticated','public.amora_turn_credential_issuance','SELECT') THEN
    RAISE EXCEPTION 'Members must not read TURN issuance records';
  END IF;
END
$privileges$;

UPDATE public.amora_global_settings
SET setting_value=true WHERE setting_key='maintenance_mode';

SET ROLE service_role;
DO $maintenance_member$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.reserve_amora_turn_credentials(
      '00000000-0000-0000-0000-000000000001',
      'conversation',
      '71000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000002'
    );
  EXCEPTION WHEN object_not_in_prerequisite_state THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block ordinary TURN credential requests'; END IF;
END
$maintenance_member$;

DO $maintenance_admin$
DECLARE v_ok boolean;
BEGIN
  SELECT public.reserve_amora_turn_credentials(
    '00000000-0000-0000-0000-000000000005',
    'conversation',
    '71000000-0000-0000-0000-000000000003',
    '00000000-0000-0000-0000-000000000002'
  ) INTO v_ok;
  IF v_ok IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Registered admin should retain TURN credentials during maintenance';
  END IF;
END
$maintenance_admin$;

RESET ROLE;
UPDATE public.amora_global_settings
SET setting_value=false WHERE setting_key='maintenance_mode';
SET ROLE service_role;

DO $valid_conversation$
DECLARE v_ok boolean;
BEGIN
  SELECT public.reserve_amora_turn_credentials(
    '00000000-0000-0000-0000-000000000001',
    'conversation',
    '71000000-0000-0000-0000-000000000001',
    '00000000-0000-0000-0000-000000000002'
  ) INTO v_ok;
  IF v_ok IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Valid matched conversation participants should be authorized';
  END IF;
END
$valid_conversation$;

DO $invalid_conversation$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.reserve_amora_turn_credentials(
      '00000000-0000-0000-0000-000000000001',
      'conversation',
      '71000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000003'
    );
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Mismatched conversation partner must be denied'; END IF;
END
$invalid_conversation$;

DO $valid_speed_date$
DECLARE v_ok boolean;
BEGIN
  SELECT public.reserve_amora_turn_credentials(
    '00000000-0000-0000-0000-000000000002',
    'speed_date',
    '72000000-0000-0000-0000-000000000001',
    '00000000-0000-0000-0000-000000000001'
  ) INTO v_ok;
  IF v_ok IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Active Speed Date participants should be authorized';
  END IF;
END
$valid_speed_date$;

DO $expired_speed_date$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.reserve_amora_turn_credentials(
      '00000000-0000-0000-0000-000000000001',
      'speed_date',
      '72000000-0000-0000-0000-000000000002',
      '00000000-0000-0000-0000-000000000002'
    );
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Expired Speed Date must be denied'; END IF;
END
$expired_speed_date$;

DO $inactive_speed_dates$
DECLARE
  v_session_id uuid;
  v_failed boolean;
BEGIN
  FOREACH v_session_id IN ARRAY ARRAY[
    '72000000-0000-0000-0000-000000000003'::uuid,
    '72000000-0000-0000-0000-000000000004'::uuid,
    '72000000-0000-0000-0000-000000000005'::uuid
  ]
  LOOP
    v_failed := false;
    BEGIN
      PERFORM public.reserve_amora_turn_credentials(
        '00000000-0000-0000-0000-000000000001',
        'speed_date',
        v_session_id,
        '00000000-0000-0000-0000-000000000002'
      );
    EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
    END;
    IF NOT v_failed THEN
      RAISE EXCEPTION 'Inactive Speed Date session % must be denied',v_session_id;
    END IF;
  END LOOP;
END
$inactive_speed_dates$;

-- A block in either direction denies both conversation and Speed Date credentials.
RESET ROLE;
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002');
SET ROLE service_role;
DO $blocked_pair$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.reserve_amora_turn_credentials(
      '00000000-0000-0000-0000-000000000001',
      'conversation',
      '71000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000002'
    );
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Blocked pair must not receive TURN credentials'; END IF;
END
$blocked_pair$;
RESET ROLE;
DELETE FROM public.user_blocks;
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001');
SET ROLE service_role;
DO $reverse_blocked_pair$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.reserve_amora_turn_credentials(
      '00000000-0000-0000-0000-000000000001',
      'speed_date',
      '72000000-0000-0000-0000-000000000001',
      '00000000-0000-0000-0000-000000000002'
    );
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Reverse-direction block must also deny TURN credentials'; END IF;
END
$reverse_blocked_pair$;
RESET ROLE;
DELETE FROM public.user_blocks;

-- Six issuances per user per rolling ten-minute window are permitted; the seventh fails.
SET ROLE service_role;
DO $rate_limit$
DECLARE
  i integer;
  v_ok boolean;
  v_failed boolean := false;
BEGIN
  FOR i IN 1..6 LOOP
    SELECT public.reserve_amora_turn_credentials(
      '00000000-0000-0000-0000-000000000006',
      'conversation',
      '71000000-0000-0000-0000-000000000002',
      '00000000-0000-0000-0000-000000000003'
    ) INTO v_ok;
    IF v_ok IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Issuance % should be permitted',i;
    END IF;
  END LOOP;

  BEGIN
    PERFORM public.reserve_amora_turn_credentials(
      '00000000-0000-0000-0000-000000000006',
      'conversation',
      '71000000-0000-0000-0000-000000000002',
      '00000000-0000-0000-0000-000000000003'
    );
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Seventh issuance must be rate limited'; END IF;
END
$rate_limit$;

DO $rate_count$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.amora_turn_credential_issuance
  WHERE user_id='00000000-0000-0000-0000-000000000006';
  IF v_count <> 6 THEN
    RAISE EXCEPTION 'Expected exactly 6 allowed TURN issuance rows, got %',v_count;
  END IF;
END
$rate_count$;
RESET ROLE;

SELECT 'TURN participant authorization and rate-limit assertions passed' AS result;
