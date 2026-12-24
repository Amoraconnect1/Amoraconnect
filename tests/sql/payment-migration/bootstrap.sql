-- Minimal production-shaped PostgreSQL fixture for the Group 5 migration.
-- The table columns, checks, unique keys and foreign keys mirror the read-only
-- production catalog snapshot recorded on 2026-12-16. This is disposable CI data.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

DO $roles$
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
$roles$;

CREATE SCHEMA auth;
CREATE TABLE auth.users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid()
);

CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql
STABLE
AS $auth_uid$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$auth_uid$;

CREATE SCHEMA storage;
GRANT USAGE ON SCHEMA auth, storage TO authenticated, service_role;
CREATE TABLE storage.objects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_id text,
  name text,
  owner_id text,
  owner uuid
);

CREATE OR REPLACE FUNCTION storage.foldername(p_name text)
RETURNS text[]
LANGUAGE sql
IMMUTABLE
AS $foldername$
  SELECT string_to_array(p_name, '/')
$foldername$;

ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON storage.objects TO authenticated;

CREATE POLICY "Members can upload their own profile photos"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id='avatars' AND (storage.foldername(name))[1]=(SELECT auth.uid())::text);

CREATE POLICY "Members can update their own profile photos"
ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id='avatars' AND (storage.foldername(name))[1]=(SELECT auth.uid())::text)
WITH CHECK (bucket_id='avatars' AND (storage.foldername(name))[1]=(SELECT auth.uid())::text);

CREATE POLICY "Signed-in members can upload their own moments"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id='moments' AND (storage.foldername(name))[1]=(SELECT auth.uid())::text);

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username text NOT NULL,
  display_name text NOT NULL
);

CREATE TABLE public.moments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  moderation_status text NOT NULL DEFAULT 'pending'
);
ALTER TABLE public.moments ENABLE ROW LEVEL SECURITY;
GRANT INSERT ON public.moments TO authenticated;
CREATE POLICY "Members can submit their own pending moments"
ON public.moments FOR INSERT TO authenticated
WITH CHECK ((SELECT auth.uid())=user_id AND moderation_status='pending');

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

CREATE OR REPLACE FUNCTION public.is_amora_admin()
RETURNS boolean
LANGUAGE sql
STABLE
AS $is_admin$ SELECT true $is_admin$;

CREATE OR REPLACE FUNCTION public.is_amora_staff(p_permission text)
RETURNS boolean
LANGUAGE sql
STABLE
AS $is_staff$ SELECT p_permission='reports' $is_staff$;

CREATE OR REPLACE FUNCTION public.admin_list_member_reports()
RETURNS TABLE(
  report_id uuid,
  reported_user_id uuid,
  reported_username text,
  reported_display_name text,
  reporter_username text,
  reporter_display_name text,
  reason text,
  details text,
  status text,
  created_at timestamptz
)
LANGUAGE sql
STABLE
AS $admin_stub$
  SELECT r.id, r.reported_user_id, null::text, null::text, null::text, null::text,
         r.reason, r.details, r.status, r.created_at
  FROM public.member_reports r
  WHERE false
$admin_stub$;

CREATE TABLE public.member_report_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id uuid NOT NULL REFERENCES public.member_reports(id) ON DELETE CASCADE,
  reviewer_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  previous_status text NOT NULL CHECK (previous_status IN ('pending','reviewing')),
  new_status text NOT NULL CHECK (new_status IN ('reviewing','resolved','dismissed')),
  review_note text,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.member_report_reviews TO service_role;

ALTER TABLE public.member_reports
  ADD COLUMN target_type text,
  ADD COLUMN target_id uuid,
  ADD CONSTRAINT member_reports_target_check
    CHECK (
      (target_type IS NULL AND target_id IS NULL)
      OR (target_type IN ('community_post','event','group_date','music_share') AND target_id IS NOT NULL)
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
