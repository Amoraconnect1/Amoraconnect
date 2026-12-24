\set ON_ERROR_STOP on
-- Run after admin dashboard core and staff-management drafts in disposable DB.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
SELECT public.admin_set_amora_staff('00000000-0000-0000-0000-000000000002','analyst');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $staff$
BEGIN
 IF NOT public.is_amora_staff('analytics') THEN RAISE EXCEPTION 'Analyst should have analytics permission'; END IF;
 IF public.is_amora_staff('reports') THEN RAISE EXCEPTION 'Analyst must not have moderation permission'; END IF;
 BEGIN
  PERFORM public.admin_list_member_reports();
  RAISE EXCEPTION 'Analyst must not list moderation reports';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  PERFORM public.admin_list_amora_staff();
  RAISE EXCEPTION 'Staff must not manage staff accounts';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  PERFORM public.admin_set_amora_staff('00000000-0000-0000-0000-000000000003','moderator');
  RAISE EXCEPTION 'Staff must not grant staff roles';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$staff$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $owner$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.admin_list_amora_staff() WHERE user_id='00000000-0000-0000-0000-000000000002' AND staff_role='analyst') THEN
  RAISE EXCEPTION 'Owner should see granted staff role';
 END IF;
 PERFORM public.admin_set_amora_staff('00000000-0000-0000-0000-000000000002','moderator');
END
$owner$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;


SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $moderator_scope$
BEGIN
 IF NOT public.is_amora_staff('reports') THEN RAISE EXCEPTION 'Moderator role must grant report review'; END IF;
 IF public.is_amora_staff('analytics') THEN RAISE EXCEPTION 'Moderator role must not receive analytics'; END IF;
 IF public.is_amora_staff('support') THEN RAISE EXCEPTION 'Moderator role must not receive support inbox access'; END IF;
END
$moderator_scope$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- A moderator must be able to use the real report queue/review RPCs, not only
-- pass the helper permission check.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
INSERT INTO public.member_reports(reporter_id,reported_user_id,reason,details)
VALUES (auth.uid(),'00000000-0000-0000-0000-000000000003','spam','moderator staff queue fixture');
DO $moderator_rpcs$
DECLARE v_report_id uuid;
BEGIN
 SELECT report_id INTO v_report_id
 FROM public.admin_list_member_reports()
 WHERE details='moderator staff queue fixture';
 IF v_report_id IS NULL THEN
  RAISE EXCEPTION 'Moderator staff role must list pending reports';
 END IF;
 PERFORM public.admin_review_member_report(v_report_id,'resolved','moderator review test');
 IF EXISTS (SELECT 1 FROM public.admin_list_member_reports() WHERE report_id=v_report_id) THEN
  RAISE EXCEPTION 'Moderator-reviewed report must leave the pending queue';
 END IF;
END
$moderator_rpcs$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Private review audit remains inaccessible to staff but is verified by the
-- fixture owner after the moderator RPC call completes.
DO $moderator_audit$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.member_report_reviews
  WHERE reviewer_id='00000000-0000-0000-0000-000000000002'
    AND review_note='moderator review test'
 ) THEN
  RAISE EXCEPTION 'Moderator review must write private audit record';
 END IF;
END
$moderator_audit$;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $grant_support$
BEGIN
 PERFORM public.admin_set_amora_staff('00000000-0000-0000-0000-000000000002','support');
END
$grant_support$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $support_scope$
BEGIN
 IF NOT public.is_amora_staff('support') THEN RAISE EXCEPTION 'Support staff role must grant support permission'; END IF;
 IF NOT public.is_amora_staff_scope('support') THEN RAISE EXCEPTION 'Support role must access support inbox scope'; END IF;
 IF public.is_amora_staff_scope('moderation') THEN RAISE EXCEPTION 'Support role must not receive moderation scope'; END IF;
END
$support_scope$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $revoke$
BEGIN
 PERFORM public.admin_revoke_amora_staff('00000000-0000-0000-0000-000000000002');
 IF EXISTS(SELECT 1 FROM public.admin_list_amora_staff() WHERE user_id='00000000-0000-0000-0000-000000000002') THEN
  RAISE EXCEPTION 'Revoked staff must leave staff list';
 END IF;
END
$revoke$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $audit$
BEGIN
 IF (SELECT count(*) FROM public.amora_admin_staff_audit WHERE target_user_id='00000000-0000-0000-0000-000000000002')<>4 THEN
  RAISE EXCEPTION 'Grant, role change and revoke must be audited';
 END IF;
END
$audit$;

DO $acl$
BEGIN
 IF has_table_privilege('authenticated','public.amora_admin_staff','SELECT')
 OR has_table_privilege('authenticated','public.amora_admin_staff_audit','SELECT')
 OR has_function_privilege('anon','public.admin_set_amora_staff(uuid,text)','EXECUTE')
 OR has_function_privilege('anon','public.admin_revoke_amora_staff(uuid)','EXECUTE') THEN
  RAISE EXCEPTION 'Staff registry, audit or management RPC grants are too broad';
 END IF;
END
$acl$;

-- A deleted staff member must no longer appear in the live registry, while the
-- audit event remains with its target identity unlinked.
INSERT INTO auth.users (id)
VALUES ('00000000-0000-0000-0000-000000000007')
ON CONFLICT (id) DO NOTHING;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
SELECT public.admin_set_amora_staff('00000000-0000-0000-0000-000000000007','analyst');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DELETE FROM auth.users WHERE id='00000000-0000-0000-0000-000000000007';

DO $deleted_staff_audit$
BEGIN
 IF EXISTS (SELECT 1 FROM public.amora_admin_staff WHERE user_id='00000000-0000-0000-0000-000000000007') THEN
  RAISE EXCEPTION 'Deleted staff member must be removed from the active staff registry';
 END IF;
 IF NOT EXISTS (
  SELECT 1 FROM public.amora_admin_staff_audit
  WHERE actor_id='00000000-0000-0000-0000-000000000005'
    AND target_user_id IS NULL
    AND action='granted'
    AND new_role='analyst'
 ) THEN
  RAISE EXCEPTION 'Staff audit event must survive account deletion without retaining the target identity';
 END IF;
END
$deleted_staff_audit$;

