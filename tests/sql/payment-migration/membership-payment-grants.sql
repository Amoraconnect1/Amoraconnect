\set ON_ERROR_STOP on

-- Simulate the excessive direct grants observed in the production catalog.
GRANT ALL PRIVILEGES ON TABLE public.membership_payments TO anon, authenticated, service_role;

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
END $$;

SET ROLE service_role;
UPDATE public.membership_payments
SET status='successful', paid_at=now()
WHERE reference='fixture-membership-pending';
RESET ROLE;

SELECT 'membership payment grants hardening assertions passed' AS result;
