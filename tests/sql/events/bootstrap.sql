\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

-- Replace the simplified development-style event placeholders with the
-- absent production baseline before applying the production-specific draft.
DROP TABLE IF EXISTS public.amora_event_rsvps CASCADE;
DROP TABLE IF EXISTS public.amora_events CASCADE;
