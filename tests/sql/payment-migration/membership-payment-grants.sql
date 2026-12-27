\set ON_ERROR_STOP on

-- Simulate the excessive direct grants observed in the production catalog.
GRANT ALL PRIVILEGES ON TABLE public.membership_payments TO PUBLIC, anon, authenticated, service_role;
GRANT SELECT (reference, amount_kes) ON TABLE public.membership_payments TO authenticated;
GRANT REFERENCES (reference, amount_kes) ON TABLE public.membership_payments TO PUBLIC, anon, authenticated, service_role;
GRANT INSERT (plan) ON TABLE public.membership_payments TO authenticated, service_role;
GRANT UPDATE (status) ON TABLE public.membership_payments TO authenticated, service_role;

-- Apply the draft under test.
\i supabase/production/drafts/20261224_group_5_membership_payment_grants_DRAFT.sql

DO $$
BEGIN
  IF has_table_privilege('anon','public.membership_payments','SELECT')
     OR has_table_privilege('anon','public.membership_payments','INSERT')
     OR has_table_privilege('anon','public.membership_payments','UPDATE')
     OR has_table_privilege('anon','public.membership_payments','DELETE')
     OR has_table_privilege('anon','public.membership_payments','TRUNCATE')
     OR has_table_privilege('anon','public.membership_payments','REFERENCES')
     OR has_table_privilege('anon','public.membership_payments','TRIGGER') THEN
    RAISE EXCEPTION 'anon must have no direct membership payment privileges';
  END IF;

  IF has_table_privilege('authenticated','public.membership_payments','SELECT')
     OR has_table_privilege('authenticated','public.membership_payments','INSERT')
     OR has_table_privilege('authenticated','public.membership_payments','UPDATE')
     OR has_table_privilege('authenticated','public.membership_payments','DELETE')
     OR has_table_privilege('authenticated','public.membership_payments','TRUNCATE')
     OR has_table_privilege('authenticated','public.membership_payments','REFERENCES')
     OR has_table_privilege('authenticated','public.membership_payments','TRIGGER') THEN
    RAISE EXCEPTION 'authenticated must have no direct membership payment privileges';
  END IF;

  IF NOT has_table_privilege('service_role','public.membership_payments','SELECT')
     OR NOT has_table_privilege('service_role','public.membership_payments','INSERT')
     OR NOT has_table_privilege('service_role','public.membership_payments','UPDATE')
     OR has_table_privilege('service_role','public.membership_payments','DELETE')
     OR has_table_privilege('service_role','public.membership_payments','TRUNCATE')
     OR has_table_privilege('service_role','public.membership_payments','REFERENCES')
     OR has_table_privilege('service_role','public.membership_payments','TRIGGER') THEN
    RAISE EXCEPTION 'service_role must retain SELECT/INSERT/UPDATE only';
  END IF;

  -- has_column_privilege() also reports inherited table-level privileges.
  -- Inspect pg_attribute.attacl instead to detect only explicit column grants.
  IF EXISTS (
    SELECT 1
    FROM pg_attribute AS a
    CROSS JOIN LATERAL aclexplode(a.attacl) AS acl
    WHERE a.attrelid = 'public.membership_payments'::regclass
      AND a.attnum > 0
      AND NOT a.attisdropped
      AND acl.grantee IN (
        0,
        'anon'::regrole::oid,
        'authenticated'::regrole::oid,
        'service_role'::regrole::oid
      )
  ) THEN
    RAISE EXCEPTION 'Explicit column-level membership payment grants must be removed';
  END IF;
END $$;

-- The verified provider outcome can be captured after account deletion. Both
-- payment ledgers must retain this audit status without implying entitlement.
INSERT INTO auth.users(id)
VALUES ('00000000-0000-0000-0000-000000000003')
ON CONFLICT(id) DO NOTHING;

SET ROLE service_role;
UPDATE public.membership_payments
SET status='captured_unapplied', paid_at=now()
WHERE reference='fixture-membership-pending';

INSERT INTO public.profile_skin_purchases
  (user_id,skin_id,amount_kes,reference,status)
VALUES
  ('00000000-0000-0000-0000-000000000003','obsidian-diamond',70,'fixture-skin-captured','pending');

UPDATE public.profile_skin_purchases
SET status='captured_unapplied',paid_at=now()
WHERE reference='fixture-skin-captured';
RESET ROLE;

DO $captured_unapplied$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.membership_payments
  WHERE reference='fixture-membership-pending' AND status='captured_unapplied'
 ) THEN RAISE EXCEPTION 'Membership payment must retain captured_unapplied status'; END IF;
 IF NOT EXISTS (
  SELECT 1 FROM public.profile_skin_purchases
  WHERE reference='fixture-skin-captured' AND status='captured_unapplied'
 ) THEN RAISE EXCEPTION 'Skin payment must retain captured_unapplied status'; END IF;
 IF position('captured_unapplied' in (
  SELECT pg_get_constraintdef(oid) FROM pg_constraint
  WHERE conrelid='public.membership_payments'::regclass AND conname='membership_payments_status_check'
 ))=0 THEN RAISE EXCEPTION 'Membership status constraint must permit captured_unapplied'; END IF;
 IF position('captured_unapplied' in (
  SELECT pg_get_constraintdef(oid) FROM pg_constraint
  WHERE conrelid='public.profile_skin_purchases'::regclass AND conname='profile_skin_purchases_status_check'
 ))=0 THEN RAISE EXCEPTION 'Skin status constraint must permit captured_unapplied'; END IF;
END
$captured_unapplied$;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $owner_reconciliation$
DECLARE v_count integer; v_amount integer; v_membership integer; v_skin integer;
BEGIN
 -- Other legitimate captured records are seeded by the preceding safeguards
 -- assertions. Validate these two exact test records without assuming the
 -- owner queue is otherwise empty.
 SELECT count(*),coalesce(sum(amount_kes),0),
   count(*) FILTER (WHERE payment_kind='membership' AND reference='fixture-membership-pending'),
   count(*) FILTER (WHERE payment_kind='skin' AND reference='fixture-skin-captured')
 INTO v_count,v_amount,v_membership,v_skin
 FROM public.admin_list_captured_unapplied_payments()
 WHERE reference IN ('fixture-membership-pending','fixture-skin-captured');
 IF v_count<>2 OR v_amount<>369 OR v_membership<>1 OR v_skin<>1 THEN
  RAISE EXCEPTION 'Owner reconciliation RPC missing expected records: count=%, amount=%, membership=%, skin=%; expected 2, 369, 1, 1', v_count, v_amount, v_membership, v_skin;
 END IF;
END
$owner_reconciliation$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Verify the owner-only RPC rejects an authenticated non-owner as well.
CREATE OR REPLACE FUNCTION public.is_amora_admin()
RETURNS boolean
LANGUAGE sql
STABLE
AS $is_admin$ SELECT false $is_admin$;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $non_owner_reconciliation$
BEGIN
  BEGIN
    PERFORM * FROM public.admin_list_captured_unapplied_payments();
    RAISE EXCEPTION 'Non-owner must not read captured payment reconciliation';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$non_owner_reconciliation$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

CREATE OR REPLACE FUNCTION public.is_amora_admin()
RETURNS boolean
LANGUAGE sql
STABLE
AS $is_admin$ SELECT true $is_admin$;

SET ROLE service_role;
UPDATE public.membership_payments
SET status='successful', paid_at=now()
WHERE reference='fixture-membership-pending';
RESET ROLE;


-- The authenticated callback can read only its own payment plan/status through
-- the narrow RPC. It cannot read the ledger table directly or another user's row.
INSERT INTO auth.users (id)
VALUES ('00000000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $own_payment$
DECLARE v_plan text; v_status text;
BEGIN
 SELECT plan,status INTO v_plan,v_status
 FROM public.get_amora_membership_payment_status('fixture-membership-pending');
 IF v_plan IS DISTINCT FROM 'plus' OR v_status IS DISTINCT FROM 'successful' THEN
  RAISE EXCEPTION 'Member payment status RPC must return only the caller payment state';
 END IF;
 IF has_table_privilege('authenticated','public.membership_payments','SELECT') THEN
  RAISE EXCEPTION 'Authenticated must not read the membership payment table directly';
 END IF;
END
$own_payment$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $other_payment$
BEGIN
 IF EXISTS(SELECT 1 FROM public.get_amora_membership_payment_status('fixture-membership-pending')) THEN
  RAISE EXCEPTION 'Member payment status RPC must not reveal another user payment';
 END IF;
END
$other_payment$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $rpc_acl$
BEGIN
 IF has_function_privilege('anon','public.get_amora_membership_payment_status(text)','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.get_amora_membership_payment_status(text)','EXECUTE') THEN
  RAISE EXCEPTION 'Payment status RPC execute grants are incorrect';
 END IF;
 IF has_function_privilege('anon','public.admin_list_captured_unapplied_payments()','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.admin_list_captured_unapplied_payments()','EXECUTE') THEN
  RAISE EXCEPTION 'Owner reconciliation RPC execute grants are incorrect';
 END IF;
END
$rpc_acl$;

SELECT 'membership payment grants hardening assertions passed' AS result;
