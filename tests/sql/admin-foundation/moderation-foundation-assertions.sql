\\set ON_ERROR_STOP on

-- This test is run against the dashboard fixture, which deliberately mirrors
-- production before the moderation audit columns are added.
DO $before$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='member_reports' AND column_name IN ('reviewed_by','review_note')) THEN
    RAISE EXCEPTION 'Fixture must begin without moderation audit columns';
  END IF;
  IF (SELECT count(*) FROM public.member_reports) <> 1 THEN
    RAISE EXCEPTION 'Legacy report fixture row is missing';
  END IF;
END
$before$;

\\i supabase/production/drafts/20261224_member_report_moderation_foundation_DRAFT.sql

DO $after$
DECLARE v_report_id uuid;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='member_reports' AND column_name='reviewed_by'
      AND data_type='uuid' AND is_nullable='YES') THEN
    RAISE EXCEPTION 'reviewed_by must be nullable UUID';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='member_reports' AND column_name='review_note'
      AND data_type='text' AND is_nullable='YES') THEN
    RAISE EXCEPTION 'review_note must be nullable text';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint
    WHERE conrelid='public.member_reports'::regclass AND conname='member_reports_reviewed_by_fkey'
      AND contype='f' AND confdeltype='n') THEN
    RAISE EXCEPTION 'Reviewer FK must use ON DELETE SET NULL';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint
    WHERE conrelid='public.member_reports'::regclass AND conname='member_reports_review_note_check'
      AND contype='c') THEN
    RAISE EXCEPTION 'Review note length constraint is missing';
  END IF;
  SELECT id INTO v_report_id FROM public.member_reports WHERE details='legacy report before migration';
  IF v_report_id IS NULL THEN RAISE EXCEPTION 'Legacy report was not preserved'; END IF;
  UPDATE public.member_reports SET review_note=repeat('x',500),reviewed_by='cccccccc-cccc-4ccc-8ccc-ccccccccccc3'
    WHERE id=v_report_id;
  BEGIN
    UPDATE public.member_reports SET review_note=repeat('x',501) WHERE id=v_report_id;
    RAISE EXCEPTION '501-character moderator note must be rejected';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  UPDATE public.member_reports SET review_note=NULL,reviewed_by=NULL WHERE id=v_report_id;
END
$after$;

DO $acl$
BEGIN
  IF has_table_privilege('authenticated','public.member_reports','UPDATE') THEN
    RAISE EXCEPTION 'Authenticated members must not gain direct report UPDATE access';
  END IF;
END
$acl$;

SELECT 'production-shaped report moderation foundation assertions passed' AS result;
