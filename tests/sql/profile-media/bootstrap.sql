\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql
UPDATE public.profiles SET visibility='private',is_discoverable=false WHERE id='00000000-0000-0000-0000-000000000001';
UPDATE public.profiles SET visibility='members',is_discoverable=true WHERE id='00000000-0000-0000-0000-000000000002';
