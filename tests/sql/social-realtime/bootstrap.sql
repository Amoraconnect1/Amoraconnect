\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

DROP TABLE IF EXISTS public.amora_music_shares CASCADE;
DROP TABLE IF EXISTS public.amora_event_rsvps CASCADE;
DROP TABLE IF EXISTS public.amora_events CASCADE;
DROP TABLE IF EXISTS public.amora_community_posts CASCADE;
DROP TABLE IF EXISTS public.amora_community_members CASCADE;
DROP TABLE IF EXISTS public.amora_communities CASCADE;
DROP TABLE IF EXISTS public.amora_group_date_members CASCADE;
DROP TABLE IF EXISTS public.amora_group_dates CASCADE;

ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS avatar_url text;
ALTER TABLE public.notifications
  ADD COLUMN IF NOT EXISTS title text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS body text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS read_at timestamptz;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DO $publication$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname='supabase_realtime') THEN
  EXECUTE 'CREATE PUBLICATION supabase_realtime';
 END IF;
END
$publication$;

DO $messages$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM pg_publication_tables
  WHERE pubname='supabase_realtime' AND schemaname='public' AND tablename='messages'
 ) THEN
  EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.messages';
 END IF;
END
$messages$;

DO $notification_policy$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM pg_policies
  WHERE schemaname='public' AND tablename='notifications'
    AND policyname='Users can read their own notifications'
 ) THEN
  CREATE POLICY "Users can read their own notifications"
  ON public.notifications FOR SELECT TO authenticated
  USING (user_id=(SELECT auth.uid()));
 END IF;
END
$notification_policy$;
