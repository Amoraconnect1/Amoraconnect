-- Assertions for 20261216_group_5_payment_attempt_safeguards_DRAFT.sql.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_user uuid := '00000000-0000-0000-0000-000000000001';
  v_second_user uuid := '00000000-0000-0000-0000-000000000002';
  v_attempt_ref text := 'fixture-obsidian-success';
  v_deleted_ref text := 'fixture-obsidian-deleted-user';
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

  IF (SELECT prosecdef FROM pg_proc WHERE oid =
      'public.process_amora_skin_payment(text,timestamptz)'::regprocedure) THEN
    RAISE EXCEPTION 'Payment RPC must use SECURITY INVOKER, not SECURITY DEFINER';
  END IF;

  IF NOT has_table_privilege('service_role', 'public.profile_skin_purchases', 'SELECT')
     OR NOT has_table_privilege('service_role', 'public.profile_skin_purchases', 'INSERT')
     OR NOT has_table_privilege('service_role', 'public.profile_skin_purchases', 'UPDATE') THEN
    RAISE EXCEPTION 'service_role must have minimum read/write access to skin entitlement summary';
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
    RAISE EXCEPTION 'Public roles must not execute the payment RPC';
  END IF;
END $$;

-- Exercise the RPC as the actual server role, not as the database owner.
SET ROLE service_role;
SELECT public.process_amora_skin_payment('fixture-obsidian-success', now()) AS first_callback_processed;
RESET ROLE;

DO $$
DECLARE
  v_user uuid := '00000000-0000-0000-0000-000000000001';
  v_second_user uuid := '00000000-0000-0000-0000-000000000002';
  v_result boolean;
BEGIN
  IF (SELECT status FROM public.profile_skin_payment_attempts WHERE reference = 'fixture-obsidian-success') <> 'successful' THEN
    RAISE EXCEPTION 'Attempt did not transition to successful';
  END IF;

  IF (SELECT count(*) FROM public.profile_skin_purchases
      WHERE user_id = v_user AND skin_id = 'obsidian-diamond' AND status = 'successful') <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one successful skin entitlement';
  END IF;

  INSERT INTO public.profile_skin_payment_attempts
    (user_id, skin_id, amount_kes, reference, status)
  VALUES (v_second_user, 'obsidian-diamond', 70, 'fixture-obsidian-deleted-user', 'pending');

  DELETE FROM auth.users WHERE id = v_second_user;

  IF (SELECT user_id FROM public.profile_skin_payment_attempts WHERE reference = 'fixture-obsidian-deleted-user') IS NOT NULL THEN
    RAISE EXCEPTION 'Deleting the owner should anonymize the attempt owner link';
  END IF;
END $$;

SET ROLE service_role;
SELECT public.process_amora_skin_payment('fixture-obsidian-deleted-user', now()) AS deleted_owner_callback_processed;
RESET ROLE;

DO $$
BEGIN
  IF (SELECT status FROM public.profile_skin_payment_attempts WHERE reference = 'fixture-obsidian-deleted-user') <> 'captured_unapplied' THEN
    RAISE EXCEPTION 'Deleted-account callback must be retained as captured_unapplied';
  END IF;

  IF (SELECT count(*) FROM public.profile_skin_purchases
      WHERE skin_id = 'obsidian-diamond' AND status = 'successful') <> 1 THEN
    RAISE EXCEPTION 'Deleted-account callback must not create a skin entitlement';
  END IF;
END $$;

SELECT 'payment migration assertions passed' AS result;
