-- Assertions for 20261216_account_deletion_payment_retention_DRAFT.sql.
\set ON_ERROR_STOP on

-- Model the optional content-report target columns after the retention trigger
-- has been installed; its dynamic cleanup must handle this later-added extension.
ALTER TABLE public.member_reports
  ADD COLUMN IF NOT EXISTS target_type text,
  ADD COLUMN IF NOT EXISTS target_id uuid;

INSERT INTO auth.users (id) VALUES
  ('10000000-0000-0000-0000-000000000001'),
  ('10000000-0000-0000-0000-000000000002'),
  ('10000000-0000-0000-0000-000000000003'),
  ('10000000-0000-0000-0000-000000000004');

-- Both completed and pending membership transactions must survive deletion.
INSERT INTO public.profiles (id,username,display_name) VALUES
  ('10000000-0000-0000-0000-000000000001','deleted-user','Deleted User'),
  ('10000000-0000-0000-0000-000000000002','reporter-b','Reporter B'),
  ('10000000-0000-0000-0000-000000000003','reported-c','Reported C'),
  ('10000000-0000-0000-0000-000000000004','deleted-user-d','Deleted User D');

INSERT INTO public.membership_payments
  (user_id, plan, amount_kes, reference, status, paid_at)
VALUES
  ('10000000-0000-0000-0000-000000000001', 'plus', 299, 'retain-membership-success', 'successful', now()),
  ('10000000-0000-0000-0000-000000000001', 'vip', 499, 'late-membership-after-delete', 'pending', null);

-- A captured provider charge with no surviving member link must appear in the
-- owner-only reconciliation queue without exposing any account identifier.
INSERT INTO public.membership_payments
  (user_id,plan,amount_kes,currency,provider,reference,status,paid_at)
VALUES
  (null,'plus',299,'KES','paystack','captured-deleted-member','captured_unapplied',now());

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000001',false);
DO $captured_admin_queue$
DECLARE v_count integer; v_amount integer; v_membership integer; v_skin integer;
BEGIN
 SELECT count(*),coalesce(sum(amount_kes),0),
   count(*) FILTER (WHERE payment_kind='membership' AND reference='captured-deleted-member'),
   count(*) FILTER (WHERE payment_kind='skin' AND reference='fixture-skin-captured')
 INTO v_count,v_amount,v_membership,v_skin
 FROM public.admin_list_captured_unapplied_payments()
 WHERE reference IN ('captured-deleted-member','fixture-skin-captured');
 IF v_count<>2 OR v_amount<>369 OR v_membership<>1 OR v_skin<>1 THEN
  RAISE EXCEPTION 'Owner reconciliation queue missing expected deleted-member records: count=%, amount=%, membership=%, skin=%',v_count,v_amount,v_membership,v_skin;
 END IF;
END
$captured_admin_queue$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Legacy skin payment summaries are also retained, but no longer grant a deleted account an entitlement.
INSERT INTO public.profile_skin_purchases
  (user_id, skin_id, amount_kes, reference, status, paid_at)
VALUES
  ('10000000-0000-0000-0000-000000000001', 'obsidian-diamond', 70, 'retain-skin-success', 'successful', now()),
  ('10000000-0000-0000-0000-000000000004', 'obsidian-diamond', 70, 'late-skin-after-delete', 'pending', null);

-- A participant deletion anonymizes the entire report, not just the deleted side.
INSERT INTO public.member_reports
  (id, reporter_id, reported_user_id, reason, details, status, reviewed_at, reviewed_by, review_note, target_type, target_id)
VALUES
  ('20000000-0000-0000-0000-000000000001',
   '10000000-0000-0000-0000-000000000001',
   '10000000-0000-0000-0000-000000000002',
   'harassment', 'private details that must be erased', 'reviewing', now(),
   '10000000-0000-0000-0000-000000000003', 'moderator note containing PII',
   'community_post','30000000-0000-0000-0000-000000000001'),
  -- Reviewer-only deletion preserves the report participants and content target.
  ('20000000-0000-0000-0000-000000000002',
   '10000000-0000-0000-0000-000000000002',
   '10000000-0000-0000-0000-000000000003',
   'spam', 'keep report details', 'reviewing', null,
   '10000000-0000-0000-0000-000000000001', 'reviewer private note',
   'event','30000000-0000-0000-0000-000000000002');

-- Private review history may remain, but free-text notes are also erased.
INSERT INTO public.member_report_reviews
  (report_id, reviewer_id, previous_status, new_status, review_note)
VALUES
  ('20000000-0000-0000-0000-000000000001',
   '10000000-0000-0000-0000-000000000003',
   'pending', 'reviewing', 'private audit note containing PII'),
  ('20000000-0000-0000-0000-000000000002',
   '10000000-0000-0000-0000-000000000001',
   'pending', 'reviewing', 'reviewer-only private audit note');

DELETE FROM auth.users
WHERE id IN (
  '10000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000004'
);

DO $assert$
DECLARE
  v_report record;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.membership_payments
    WHERE reference='retain-membership-success'
      AND user_id IS NULL AND status='successful' AND amount_kes=299 AND currency='KES'
  ) THEN
    RAISE EXCEPTION 'Successful membership payment audit row was not retained anonymously';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.profile_skin_purchases
    WHERE reference='retain-skin-success'
      AND user_id IS NULL AND status='successful' AND amount_kes=70 AND currency='KES'
  ) THEN
    RAISE EXCEPTION 'Successful legacy skin payment audit row was not retained anonymously';
  END IF;

  -- Simulate the webhook's late-success handling for a verified payment whose owner link is null.
  UPDATE public.membership_payments
  SET status='captured_unapplied', paid_at=now()
  WHERE reference='late-membership-after-delete' AND status='pending' AND user_id IS NULL;

  UPDATE public.profile_skin_purchases
  SET status='captured_unapplied', paid_at=now()
  WHERE reference='late-skin-after-delete' AND status='pending' AND user_id IS NULL;

  IF NOT EXISTS (
    SELECT 1 FROM public.membership_payments
    WHERE reference='late-membership-after-delete'
      AND user_id IS NULL AND status='captured_unapplied' AND paid_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Late membership payment must be retained as captured_unapplied';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.profile_skin_purchases
    WHERE reference='late-skin-after-delete'
      AND user_id IS NULL AND status='captured_unapplied' AND paid_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Late legacy skin payment must be retained as captured_unapplied';
  END IF;

  SELECT * INTO v_report
  FROM public.member_reports
  WHERE id='20000000-0000-0000-0000-000000000001';

  IF NOT FOUND
     OR v_report.reporter_id IS NOT NULL
     OR v_report.reported_user_id IS NOT NULL
     OR v_report.details <> ''
     OR v_report.review_note IS NOT NULL
     OR v_report.reviewed_by IS NOT NULL
     OR v_report.target_type IS NOT NULL
     OR v_report.target_id IS NOT NULL
     OR v_report.anonymized_at IS NULL
     OR v_report.reason <> 'harassment'
     OR v_report.status <> 'reviewing'
     OR v_report.reviewed_at IS NULL THEN
    RAISE EXCEPTION 'Participant deletion did not correctly anonymize and preserve report metadata';
  END IF;

  SELECT * INTO v_report
  FROM public.member_reports
  WHERE id='20000000-0000-0000-0000-000000000002';

  IF NOT FOUND
     OR v_report.reporter_id <> '10000000-0000-0000-0000-000000000002'
     OR v_report.reported_user_id <> '10000000-0000-0000-0000-000000000003'
     OR v_report.reviewed_by IS NOT NULL
     OR v_report.review_note IS NOT NULL
     OR v_report.details <> 'keep report details'
     OR v_report.target_type <> 'event'
     OR v_report.target_id <> '30000000-0000-0000-0000-000000000002'
     OR v_report.anonymized_at IS NOT NULL THEN
    RAISE EXCEPTION 'Reviewer-only deletion should clear reviewer data but preserve report participants';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.member_report_reviews
    WHERE report_id IN (
      '20000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002'
    ) AND review_note IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Private moderator free-text notes must be erased on participant or reviewer deletion';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.member_report_reviews
    WHERE report_id='20000000-0000-0000-0000-000000000001'
      AND reviewer_id='10000000-0000-0000-0000-000000000003'
      AND previous_status='pending' AND new_status='reviewing'
      AND review_note IS NULL
  ) THEN
    RAISE EXCEPTION 'Participant deletion must preserve non-identifying private review event metadata';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.member_report_reviews
    WHERE report_id='20000000-0000-0000-0000-000000000002'
      AND reviewer_id IS NULL
      AND previous_status='pending' AND new_status='reviewing'
      AND review_note IS NULL
  ) THEN
    RAISE EXCEPTION 'Reviewer deletion must preserve the audit event while unlinking reviewer identity';
  END IF;
END
$assert$;


-- The authorized moderation queue should still show anonymized reports with a safe label.
DO $privileges$
BEGIN
  IF NOT has_function_privilege('authenticated','public.admin_list_member_reports()','EXECUTE')
     OR has_function_privilege('anon','public.admin_list_member_reports()','EXECUTE') THEN
    RAISE EXCEPTION 'Report list RPC must remain authenticated-only';
  END IF;
END
$privileges$;

SET ROLE authenticated;
DO $queue$
DECLARE
  v_report record;
BEGIN
  SELECT * INTO v_report
  FROM public.admin_list_member_reports()
  WHERE report_id='20000000-0000-0000-0000-000000000001';

  IF NOT FOUND
     OR v_report.reported_user_id IS NOT NULL
     OR v_report.reported_username <> 'Deleted member'
     OR v_report.reported_display_name <> 'Deleted member'
     OR v_report.reporter_username <> 'Deleted member'
     OR v_report.reporter_display_name <> 'Deleted member' THEN
    RAISE EXCEPTION 'Moderation queue must label anonymized report participants as Deleted member';
  END IF;
END
$queue$;
RESET ROLE;

SELECT 'account deletion retention assertions passed' AS result;
