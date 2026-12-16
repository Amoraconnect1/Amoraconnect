-- Minimal production-shaped PostgreSQL fixture for the Group 5 migration.
-- The table columns, checks, unique keys and foreign keys mirror the read-only
-- production catalog snapshot recorded on 2026-12-16. This is disposable CI data.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

DO $
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    CREATE ROLE service_role NOLOGIN BYPASSRLS;
  END IF;
END $roles$;

CREATE SCHEMA auth;
CREATE TABLE auth.users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid()
);

CREATE TABLE public.membership_payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  subscription_id uuid NULL,
  plan text NOT NULL CHECK (plan IN ('plus', 'vip', 'premium')),
  amount_kes integer NOT NULL CHECK (amount_kes IN (299, 499, 799)),
  currency text NOT NULL DEFAULT 'KES' CHECK (currency = 'KES'),
  provider text NOT NULL DEFAULT 'paystack' CHECK (provider = 'paystack'),
  reference text NOT NULL UNIQUE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'successful', 'failed', 'refunded')),
  paid_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.profile_skin_purchases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  skin_id text NOT NULL CHECK (skin_id = 'obsidian-diamond'),
  amount_kes integer NOT NULL DEFAULT 70 CHECK (amount_kes = 70),
  currency text NOT NULL DEFAULT 'KES' CHECK (currency = 'KES'),
  provider text NOT NULL DEFAULT 'paystack' CHECK (provider = 'paystack'),
  reference text NOT NULL UNIQUE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'successful', 'failed')),
  paid_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, skin_id)
);

-- Model the minimum server-only grants required by the payment RPC.
GRANT SELECT, INSERT, UPDATE ON TABLE public.profile_skin_purchases TO service_role;

-- Seed a legitimate pending membership payment before the partial unique
-- index is installed. The migration's preflight must accept this state.
INSERT INTO auth.users (id)
VALUES ('00000000-0000-0000-0000-000000000001');

INSERT INTO public.membership_payments
  (user_id, plan, amount_kes, reference, status)
VALUES
  ('00000000-0000-0000-0000-000000000001', 'plus', 299, 'fixture-membership-pending', 'pending');
