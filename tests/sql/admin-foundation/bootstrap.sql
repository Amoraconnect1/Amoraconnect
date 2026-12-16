-- Disposable PostgreSQL fixture for profile, identity, moderation and blocking drafts.
-- This is a compatibility/security harness, not a production database clone.
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;

CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), email text UNIQUE);
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid LANGUAGE sql STABLE
AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
GRANT USAGE ON SCHEMA auth TO authenticated, service_role;

CREATE SCHEMA storage;
CREATE TABLE storage.buckets (
  id text PRIMARY KEY, name text NOT NULL, public boolean NOT NULL DEFAULT false,
  file_size_limit bigint, allowed_mime_types text[]
);
CREATE TABLE storage.objects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), bucket_id text NOT NULL,
  name text NOT NULL, owner_id text, owner uuid
);
CREATE OR REPLACE FUNCTION storage.foldername(p_name text)
RETURNS text[] LANGUAGE sql IMMUTABLE
AS $$ SELECT string_to_array(p_name, '/') $$;
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA storage TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON storage.objects TO authenticated;
GRANT SELECT ON storage.buckets TO authenticated;

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username text NOT NULL UNIQUE, display_name text NOT NULL,
  bio text NOT NULL DEFAULT '', avatar_url text, country text,
  visibility text NOT NULL DEFAULT 'members',
  is_discoverable boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
GRANT SELECT, UPDATE ON public.profiles TO authenticated;
CREATE POLICY "Users can view discoverable member profiles" ON public.profiles
  FOR SELECT TO authenticated USING (
    (SELECT auth.uid())=id OR
    (is_discoverable=true AND visibility IN ('public','members'))
  );
CREATE POLICY profiles_update_self ON public.profiles
  FOR UPDATE TO authenticated USING (id=(SELECT auth.uid()))
  WITH CHECK (id=(SELECT auth.uid()));

CREATE TABLE public.messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id uuid NOT NULL, sender_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  body text NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE ON public.messages TO authenticated;

CREATE TABLE public.moments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  media_path text NOT NULL, media_type text NOT NULL,
  caption text NOT NULL DEFAULT '', moderation_status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.moments ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.moments TO authenticated;

CREATE TABLE public.profile_likes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  from_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  to_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(from_user_id,to_user_id),
  CHECK(from_user_id <> to_user_id)
);
ALTER TABLE public.profile_likes ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON public.profile_likes TO authenticated;
CREATE POLICY "Members can like another profile once" ON public.profile_likes
  FOR INSERT TO authenticated WITH CHECK (
    (SELECT auth.uid())=from_user_id
    AND from_user_id <> to_user_id
    AND EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id=profile_likes.to_user_id
        AND p.is_discoverable=true
        AND p.visibility IN ('public','members')
    )
  );

CREATE TABLE public.member_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  reported_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  reason text NOT NULL CHECK (reason IN ('fake_profile','harassment','inappropriate_content','spam','underage','scam','other')),
  details text NOT NULL DEFAULT '' CHECK (char_length(details) <= 1000),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','reviewing','resolved','dismissed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  CONSTRAINT member_reports_not_self CHECK(reporter_id <> reported_user_id)
);
ALTER TABLE public.member_reports ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.member_reports TO authenticated;
CREATE POLICY member_reports_select_reporter ON public.member_reports
  FOR SELECT TO authenticated USING (reporter_id=(SELECT auth.uid()));
CREATE POLICY member_reports_insert_reporter ON public.member_reports
  FOR INSERT TO authenticated WITH CHECK (
    reporter_id=(SELECT auth.uid()) AND reporter_id <> reported_user_id
  );

CREATE TABLE public.user_blocks (
  blocker_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  blocked_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(blocker_id,blocked_user_id),
  CHECK(blocker_id <> blocked_user_id)
);
ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON public.user_blocks TO authenticated;
CREATE POLICY user_blocks_select_owner ON public.user_blocks
  FOR SELECT TO authenticated USING (blocker_id=(SELECT auth.uid()));
CREATE POLICY user_blocks_insert_owner ON public.user_blocks
  FOR INSERT TO authenticated WITH CHECK (blocker_id=(SELECT auth.uid()));
CREATE POLICY user_blocks_delete_owner ON public.user_blocks
  FOR DELETE TO authenticated USING (blocker_id=(SELECT auth.uid()));

CREATE TABLE public.matches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_a uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  user_b uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK(user_a <> user_b),
  UNIQUE(user_a,user_b)
);
ALTER TABLE public.matches ENABLE ROW LEVEL SECURITY;
GRANT SELECT, DELETE ON public.matches TO authenticated;
CREATE POLICY matches_select_member ON public.matches
  FOR SELECT TO authenticated USING ((SELECT auth.uid()) IN (user_a,user_b));

INSERT INTO auth.users(id,email) VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','owner@amora.test'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','member-b@amora.test'),
 ('cccccccc-cccc-4ccc-8ccc-ccccccccccc3','member-c@amora.test');
INSERT INTO public.profiles(id,username,display_name) VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','owner','Owner'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','memberb','Member B'),
 ('cccccccc-cccc-4ccc-8ccc-ccccccccccc3','memberc','Member C');

-- Legacy rows exist before the additive foundation is applied.
INSERT INTO public.messages(conversation_id,sender_id,body)
VALUES ('dddddddd-dddd-4ddd-8ddd-ddddddddddd4','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','legacy text before migration');
INSERT INTO public.moments(user_id,media_path,media_type,created_at)
VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
        'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/legacy-moment.jpg','image',
        now()-interval '2 hours');
INSERT INTO public.profile_likes(from_user_id,to_user_id)
VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','cccccccc-cccc-4ccc-8ccc-ccccccccccc3');
INSERT INTO public.member_reports(reporter_id,reported_user_id,reason,details)
VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
        'cccccccc-cccc-4ccc-8ccc-ccccccccccc3','spam','legacy report before migration');
