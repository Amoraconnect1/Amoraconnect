-- AmoraConnect Group 5 payment attempt safeguards
-- Draft only: validate on an isolated production-shaped database before applying.
-- Draft only. Requires isolated production-shaped validation and account-retention prerequisites before deployment.

DO $status_preflight$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.membership_payments'::regclass
      AND conname='membership_payments_status_check'
      AND contype='c'
      AND position('pending' in pg_get_constraintdef(oid))>0
      AND position('successful' in pg_get_constraintdef(oid))>0
      AND position('failed' in pg_get_constraintdef(oid))>0
      AND position('refunded' in pg_get_constraintdef(oid))>0
      AND position('captured_unapplied' in pg_get_constraintdef(oid))=0
  ) THEN
    RAISE EXCEPTION 'Unexpected membership_payments status baseline';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.profile_skin_purchases'::regclass
      AND conname='profile_skin_purchases_status_check'
      AND contype='c'
      AND position('pending' in pg_get_constraintdef(oid))>0
      AND position('successful' in pg_get_constraintdef(oid))>0
      AND position('failed' in pg_get_constraintdef(oid))>0
      AND position('captured_unapplied' in pg_get_constraintdef(oid))=0
  ) THEN
    RAISE EXCEPTION 'Unexpected profile_skin_purchases status baseline';
  END IF;
END
$status_preflight$;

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


-- Standalone Obsidian checkout is paused. Historical legacy purchases remain
-- in profile_skin_purchases and are reconciled by the webhook only when the
-- exact old reference is still present. No new skin-attempt ledger/RPC is created.
