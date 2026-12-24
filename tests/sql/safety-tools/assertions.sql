\\set ON_ERROR_STOP on
INSERT INTO auth.users(id) VALUES ('00000000-0000-0000-0000-000000000002');

-- Owner A creates their own private contact and date plan.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
INSERT INTO public.member_safety_settings(user_id,emergency_contact_name,emergency_contact_phone)
VALUES ('00000000-0000-0000-0000-000000000001','Trusted Person','+254712345678');
INSERT INTO public.member_date_plans(user_id,person_name,venue,starts_at,checkin_due_at)
VALUES ('00000000-0000-0000-0000-000000000001','Alex','Public Cafe',now()+interval '1 day',now()+interval '1 day 2 hours');
DO $owner_a$
BEGIN
  IF (SELECT count(*) FROM public.member_safety_settings) <> 1
     OR (SELECT count(*) FROM public.member_date_plans) <> 1 THEN
    RAISE EXCEPTION 'Owner A cannot read their own safety records';
  END IF;
END
$owner_a$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Owner B cannot read or update A's records, and cannot insert as A.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $owner_b$
DECLARE v_contacts integer; v_plans integer; v_updated integer;
BEGIN
  SELECT count(*) INTO v_contacts FROM public.member_safety_settings;
  SELECT count(*) INTO v_plans FROM public.member_date_plans;
  IF v_contacts <> 0 OR v_plans <> 0 THEN
    RAISE EXCEPTION 'Owner B can read another member safety data';
  END IF;
  UPDATE public.member_safety_settings SET emergency_contact_name='Changed';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN RAISE EXCEPTION 'Owner B updated another member contact'; END IF;
  UPDATE public.member_date_plans SET venue='Changed';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN RAISE EXCEPTION 'Owner B updated another member date plan'; END IF;
END
$owner_b$;
DO $cross_insert$
BEGIN
  BEGIN
    INSERT INTO public.member_safety_settings(user_id,emergency_contact_name,emergency_contact_phone)
    VALUES ('00000000-0000-0000-0000-000000000001','Intruder','+254712345678');
    RAISE EXCEPTION 'Cross-user emergency contact insert was allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    INSERT INTO public.member_date_plans(user_id,venue,starts_at,checkin_due_at)
    VALUES ('00000000-0000-0000-0000-000000000001','Intruder Venue',now()+interval '1 day',now()+interval '1 day 2 hours');
    RAISE EXCEPTION 'Cross-user date plan insert was allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$cross_insert$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SELECT 'Private safety-tools RLS assertions passed' AS result;
