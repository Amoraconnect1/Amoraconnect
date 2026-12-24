\set ON_ERROR_STOP on

-- Seed one owner admin only in this disposable fixture.
INSERT INTO public.amora_admins(user_id)
VALUES ('00000000-0000-0000-0000-000000000005')
ON CONFLICT (user_id) DO NOTHING;

-- Reporter can submit/read their own report, but cannot update review fields.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
INSERT INTO public.member_reports(reporter_id,reported_user_id,reason,details)
VALUES (auth.uid(),'00000000-0000-0000-0000-000000000002','spam','Admin dashboard test report');
DO $reporter$
BEGIN
  IF (SELECT count(*) FROM public.member_reports) <> 1 THEN
    RAISE EXCEPTION 'Reporter should read their own report';
  END IF;
  BEGIN
    UPDATE public.member_reports SET status='resolved' WHERE details='Admin dashboard test report';
    RAISE EXCEPTION 'Reporter must not review their own report';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.admin_list_amora_settings();
    RAISE EXCEPTION 'Non-admin must not list admin settings';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.admin_update_amora_setting('maintenance_mode',true);
    RAISE EXCEPTION 'Non-admin must not change settings';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.admin_list_member_reports();
    RAISE EXCEPTION 'Non-admin must not list reports';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM count(*) FROM public.member_report_reviews;
    RAISE EXCEPTION 'Reporter must not read internal moderator notes';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$reporter$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- An unrelated member cannot read the reporter's report.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $other_member$
BEGIN
  IF (SELECT count(*) FROM public.member_reports) <> 0 THEN
    RAISE EXCEPTION 'Other member must not read submitted reports';
  END IF;
END
$other_member$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Owner admin can list settings, update an allowlisted flag, and review reports.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $admin$
DECLARE v_count integer; v_report uuid;
BEGIN
  SELECT count(*) INTO v_count FROM public.admin_list_amora_settings();
  IF v_count <> 8 THEN RAISE EXCEPTION 'Admin should see exactly eight allowlisted settings'; END IF;

  PERFORM public.admin_update_amora_setting('maintenance_mode',true);
  IF public.is_amora_app_available() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Admin should retain access while maintenance is enabled';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.admin_list_amora_settings()
    WHERE setting_key='maintenance_mode'
      AND setting_value=true
      AND updated_by='00000000-0000-0000-0000-000000000005'
  ) THEN RAISE EXCEPTION 'Admin setting change must record actor and value'; END IF;

  BEGIN
    PERFORM public.admin_update_amora_setting('updated_by',true);
    RAISE EXCEPTION 'Admin cannot update non-allowlisted settings';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;

  SELECT report_id INTO v_report
  FROM public.admin_list_member_reports()
  WHERE details='Admin dashboard test report';
  IF v_report IS NULL THEN RAISE EXCEPTION 'Admin queue should include pending report'; END IF;

  PERFORM public.admin_review_member_report(v_report,'resolved','Reviewed by owner admin');
  IF EXISTS (SELECT 1 FROM public.admin_list_member_reports() WHERE report_id=v_report) THEN
    RAISE EXCEPTION 'Resolved report must leave the admin queue';
  END IF;
END
$admin$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Reviewer identity and internal note are kept in the private audit table;
-- only the public status/timestamp remain on the reporter-readable report row.
DO $audit$
DECLARE v_report_id uuid;
BEGIN
  SELECT id INTO v_report_id FROM public.member_reports
  WHERE details='Admin dashboard test report' AND status='resolved' AND reviewed_at IS NOT NULL;
  IF v_report_id IS NULL THEN RAISE EXCEPTION 'Report status review was not recorded'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.member_report_reviews
    WHERE report_id=v_report_id
      AND reviewer_id='00000000-0000-0000-0000-000000000005'
      AND previous_status='pending'
      AND new_status='resolved'
      AND review_note='Reviewed by owner admin'
  ) THEN RAISE EXCEPTION 'Private report review audit was not recorded'; END IF;
  IF NOT (SELECT reloptions @> ARRAY['security_invoker=true']
          FROM pg_class WHERE oid='public.amora_public_feature_flags'::regclass) THEN
    RAISE EXCEPTION 'Public feature view security mode changed';
  END IF;
  IF (SELECT prosecdef FROM pg_proc WHERE oid='public.get_amora_public_settings()'::regprocedure) THEN
    RAISE EXCEPTION 'Public settings RPC must remain invoker-security';
  END IF;
END
$audit$;

SELECT 'Owner admin dashboard settings and moderation assertions passed' AS result;
