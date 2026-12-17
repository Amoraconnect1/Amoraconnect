\set ON_ERROR_STOP on

-- Owner/admin and support-staff identities are disposable fixture users only.
INSERT INTO public.amora_admins(user_id)
VALUES ('00000000-0000-0000-0000-000000000005')
ON CONFLICT (user_id) DO NOTHING;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
INSERT INTO public.amora_support_tickets(user_id,category,subject,message)
VALUES ('00000000-0000-0000-0000-000000000001','technical','Cannot load profile','My profile page does not load on my phone.');
RESET ROLE;
RESET request.jwt.claim.sub;

-- Only the owner can grant support access. The grant must not add staff to the owner registry.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
SELECT public.admin_set_staff_permissions(
  '00000000-0000-0000-0000-000000000006',
  'support',
  ARRAY['support']
);
RESET ROLE;
RESET request.jwt.claim.sub;

DO $grant_audit$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.amora_admin_staff_permission_audit
    WHERE target_user_id='00000000-0000-0000-0000-000000000006'
      AND actor_id='00000000-0000-0000-0000-000000000005'
      AND action='granted'
      AND role='support'
      AND permissions=ARRAY['support']::text[]
  ) THEN
    RAISE EXCEPTION 'Owner staff grant must be recorded in immutable permission audit';
  END IF;
END
$grant_audit$;

-- Support staff can use support tools but do not become administrators or inherit other scopes.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
DO $staff_support$
DECLARE
  v_ticket uuid;
  v_count integer;
  v_denied boolean := false;
BEGIN
  IF public.is_amora_admin() THEN
    RAISE EXCEPTION 'Staff grants must never elevate a member into the owner admin registry';
  END IF;
  IF public.get_amora_staff_access() IS DISTINCT FROM ARRAY['support']::text[] THEN
    RAISE EXCEPTION 'Staff access RPC must return only explicitly granted scopes';
  END IF;
  IF NOT public.is_amora_staff_scope('support')
     OR public.is_amora_staff_scope('moderation')
     OR public.is_amora_staff_scope('verification')
     OR public.is_amora_staff_scope('payments_view')
     OR public.is_amora_staff_scope('health_view') THEN
    RAISE EXCEPTION 'Support-only staff grant must not unlock other scopes';
  END IF;
  SELECT ticket_id INTO v_ticket
  FROM public.admin_list_support_tickets('all')
  WHERE member_id='00000000-0000-0000-0000-000000000001';
  IF v_ticket IS NULL THEN
    RAISE EXCEPTION 'Support staff should list support tickets through the scoped RPC';
  END IF;
  PERFORM public.admin_reply_support_ticket(v_ticket,'We can help. Please try again now.','resolved');

  BEGIN
    PERFORM public.admin_list_staff_permission_audit(50);
    RAISE EXCEPTION 'Support staff must not read the owner-only staff permission audit';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  BEGIN
    PERFORM public.admin_set_staff_permissions(
      '00000000-0000-0000-0000-000000000001','support',ARRAY['support']
    );
    RAISE EXCEPTION 'Support staff must not grant staff permissions';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  BEGIN
    PERFORM public.admin_list_staff_permissions();
    RAISE EXCEPTION 'Support staff must not inspect the owner staff registry';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$staff_support$;
RESET ROLE;
RESET request.jwt.claim.sub;

DO $support_audit$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.amora_support_tickets
    WHERE user_id='00000000-0000-0000-0000-000000000001'
      AND status='resolved'
      AND staff_reply='We can help. Please try again now.'
  ) THEN
    RAISE EXCEPTION 'Support staff reply must update the member ticket';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.amora_support_ticket_audit
    WHERE actor_id='00000000-0000-0000-0000-000000000006'
      AND action='reply' AND previous_status='open' AND new_status='resolved'
  ) THEN
    RAISE EXCEPTION 'Support staff reply must be attributed in the support audit trail';
  END IF;
END
$support_audit$;

-- A normal member cannot invoke the staff inbox or reply RPC.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $member_denial$
BEGIN
  BEGIN
    PERFORM public.admin_list_support_tickets('all');
    RAISE EXCEPTION 'Ordinary members must not list support tickets';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.admin_reply_support_ticket(
      '00000000-0000-0000-0000-000000000001','Unauthorized reply','closed'
    );
    RAISE EXCEPTION 'Ordinary members must not reply to support tickets';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$member_denial$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- Owner can review staff grants and revoke them; the audit retains both events.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $owner_staff$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.admin_list_staff_permissions()
  WHERE user_id='00000000-0000-0000-0000-000000000006';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Owner should list the staff grant'; END IF;
  SELECT count(*) INTO v_count FROM public.admin_list_staff_permission_audit(50)
  WHERE target_user_id='00000000-0000-0000-0000-000000000006' AND action='granted';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Owner should read staff permission audit'; END IF;
  PERFORM public.admin_revoke_staff_permissions('00000000-0000-0000-0000-000000000006');
END
$owner_staff$;
RESET ROLE;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
DO $revoked_staff$
BEGIN
  IF cardinality(public.get_amora_staff_access()) <> 0
     OR public.is_amora_staff_scope('support') THEN
    RAISE EXCEPTION 'Revoked staff member must immediately lose support access';
  END IF;
  BEGIN
    PERFORM public.admin_list_support_tickets('all');
    RAISE EXCEPTION 'Revoked staff member must not list support tickets';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$revoked_staff$;
RESET ROLE;
RESET request.jwt.claim.sub;

DO $revoke_audit$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.amora_admin_staff_permission_audit
    WHERE target_user_id='00000000-0000-0000-0000-000000000006'
      AND actor_id='00000000-0000-0000-0000-000000000005'
      AND action='revoked'
  ) THEN
    RAISE EXCEPTION 'Staff revocation must remain in the permission audit';
  END IF;
  IF has_table_privilege('authenticated','public.amora_admin_staff_permissions','SELECT')
     OR has_table_privilege('authenticated','public.amora_admin_staff_permissions','INSERT')
     OR has_table_privilege('authenticated','public.amora_admin_staff_permission_audit','SELECT') THEN
    RAISE EXCEPTION 'Staff permission and audit tables must remain inaccessible to API roles';
  END IF;
END
$revoke_audit$;

SELECT 'staff permission separation and audit assertions passed' AS result;
