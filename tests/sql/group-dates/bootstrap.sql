\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

-- The shared release fixture contains deliberately simplified feature tables
-- for read-gate tests. Replace only Group Dates placeholders with a clean
-- production-baseline absence before applying the production-specific draft.
DROP TABLE IF EXISTS public.amora_group_date_members CASCADE;
DROP TABLE IF EXISTS public.amora_group_dates CASCADE;

-- Production profiles include avatar_url; add it to the smaller shared test fixture.
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS avatar_url text;
