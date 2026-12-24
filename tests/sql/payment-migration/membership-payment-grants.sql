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

SET ROLE service_role;
UPDATE public.membership_payments
SET status='successful', paid_at=now()
WHERE reference='fixture-membership-pending';
RESET ROLE;

SELECT 'membership payment grants hardening assertions passed' AS result;
