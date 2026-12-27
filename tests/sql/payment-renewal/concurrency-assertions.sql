\set ON_ERROR_STOP on
DO $$
DECLARE
  v_active integer;
  v_linked integer;
  v_subscription_ids integer;
BEGIN
  SELECT count(*) INTO v_active
  FROM public.membership_subscriptions
  WHERE user_id='00000000-0000-0000-0000-000000000004'
    AND status='active'
    AND (current_period_end IS NULL OR current_period_end > now());
  IF v_active <> 1 THEN
    RAISE EXCEPTION 'Concurrent payment processing must leave exactly one active subscription; found %', v_active;
  END IF;

  SELECT count(*) INTO v_linked
  FROM public.membership_payments
  WHERE reference IN ('renewal-concurrent-a','renewal-concurrent-b')
    AND status='successful'
    AND subscription_id IS NOT NULL;
  IF v_linked <> 2 THEN
    RAISE EXCEPTION 'Both concurrent payments must be successful and linked to a subscription; found %', v_linked;
  END IF;

  SELECT count(DISTINCT subscription_id) INTO v_subscription_ids
  FROM public.membership_payments
  WHERE reference IN ('renewal-concurrent-a','renewal-concurrent-b');
  IF v_subscription_ids <> 1 THEN
    RAISE EXCEPTION 'Concurrent payments must serialize onto the same canonical subscription; found % subscription IDs', v_subscription_ids;
  END IF;
END $$;
SELECT 'concurrent renewal serialization assertions passed' AS result;
