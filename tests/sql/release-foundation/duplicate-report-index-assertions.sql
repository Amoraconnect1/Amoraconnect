\set ON_ERROR_STOP on
DO $assert$
BEGIN
  IF to_regclass('public.member_reports_admin_queue_idx') IS NULL THEN
    RAISE EXCEPTION 'Retained admin queue index is missing';
  END IF;
  IF to_regclass('public.member_reports_status_created_idx') IS NOT NULL THEN
    RAISE EXCEPTION 'Duplicate status/created_at index was not removed';
  END IF;
  IF pg_get_indexdef('public.member_reports_admin_queue_idx'::regclass)
       NOT LIKE '%(status, created_at DESC)%' THEN
    RAISE EXCEPTION 'Retained report queue index has an unexpected definition';
  END IF;
END
$assert$;
SELECT 'duplicate report index cleanup assertions passed' AS result;
