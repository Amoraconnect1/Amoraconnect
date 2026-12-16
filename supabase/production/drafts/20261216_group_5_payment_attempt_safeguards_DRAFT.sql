-- AmoraConnect Group 5 payment attempt safeguards
-- Draft only: validate on an isolated production-shaped database before applying.
-- Required before deploying the matching Edge Function remediation candidates.

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.membership_payments
    WHERE status = 'pending'
    GROUP BY user_id HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'Cannot add one-pending-membership index: duplicate pending payments exist';
  END IF;
END $$;

-- A provider-confirmed charge that arrives after account deletion is retained
-- without granting a membership or skin entitlement to a deleted account.
ALTER TABLE public.membership_payments
  DROP CONSTRAINT IF EXISTS membership_payments_status_check;
ALTER TABLE public.membership_payments
  ADD CONSTRAINT membership_payments_status_check
  CHECK (status IN ('pending', 'successful', 'failed', 'refunded', 'captured_unapplied'));

ALTER TABLE public.profile_skin_purchases
  DROP CONSTRAINT IF EXISTS profile_skin_purchases_status_check;
ALTER TABLE public.profile_skin_purchases
  ADD CONSTRAINT profile_skin_purchases_status_check
  CHECK (status IN ('pending', 'successful', 'failed', 'captured_unapplied'));

CREATE UNIQUE INDEX IF NOT EXISTS membership_payments_one_pending_per_user_idx
  ON public.membership_payments (user_id)
  WHERE status = 'pending';

CREATE TABLE IF NOT EXISTS public.profile_skin_payment_attempts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NULL REFERENCES auth.users(id) ON DELETE SET NULL,
  skin_id text NOT NULL CHECK (skin_id = 'obsidian-diamond'),
  amount_kes integer NOT NULL CHECK (amount_kes = 70),
  currency text NOT NULL DEFAULT 'KES' CHECK (currency = 'KES'),
  provider text NOT NULL DEFAULT 'paystack' CHECK (provider = 'paystack'),
  reference text NOT NULL UNIQUE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'successful', 'failed', 'captured_unapplied')),
  paid_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS profile_skin_payment_attempts_one_pending_per_user_idx
  ON public.profile_skin_payment_attempts (user_id, skin_id)
  WHERE status = 'pending' AND user_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS profile_skin_payment_attempts_user_created_idx
  ON public.profile_skin_payment_attempts (user_id, created_at DESC);

ALTER TABLE public.profile_skin_payment_attempts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.profile_skin_payment_attempts FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.profile_skin_payment_attempts TO service_role;

GRANT SELECT, INSERT, UPDATE ON TABLE public.profile_skin_purchases TO service_role;

CREATE OR REPLACE FUNCTION public.process_amora_skin_payment(
  p_reference text,
  p_paid_at timestamptz
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_attempt public.profile_skin_payment_attempts%ROWTYPE;
  v_purchase public.profile_skin_purchases%ROWTYPE;
BEGIN
  SELECT * INTO v_attempt
  FROM public.profile_skin_payment_attempts
  WHERE reference = p_reference
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Skin payment attempt not found';
  END IF;

  IF v_attempt.status IN ('successful', 'captured_unapplied') THEN
    RETURN false;
  END IF;

  IF v_attempt.status NOT IN ('pending', 'failed') THEN
    RETURN false;
  END IF;

  -- A deleted account keeps its immutable attempt record, but can never
  -- receive a skin entitlement from a delayed provider callback.
  IF v_attempt.user_id IS NULL THEN
    UPDATE public.profile_skin_payment_attempts
    SET status = 'captured_unapplied',
        paid_at = COALESCE(p_paid_at, now())
    WHERE id = v_attempt.id;
    RETURN false;
  END IF;

  SELECT * INTO v_purchase
  FROM public.profile_skin_purchases
  WHERE user_id = v_attempt.user_id
    AND skin_id = v_attempt.skin_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_purchase.status <> 'successful' THEN
      UPDATE public.profile_skin_purchases
      SET reference = v_attempt.reference,
          amount_kes = v_attempt.amount_kes,
          currency = v_attempt.currency,
          provider = v_attempt.provider,
          status = 'successful',
          paid_at = COALESCE(p_paid_at, now())
      WHERE id = v_purchase.id;
    END IF;
  ELSE
    INSERT INTO public.profile_skin_purchases (
      user_id, skin_id, amount_kes, currency, provider, reference, status, paid_at
    ) VALUES (
      v_attempt.user_id, v_attempt.skin_id, v_attempt.amount_kes,
      v_attempt.currency, v_attempt.provider, v_attempt.reference,
      'successful', COALESCE(p_paid_at, now())
    );
  END IF;

  UPDATE public.profile_skin_payment_attempts
  SET status = 'successful',
      paid_at = COALESCE(p_paid_at, now())
  WHERE id = v_attempt.id;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.process_amora_skin_payment(text, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.process_amora_skin_payment(text, timestamptz) TO service_role;
