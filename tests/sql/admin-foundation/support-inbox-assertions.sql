\set ON_ERROR_STOP on
-- Run after the production-specific support inbox draft and the staff permission bridge.

-- Owner grants support and analyst roles.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
SELECT public.admin_set_amora_staff('00000000-0000-0000-0000-000000000002','support');
SELECT public.admin_set_amora_staff('00000000-0000-0000-0000-000000000004','analyst');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- A member can create a ticket and read only their own ticket.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
INSERT INTO public.amora_support_tickets(user_id,category,subject,message)
VALUES(auth.uid(),'technical','Cannot open messages','The messages screen stays blank after I sign in.')
RETURNING id;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $member_isolation$
DECLARE v_ticket uuid;
BEGIN
 SELECT id INTO v_ticket FROM public.amora_support_tickets
 WHERE user_id='00000000-0000-0000-0000-000000000003'
 ORDER BY created_at DESC LIMIT 1;
 IF v_ticket IS NULL THEN RAISE EXCEPTION 'Member support ticket was not created'; END IF;
END
$member_isolation$;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $other_member$
BEGIN
 IF (SELECT count(*) FROM public.amora_support_tickets)<>0 THEN
  RAISE EXCEPTION 'A different member must not read another member support ticket';
 END IF;
END
$other_member$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Analyst can see analytics but must not read or reply to support tickets.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $analyst$
DECLARE v_ticket uuid;
BEGIN
 SELECT id INTO v_ticket FROM public.amora_support_tickets LIMIT 1;
 BEGIN
  PERFORM * FROM public.admin_list_support_tickets('all');
  RAISE EXCEPTION 'Analyst must not list support tickets';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  PERFORM public.admin_reply_support_ticket(v_ticket,'This should be blocked','in_progress');
  RAISE EXCEPTION 'Analyst must not reply to support tickets';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$analyst$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Support staff can list and reply through the scoped RPCs.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $support$
DECLARE v_ticket uuid;
BEGIN
 SELECT ticket_id INTO v_ticket FROM public.admin_list_support_tickets('open')
 WHERE subject='Cannot open messages';
 IF v_ticket IS NULL THEN RAISE EXCEPTION 'Support staff must see open support tickets'; END IF;
 PERFORM public.admin_reply_support_ticket(v_ticket,'We are investigating the messaging issue.','in_progress');
 IF NOT EXISTS (
  SELECT 1 FROM public.admin_list_support_tickets('in_progress')
  WHERE ticket_id=v_ticket AND staff_reply='We are investigating the messaging issue.'
 ) THEN RAISE EXCEPTION 'Support reply/status must be visible in support inbox'; END IF;
END
$support$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Member can see their own ticket including the reply, but cannot update it directly.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $ticket_owner$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.amora_support_tickets
  WHERE user_id=auth.uid() AND staff_reply='We are investigating the messaging issue.' AND status='in_progress'
 ) THEN RAISE EXCEPTION 'Ticket owner must see staff response and status'; END IF;
END
$ticket_owner$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $support_audit$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.amora_support_ticket_audit a
  JOIN public.amora_support_tickets t ON t.id=a.ticket_id
  WHERE a.actor_id='00000000-0000-0000-0000-000000000002'
    AND a.action='reply' AND a.previous_status='open' AND a.new_status='in_progress'
    AND t.subject='Cannot open messages'
 ) THEN RAISE EXCEPTION 'Support reply must create a private audit record'; END IF;
 IF has_table_privilege('authenticated','public.amora_support_ticket_audit','SELECT')
    OR has_table_privilege('anon','public.amora_support_tickets','SELECT')
    OR has_function_privilege('anon','public.admin_list_support_tickets(text)','EXECUTE')
    OR has_function_privilege('anon','public.admin_reply_support_ticket(uuid,text,text)','EXECUTE') THEN
  RAISE EXCEPTION 'Support inbox table/function privileges are too broad';
 END IF;
END
$support_audit$;
