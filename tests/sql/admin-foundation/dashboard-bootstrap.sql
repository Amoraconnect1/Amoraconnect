\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

-- Mirror the current live report table, which has reviewed_at but not the two
-- admin-audit columns added by the production dashboard migration.
ALTER TABLE public.member_reports
  DROP CONSTRAINT IF EXISTS member_reports_reviewed_by_fkey,
  DROP CONSTRAINT IF EXISTS member_reports_review_note_check;
ALTER TABLE public.member_reports
  DROP COLUMN IF EXISTS reviewed_by,
  DROP COLUMN IF EXISTS review_note;
