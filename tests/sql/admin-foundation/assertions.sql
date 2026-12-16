\set ON_ERROR_STOP on

-- Backfill assertions use rows seeded before the foundation migration.
DO $defaults$
BEGIN
 IF EXISTS (SELECT 1 FROM public.profiles WHERE is_verified OR incognito_enabled) THEN
   RAISE EXCEPTION 'Existing profiles must remain unverified and discoverable by default';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM public.messages WHERE body='legacy text before migration' AND message_type='text' AND read_at IS NULL) THEN
   RAISE EXCEPTION 'Existing messages must backfill as unread text';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM public.moments WHERE media_path LIKE '%legacy-moment.jpg' AND expires_at=created_at+interval '24 hours') THEN
   RAISE EXCEPTION 'Existing Moments must receive a 24-hour expiry';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM public.profile_likes WHERE is_priority=false) THEN
   RAISE EXCEPTION 'Existing likes must remain ordinary likes';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM public.member_reports WHERE details='legacy report before migration' AND review_note IS NULL AND reviewed_by IS NULL) THEN
   RAISE EXCEPTION 'Existing reports must be preserved with nullable review metadata';
 END IF;
END
$defaults$;

-- Moment expiry must follow the row's created_at, including imported timestamps.
DO $moment_expiry$
DECLARE
  v_old_id uuid;
  v_default_id uuid;
  v_explicit_id uuid;
  v_created_at timestamptz;
BEGIN
  INSERT INTO public.moments(user_id,media_path,media_type,created_at)
  VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
          'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/imported-old.jpg','image',
          now()-interval '3 days')
  RETURNING id INTO v_old_id;

  IF NOT EXISTS (
    SELECT 1 FROM public.moments
    WHERE id=v_old_id AND expires_at=created_at+interval '24 hours'
  ) THEN
    RAISE EXCEPTION 'Imported Moment expiry must be based on its supplied historical created_at';
  END IF;

  INSERT INTO public.moments(user_id,media_path,media_type)
  VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
          'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/default-created-at.jpg','image')
  RETURNING id,created_at INTO v_default_id,v_created_at;

  IF NOT EXISTS (
    SELECT 1 FROM public.moments
    WHERE id=v_default_id AND expires_at=created_at+interval '24 hours'
  ) THEN
    RAISE EXCEPTION 'New Moment default expiry must be exactly 24 hours after created_at';
  END IF;

  INSERT INTO public.moments(user_id,media_path,media_type,created_at,expires_at)
  VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
          'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/explicit-expiry.jpg','image',
          now(),now()+interval '1 hour')
  RETURNING id INTO v_explicit_id;

  IF NOT EXISTS (
    SELECT 1 FROM public.moments
    WHERE id=v_explicit_id AND expires_at=created_at+interval '1 hour'
  ) THEN
    RAISE EXCEPTION 'A valid explicit Moment expiry must be preserved';
  END IF;

  UPDATE public.moments SET created_at=now()-interval '2 days'
  WHERE id=v_default_id;

  IF NOT EXISTS (
    SELECT 1 FROM public.moments
    WHERE id=v_default_id AND expires_at=created_at+interval '24 hours'
  ) THEN
    RAISE EXCEPTION 'Changing created_at without an explicit expiry change must recompute expiry';
  END IF;

  BEGIN
    INSERT INTO public.moments(user_id,media_path,media_type,created_at,expires_at)
    VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/too-long-expiry.jpg','image',
            now(),now()+interval '24 hours 1 second');
    RAISE EXCEPTION 'Moment expiry even one second beyond 24 hours must be rejected';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
END
$moment_expiry$;

-- Incognito is an enforced visibility state, not merely a stored preference.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',false);
UPDATE public.profiles SET incognito_enabled=true WHERE id=auth.uid();
DO $incognito_owner$
BEGIN
 IF (SELECT count(*) FROM public.profiles WHERE id=auth.uid()) <> 1 THEN
   RAISE EXCEPTION 'A member must still see their own profile while incognito';
 END IF;
END
$incognito_owner$;
RESET ROLE;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-cccc-4ccc-8ccc-ccccccccccc3',false);
DO $incognito_other$
BEGIN
 IF (SELECT count(*) FROM public.profiles WHERE id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2') <> 0 THEN
   RAISE EXCEPTION 'Other members must not see an incognito profile';
 END IF;
 BEGIN
   INSERT INTO public.profile_likes(from_user_id,to_user_id)
   VALUES (auth.uid(),'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2');
   RAISE EXCEPTION 'Members must not like an incognito profile';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$incognito_other$;
RESET ROLE;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',false);
UPDATE public.profiles SET incognito_enabled=false WHERE id=auth.uid();
RESET ROLE;
RESET request.jwt.claim.sub;

-- Create the owner administrator only in this disposable fixture.
INSERT INTO public.amora_admins(user_id)
VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1');

-- A member can submit/read their own verification request and upload their own selfie.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',false);
INSERT INTO public.verification_requests(user_id,selfie_path)
VALUES (auth.uid(),auth.uid()::text || '/selfie.webp');
INSERT INTO storage.objects(bucket_id,name,owner_id)
VALUES ('verification-selfies',auth.uid()::text || '/selfie.webp',auth.uid()::text);
DO $member$
DECLARE v_request uuid;
BEGIN
 IF (SELECT count(*) FROM public.verification_requests) <> 1 THEN
   RAISE EXCEPTION 'Member should read own verification request';
 END IF;
 IF public.is_amora_admin() THEN RAISE EXCEPTION 'Ordinary member must not be admin'; END IF;
 SELECT id INTO v_request FROM public.verification_requests WHERE user_id=auth.uid();
 BEGIN
   PERFORM public.admin_list_verification_requests();
   RAISE EXCEPTION 'Non-admin must not list verification requests';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
   PERFORM public.admin_review_verification_request(v_request,'approved','unauthorized');
   RAISE EXCEPTION 'Non-admin must not review verification requests';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
   PERFORM public.admin_list_member_reports();
   RAISE EXCEPTION 'Non-admin must not list moderation reports';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
   UPDATE public.profiles SET is_verified=true WHERE id=auth.uid();
   RAISE EXCEPTION 'Non-admin must not change verified flag';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 IF (SELECT public FROM storage.buckets WHERE id='verification-selfies') THEN
   RAISE EXCEPTION 'Verification selfie bucket must remain private';
 END IF;
END
$member$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- A different member cannot read the first member's report or verification request.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-cccc-4ccc-8ccc-ccccccccccc3',false);
DO $isolation$
BEGIN
 IF (SELECT count(*) FROM public.verification_requests) <> 0 THEN
   RAISE EXCEPTION 'Verification requests must be owner-private';
 END IF;
 IF (SELECT count(*) FROM public.member_reports) <> 0 THEN
   RAISE EXCEPTION 'Reports must be reporter-private';
 END IF;
END
$isolation$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- Admin can read pending verification, review it, and read the private selfie object.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',false);
DO $admin$
DECLARE v_request uuid;
BEGIN
 IF NOT public.is_amora_admin() THEN RAISE EXCEPTION 'Owner admin should be recognized'; END IF;
 SELECT request_id INTO v_request FROM public.admin_list_verification_requests();
 IF v_request IS NULL THEN RAISE EXCEPTION 'Admin queue should contain pending request'; END IF;
 IF (SELECT count(*) FROM storage.objects WHERE bucket_id='verification-selfies') <> 1 THEN
   RAISE EXCEPTION 'Admin should be able to read private selfie metadata/object under policy';
 END IF;
 PERFORM public.admin_review_verification_request(v_request,'approved','Identity checked');
 IF NOT (SELECT is_verified FROM public.profiles WHERE id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2') THEN
   RAISE EXCEPTION 'Approved verification must update profile flag';
 END IF;
END
$admin$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- Member report workflow and admin moderation queue/review.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',false);
INSERT INTO public.member_reports(reporter_id,reported_user_id,reason,details)
VALUES (auth.uid(),'cccccccc-cccc-4ccc-8ccc-ccccccccccc3','harassment','test report');
DO $report_owner$
BEGIN
 IF (SELECT count(*) FROM public.member_reports) <> 2 THEN
   RAISE EXCEPTION 'Reporter should read both their legacy and newly submitted reports';
 END IF;
END
$report_owner$;
RESET ROLE;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',false);
DO $report_admin$
DECLARE v_report uuid;
BEGIN
 SELECT report_id INTO v_report FROM public.admin_list_member_reports() WHERE reason='harassment' AND details='test report';
 IF v_report IS NULL THEN RAISE EXCEPTION 'Admin queue should include pending report'; END IF;
 PERFORM public.admin_review_member_report(v_report,'resolved','Reviewed');
 IF EXISTS (SELECT 1 FROM public.admin_list_member_reports() WHERE report_id=v_report) THEN
   RAISE EXCEPTION 'Resolved report should leave the pending/reviewing admin queue';
 END IF;
END
$report_admin$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- Inspect the stored reviewer fields as the trusted fixture owner, not through
-- the reporter-only member RLS policy.
DO $report_audit$
BEGIN
 IF NOT EXISTS (
   SELECT 1 FROM public.member_reports
   WHERE reason='harassment' AND status='resolved'
     AND reviewed_by='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'
     AND review_note='Reviewed'
 ) THEN
   RAISE EXCEPTION 'Admin review should record reviewer, status and note';
 END IF;
END
$report_audit$;

-- Block creation atomically removes mutual likes and an existing match.
INSERT INTO public.profile_likes(from_user_id,to_user_id) VALUES
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','cccccccc-cccc-4ccc-8ccc-ccccccccccc3')
ON CONFLICT DO NOTHING;
INSERT INTO public.profile_likes(from_user_id,to_user_id) VALUES
 ('cccccccc-cccc-4ccc-8ccc-ccccccccccc3','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2');
INSERT INTO public.matches(user_a,user_b)
VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','cccccccc-cccc-4ccc-8ccc-ccccccccccc3');

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',false);
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES (auth.uid(),'cccccccc-cccc-4ccc-8ccc-ccccccccccc3');
RESET ROLE;
RESET request.jwt.claim.sub;

DO $block$
BEGIN
 IF EXISTS (SELECT 1 FROM public.profile_likes WHERE
   (from_user_id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2' AND to_user_id='cccccccc-cccc-4ccc-8ccc-ccccccccccc3')
   OR (from_user_id='cccccccc-cccc-4ccc-8ccc-ccccccccccc3' AND to_user_id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2')) THEN
   RAISE EXCEPTION 'Blocking must remove both directional likes';
 END IF;
 IF EXISTS (SELECT 1 FROM public.matches WHERE
   (user_a='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2' AND user_b='cccccccc-cccc-4ccc-8ccc-ccccccccccc3')
   OR (user_a='cccccccc-cccc-4ccc-8ccc-ccccccccccc3' AND user_b='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2')) THEN
   RAISE EXCEPTION 'Blocking must remove the existing match';
 END IF;
END
$block$;

-- Recreate a match and verify unmatch is caller-scoped and removes both likes.
INSERT INTO public.profile_likes(from_user_id,to_user_id) VALUES
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','cccccccc-cccc-4ccc-8ccc-ccccccccccc3'),
 ('cccccccc-cccc-4ccc-8ccc-ccccccccccc3','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2');
INSERT INTO public.matches(user_a,user_b)
VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','cccccccc-cccc-4ccc-8ccc-ccccccccccc3');

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',false);
DO $unmatch$
DECLARE v_match uuid;
BEGIN
 SELECT id INTO v_match FROM public.matches
 WHERE user_a=auth.uid() OR user_b=auth.uid();
 IF public.unmatch_amora_member(v_match) IS DISTINCT FROM true THEN
   RAISE EXCEPTION 'Member should be able to unmatch their own match';
 END IF;
 IF public.unmatch_amora_member('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee5') IS DISTINCT FROM false THEN
   RAISE EXCEPTION 'Unmatch must return false for another/nonexistent match';
 END IF;
END
$unmatch$;
RESET ROLE;
RESET request.jwt.claim.sub;

DO $acl$
BEGIN
 IF has_table_privilege('authenticated','public.amora_admins','SELECT')
    OR has_table_privilege('authenticated','public.amora_admins','INSERT')
    OR has_table_privilege('authenticated','public.amora_admins','UPDATE')
    OR has_table_privilege('authenticated','public.amora_admins','DELETE')
    OR has_table_privilege('anon','public.amora_admins','SELECT')
    OR has_table_privilege('anon','public.amora_admins','INSERT') THEN
   RAISE EXCEPTION 'Admin registry must not be readable or writable by API roles';
 END IF;
 IF has_function_privilege('anon','public.is_amora_admin()','EXECUTE') THEN
   RAISE EXCEPTION 'Anon must not execute admin predicate';
 END IF;
 IF has_function_privilege('anon','public.admin_list_member_reports()','EXECUTE')
    OR has_function_privilege('anon','public.admin_review_member_report(uuid,text,text)','EXECUTE') THEN
   RAISE EXCEPTION 'Anon must not execute moderation RPCs';
 END IF;
 IF NOT has_function_privilege('authenticated','public.admin_list_member_reports()','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.admin_review_member_report(uuid,text,text)','EXECUTE') THEN
   RAISE EXCEPTION 'Authenticated may invoke RPCs only because internal admin guard checks authorization';
 END IF;
END
$acl$;

SELECT 'profile, identity, moderation and blocking assertions passed' AS result;
