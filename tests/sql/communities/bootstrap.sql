\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

-- Replace simplified shared-fixture community placeholders with the absent
-- production baseline before applying the production-specific Communities draft.
DROP TABLE IF EXISTS public.amora_community_posts CASCADE;
DROP TABLE IF EXISTS public.amora_community_members CASCADE;
DROP TABLE IF EXISTS public.amora_communities CASCADE;

-- Replace Group Dates placeholders too, so the fixture can apply the same ordered
-- production notification dependency chain as the live cutover.
DROP TABLE IF EXISTS public.amora_group_date_members CASCADE;
DROP TABLE IF EXISTS public.amora_group_dates CASCADE;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS avatar_url text;
ALTER TABLE public.notifications
  ADD COLUMN IF NOT EXISTS title text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS body text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS read_at timestamptz;
