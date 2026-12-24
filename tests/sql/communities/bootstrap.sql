\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

-- Replace simplified shared-fixture community placeholders with the absent
-- production baseline before applying the production-specific Communities draft.
DROP TABLE IF EXISTS public.amora_community_posts CASCADE;
DROP TABLE IF EXISTS public.amora_community_members CASCADE;
DROP TABLE IF EXISTS public.amora_communities CASCADE;
