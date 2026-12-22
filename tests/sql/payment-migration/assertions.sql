-- Assertions for 20261216_group_5_payment_attempt_safeguards_DRAFT.sql.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_user uuid := '00000000-0000-0000-0000-000000000001';
BEGIN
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

  -- Captured-but-unapplied is a supported audit state for a verified charge
  -- whose member link has been anonymized by account deletion.
  UPDATE public.membership_payments
  SET status = 'captured_unapplied'
  WHERE reference = 'fixture-membership-retry';
  IF (SELECT status FROM public.membership_payments
      WHERE reference = 'fixture-membership-retry') <> 'captured_unapplied' THEN
    RAISE EXCEPTION 'Membership payment must support captured_unapplied';
  END IF;

  -- Obsidian is Premium-included; new standalone payment attempts are disabled.
  IF to_regclass('public.profile_skin_payment_attempts') IS NOT NULL THEN
    RAISE EXCEPTION 'Paused standalone skin attempt ledger must not be created';
  END IF;
  IF to_regprocedure('public.process_amora_skin_payment(text,timestamptz)') IS NOT NULL THEN
    RAISE EXCEPTION 'Paused standalone skin payment RPC must not be created';
  END IF;

  IF NOT has_table_privilege('service_role', 'public.profile_skin_purchases', 'SELECT')
     OR NOT has_table_privilege('service_role', 'public.profile_skin_purchases', 'INSERT')
     OR NOT has_table_privilege('service_role', 'public.profile_skin_purchases', 'UPDATE') THEN
    RAISE EXCEPTION 'service_role must retain required access for historical skin payment reconciliation';
  END IF;

  -- Historical skin payment rows can use captured_unapplied after anonymization.
  INSERT INTO public.profile_skin_purchases
    (user_id, skin_id, amount_kes, reference, status)
  VALUES (v_user, 'obsidian-diamond', 70, 'fixture-legacy-skin-captured', 'pending');
  UPDATE public.profile_skin_purchases
  SET status = 'captured_unapplied'
  WHERE reference = 'fixture-legacy-skin-captured';
END $$;

SELECT 'payment migration assertions passed' AS result;
