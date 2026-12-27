-- Assertions for the Group 5 membership payment safeguards draft.
\\set ON_ERROR_STOP on

DO $$
DECLARE
  v_user uuid := '00000000-0000-0000-0000-000000000001';
  v_second_user uuid := '00000000-0000-0000-0000-000000000002';
BEGIN
  INSERT INTO auth.users (id) VALUES (v_second_user);

  -- A single pending membership payment per member is enforced by PostgreSQL.
  BEGIN
    INSERT INTO public.membership_payments
      (user_id, plan, amount_kes, reference, status)
    VALUES (v_user, 'vip', 499, 'fixture-membership-duplicate', 'pending');
    RAISE EXCEPTION 'Expected duplicate pending membership payment to be rejected';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- Failed attempts release the pending slot for a later checkout.
  UPDATE public.membership_payments
  SET status = 'failed'
  WHERE reference = 'fixture-membership-pending';
  INSERT INTO public.membership_payments
    (user_id, plan, amount_kes, reference, status)
  VALUES (v_user, 'vip', 499, 'fixture-membership-retry', 'pending');

  -- Historical completed skin purchases remain auditable; this migration does
  -- not create a new standalone-skin attempt ledger or entitlement processor.
  INSERT INTO public.profile_skin_purchases
    (user_id, skin_id, amount_kes, reference, status, paid_at)
  VALUES (v_second_user, 'obsidian-diamond', 70, 'fixture-legacy-obsidian-success', 'successful', now());

  IF to_regclass('public.profile_skin_payment_attempts') IS NOT NULL THEN
    RAISE EXCEPTION 'Standalone skin payment attempt ledger must not be installed';
  END IF;
  IF to_regprocedure('public.process_amora_skin_payment(text,timestamp with time zone)') IS NOT NULL THEN
    RAISE EXCEPTION 'Standalone skin payment processor must not be installed';
  END IF;

  IF NOT has_table_privilege('service_role', 'public.profile_skin_purchases', 'SELECT')
     OR NOT has_table_privilege('service_role', 'public.profile_skin_purchases', 'INSERT')
     OR NOT has_table_privilege('service_role', 'public.profile_skin_purchases', 'UPDATE') THEN
    RAISE EXCEPTION 'service_role must retain the minimum server access needed for legacy reconciliation';
  END IF;

  IF (SELECT status FROM public.profile_skin_purchases
      WHERE reference = 'fixture-legacy-obsidian-success') <> 'successful' THEN
    RAISE EXCEPTION 'Historical successful skin purchase must remain unchanged';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.profile_skin_purchases'::regclass
      AND pg_get_constraintdef(oid) LIKE '%captured_unapplied%'
  ) THEN
    RAISE EXCEPTION 'Legacy deleted-account capture status must remain supported';
  END IF;
END $$;

SELECT 'membership safeguards and legacy skin history assertions passed' AS result;
