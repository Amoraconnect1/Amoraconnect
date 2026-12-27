\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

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
