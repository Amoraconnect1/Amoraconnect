\set ON_ERROR_STOP on
CREATE EXTENSION IF NOT EXISTS pgcrypto;
DO $$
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
END
$$;
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
GRANT USAGE ON SCHEMA auth TO authenticated, service_role;
CREATE TABLE public.profiles (
 id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 is_discoverable boolean NOT NULL DEFAULT true,
 visibility text NOT NULL DEFAULT 'public'
);
CREATE TABLE public.membership_subscriptions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 plan text NOT NULL CHECK (plan IN ('plus','vip','premium')),
 status text NOT NULL CHECK (status IN ('active','expired','cancelled')),
 current_period_start timestamptz,
 current_period_end timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.membership_payments (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 plan text NOT NULL CHECK (plan IN ('plus','vip','premium')),
 amount_kes integer NOT NULL,
 currency text NOT NULL DEFAULT 'KES',
 reference text NOT NULL UNIQUE,
 status text NOT NULL CHECK (status IN ('pending','successful','failed','captured_unapplied')),
 paid_at timestamptz,
 subscription_id uuid REFERENCES public.membership_subscriptions(id),
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.profile_skin_purchases (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
 skin_id text NOT NULL,
 status text NOT NULL CHECK (status IN ('pending','successful','failed','captured_unapplied'))
);
CREATE TABLE public.profile_skin_selections (
 user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 skin_id text NOT NULL,
 updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE ON public.membership_payments, public.membership_subscriptions,
 public.profile_skin_purchases, public.profile_skin_selections, public.profiles TO service_role;
INSERT INTO auth.users(id) VALUES
 ('00000000-0000-0000-0000-000000000001'),
 ('00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-000000000004');
INSERT INTO public.profiles(id) SELECT id FROM auth.users;
INSERT INTO public.membership_subscriptions(user_id,plan,status,current_period_start,current_period_end)
VALUES
 ('00000000-0000-0000-0000-000000000001','plus','active',now()-interval '10 days',now()+interval '20 days'),
 ('00000000-0000-0000-0000-000000000001','vip','active',now()-interval '5 days',now()+interval '25 days'),
 ('00000000-0000-0000-0000-000000000002','plus','active',now()-interval '30 days',now()),
 ('00000000-0000-0000-0000-000000000003','vip','active',now()-interval '60 days',now()-interval '1 second');
INSERT INTO public.membership_payments(user_id,plan,amount_kes,reference,status)
VALUES
 ('00000000-0000-0000-0000-000000000001','premium',799,'renewal-early','pending'),
 ('00000000-0000-0000-0000-000000000002','plus',299,'renewal-expiry','pending'),
 ('00000000-0000-0000-0000-000000000003','vip',499,'renewal-expired','pending');
-- A pending payment can remain after account anonymization; it must never create membership.
INSERT INTO public.membership_payments(user_id,plan,amount_kes,reference,status)
VALUES (NULL,'plus',299,'renewal-deleted-account','pending');
