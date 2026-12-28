\set ON_ERROR_STOP on

-- Exercise the candidate renewal/expiry RPC only against disposable PostgreSQL.
DO $$
DECLARE
  v_user uuid := '00000000-0000-0000-0000-000000000001';
  v_expired_user uuid := '00000000-0000-0000-0000-000000000002';
  v_invalid_user uuid := '00000000-0000-0000-0000-000000000003';
  v_paid_at timestamptz := now();
  v_old_start timestamptz := now() - interval '10 days';
  v_old_end timestamptz := now() + interval '20 days';
  v_new_end timestamptz;
  v_processed boolean;
  v_rejected boolean := false;
BEGIN
  INSERT INTO public.membership_subscriptions
    (user_id,plan,status,current_period_start,current_period_end)
  VALUES (v_user,'plus','active',v_old_start,v_old_end);

  SELECT public.process_amora_membership_payment('fixture-membership-retry',v_paid_at)
    INTO v_processed;
  IF NOT v_processed THEN RAISE EXCEPTION 'Expected early renewal to process'; END IF;

  SELECT current_period_end INTO v_new_end
  FROM public.membership_subscriptions
  WHERE user_id=v_user AND status='active';
  IF v_new_end <> v_old_end + interval '30 days' THEN
    RAISE EXCEPTION 'Early renewal must add 30 days after the existing period end';
  END IF;
  IF (SELECT plan FROM public.membership_subscriptions WHERE user_id=v_user AND status='active') <> 'vip' THEN
    RAISE EXCEPTION 'Early renewal must apply the newly purchased plan';
  END IF;
  IF (SELECT current_period_start FROM public.membership_subscriptions WHERE user_id=v_user AND status='active') <> v_old_start THEN
    RAISE EXCEPTION 'Early renewal must preserve the current period start';
  END IF;

  SELECT public.process_amora_membership_payment('fixture-membership-retry',v_paid_at)
    INTO v_processed;
  IF v_processed THEN RAISE EXCEPTION 'Replayed successful payment must be idempotent'; END IF;
  IF (SELECT current_period_end FROM public.membership_subscriptions WHERE user_id=v_user AND status='active') <> v_new_end THEN
    RAISE EXCEPTION 'Replayed payment must not extend the period again';
  END IF;

  INSERT INTO public.membership_subscriptions
    (user_id,plan,status,current_period_start,current_period_end)
  VALUES (v_expired_user,'plus','active',now()-interval '40 days',now()-interval '1 day');
  INSERT INTO public.membership_payments
    (user_id,plan,amount_kes,reference,status)
  VALUES (v_expired_user,'plus',299,'fixture-expired-renewal','pending');

  SELECT public.process_amora_membership_payment('fixture-expired-renewal',v_paid_at)
    INTO v_processed;
  IF NOT v_processed THEN RAISE EXCEPTION 'Expected expired membership to renew'; END IF;
  IF (SELECT count(*) FROM public.membership_subscriptions
      WHERE user_id=v_expired_user AND status='active') <> 1 THEN
    RAISE EXCEPTION 'Expired renewal must leave exactly one active subscription';
  END IF;
  IF (SELECT count(*) FROM public.membership_subscriptions
      WHERE user_id=v_expired_user AND status='expired') <> 1 THEN
    RAISE EXCEPTION 'Previous expired subscription must be marked expired';
  END IF;
  IF (SELECT current_period_end FROM public.membership_subscriptions
      WHERE user_id=v_expired_user AND status='active') <> v_paid_at + interval '30 days' THEN
    RAISE EXCEPTION 'New subscription must start a fresh 30-day period';
  END IF;

  INSERT INTO auth.users(id) VALUES (v_invalid_user) ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.membership_payments
    (user_id,plan,amount_kes,reference,status)
  VALUES (v_invalid_user,'plus',499,'fixture-invalid-plan-amount','pending');
  BEGIN
    PERFORM public.process_amora_membership_payment('fixture-invalid-plan-amount',v_paid_at);
  EXCEPTION WHEN OTHERS THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'Mismatched plan amount must be rejected'; END IF;
  IF (SELECT status FROM public.membership_payments WHERE reference='fixture-invalid-plan-amount') <> 'pending' THEN
    RAISE EXCEPTION 'Rejected payment must remain pending for reconciliation';
  END IF;
  IF EXISTS (SELECT 1 FROM public.membership_subscriptions WHERE user_id=v_invalid_user) THEN
    RAISE EXCEPTION 'Rejected payment must not create a subscription';
  END IF;
END $$;

SELECT 'membership renewal, expiry, plan-change and replay assertions passed' AS result;
