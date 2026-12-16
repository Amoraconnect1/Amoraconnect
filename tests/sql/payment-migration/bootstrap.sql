-- Minimal production-shaped PostgreSQL fixture for the Group 5 migration.
-- The table columns, checks, unique keys and foreign keys mirror the read-only
-- production catalog snapshot recorded on 2026-12-16. This is disposable CI data.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

SELECT 'CREATE ROLE anon NOLOGIN' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') \\gexec
SELECT 'CREATE ROLE authenticated NOLOGIN' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') \\gexec
SELECT 'CREATE ROLE service_role NOLOGIN BYPASSRLS' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') \\gexec

CREATE SCHEMA auth;
CREATE TABLE auth.users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid()
);

CREATE SCHEMA storage;
CREATE TABLE storage.objects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_id text,
  name text,
  owner_id text,
  owner uuid
);

CREATE TABLE public.member_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  reported_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  reason text NOT NULL CHECK (reason IN ('fake_profile','harassment','inappropriate_content','spam','underage','scam','other')),
  details text NOT NULL DEFAULT '' CHECK (char_length(details) <= 1000),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','reviewing','resolved','dismissed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz NULL,
  reviewed_by uuid NULL REFERENCES auth.users(id) ON DELETE SET NULL,
  review_note text NULL CHECK (review_note IS NULL OR char_length(review_note) <= 500),
  CONSTRAINT member_reports_not_self CHECK (reporter_id <> reported_user_id)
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
