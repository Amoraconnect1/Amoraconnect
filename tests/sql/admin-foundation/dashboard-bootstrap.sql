\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

-- Mirror the current live report table, which has reviewed_at but not the two
-- admin-audit columns added by the production dashboard migration.
ALTER TABLE public.member_reports
  DROP CONSTRAINT IF EXISTS member_reports_reviewed_by_fkey,
  DROP CONSTRAINT IF EXISTS member_reports_review_note_check;
ALTER TABLE public.member_reports
  DROP COLUMN IF EXISTS reviewed_by,
  DROP COLUMN IF EXISTS review_note;


-- Analytics fixture: match timestamps and payment ledger columns used by the
-- production-shaped analytics RPC.
ALTER TABLE public.matches ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();
CREATE TABLE IF NOT EXISTS public.membership_payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  subscription_id uuid,
  plan text NOT NULL,
  amount_kes integer NOT NULL,
  currency text NOT NULL DEFAULT 'KES',
  provider text NOT NULL DEFAULT 'paystack',
  reference text NOT NULL UNIQUE,
  status text NOT NULL,
  paid_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Supabase Auth includes account creation timestamps; mirror that column in the minimal fixture.
ALTER TABLE auth.users ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();
