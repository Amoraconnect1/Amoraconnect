-- Assertions for 20261216_group_5_payment_attempt_safeguards_DRAFT.sql.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_user uuid := '00000000-0000-0000-0000-000000000001';
  v_second_user uuid := '00000000-0000-0000-0000-000000000002';
  v_attempt_ref text := 'fixture-obsidian-success';
  v_deleted_ref text := 'fixture-obsidian-deleted-user';
  v_result boolean;
BEGIN
  INSERT INTO auth.users (id) VALUES (v_second_user);

  -- One pending membership payment per user is enforced by the database.
  BEGIN
    INSERT INTO public.membership_payments
      (user_id, plan, amount_kes, reference, status)
    VALUES (v_user, 'vip', 499, 'fixture-membership-duplicate', 'pending');
    RAISE EXCEPTION 'Expected duplicate pending membership payment to be rejected';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- Failed attempts do not occupy the pending slot.
  UPDATE public.membership_payments
  SET status = 'failed'
  WHERE reference = 'fixture-membership-pending';

  INSERT INTO public.membership_payments
    (user_id, plan, amount_kes, reference, status)
  VALUES (v_user, 'vip', 499, 'fixture-membership-retry', 'pending');

  -- Immutable attempt reference and one-pending-per-user/skin constraints.
  INSERT INTO public.profile_skin_payment_attempts
    (user_id, skin_id, amount_kes, reference, status)
  VALUES (v_user, 'obsidian-diamond', 70, v_attempt_ref, 'pending');

  BEGIN
    INSERT INTO public.profile_skin_payment_attempts
      (user_id, skin_id, amount_kes, reference, status)
    VALUES (v_user, 'obsidian-diamond', 70, 'fixture-obsidian-second-pending', 'pending');
    RAISE EXCEPTION 'Expected second pending skin attempt to be rejected';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- Successful processing grants exactly one summary entitlement.
  SELECT public.process_amora_skin_payment(v_attempt_ref, now()) INTO v_result;
  IF v_result IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'First valid skin payment should process successfully';
  END IF;

  IF (SELECT status FROM public.profile_skin_payment_attempts WHERE reference = v_attempt_ref) <> 'successful' THEN
    RAISE EXCEPTION 'Attempt did not transition to successful';
  END IF;

  IF (SELECT count(*) FROM public.profile_skin_purchases
      WHERE user_id = v_user AND skin_id = 'obsidian-diamond' AND status = 'successful') <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one successful skin entitlement';
  END IF;

  SELECT public.process_amora_skin_payment(v_attempt_ref, now()) INTO v_result;
  IF v_result IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Duplicate callback must be idempotent';
  END IF;

  -- A late successful callback after account deletion must be retained but
  -- must not recreate the entitlement.
  INSERT INTO public.profile_skin_payment_attempts
    (user_id, skin_id, amount_kes, reference, status)
  VALUES (v_second_user, 'obsidian-diamond', 70, v_deleted_ref, 'pending');

  DELETE FROM auth.users WHERE id = v_second_user;

  IF (SELECT user_id FROM public.profile_skin_payment_attempts WHERE reference = v_deleted_ref) IS NOT NULL THEN
    RAISE EXCEPTION 'Deleting the owner should anonymize the attempt owner link';
  END IF;

  SELECT public.process_amora_skin_payment(v_deleted_ref, now()) INTO v_result;
  IF v_result IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Deleted-account callback must not grant an entitlement';
  END IF;

  IF (SELECT status FROM public.profile_skin_payment_attempts WHERE reference = v_deleted_ref) <> 'captured_unapplied' THEN
    RAISE EXCEPTION 'Deleted-account callback must be retained as captured_unapplied';
  END IF;

  IF has_table_privilege('anon', 'public.profile_skin_payment_attempts', 'SELECT')
     OR has_table_privilege('authenticated', 'public.profile_skin_payment_attempts', 'SELECT') THEN
    RAISE EXCEPTION 'Public roles must not read payment attempt records';
  END IF;

  IF NOT has_table_privilege('service_role', 'public.profile_skin_payment_attempts', 'SELECT')
     OR NOT has_function_privilege('service_role', 'public.process_amora_skin_payment(text,timestamp with time zone)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must have required payment processing access';
  END IF;

  IF has_function_privilege('anon', 'public.process_amora_skin_payment(text,timestamp with time zone)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.process_amora_skin_payment(text,timestamp with time zone)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Public roles must not execute the privileged payment RPC';
  END IF;
END $$;

SELECT 'payment migration assertions passed' AS result;
