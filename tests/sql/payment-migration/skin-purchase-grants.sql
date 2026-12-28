\set ON_ERROR_STOP on

-- Recreate the excessive grants observed in the live production catalog.
GRANT ALL PRIVILEGES ON TABLE public.profile_skin_purchases TO anon, authenticated, service_role;
GRANT REFERENCES (reference, amount_kes) ON TABLE public.profile_skin_purchases TO anon, authenticated, service_role;
ALTER TABLE public.profile_skin_purchases ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Members can read their own skin purchases"
ON public.profile_skin_purchases
FOR SELECT TO authenticated
USING ((SELECT auth.uid()) = user_id);

-- Apply the draft under test.
\i supabase/production/drafts/20261224_group_5_skin_purchase_grants_DRAFT.sql

DO $$
BEGIN
  IF has_table_privilege('anon','public.profile_skin_purchases','SELECT')
     OR has_table_privilege('anon','public.profile_skin_purchases','INSERT')
     OR has_table_privilege('anon','public.profile_skin_purchases','UPDATE')
     OR has_table_privilege('anon','public.profile_skin_purchases','DELETE')
     OR has_table_privilege('anon','public.profile_skin_purchases','TRUNCATE')
     OR has_table_privilege('anon','public.profile_skin_purchases','REFERENCES')
     OR has_table_privilege('anon','public.profile_skin_purchases','TRIGGER') THEN
    RAISE EXCEPTION 'anon must have no direct privileges on skin purchases';
  END IF;

  IF NOT has_table_privilege('authenticated','public.profile_skin_purchases','SELECT')
     OR has_table_privilege('authenticated','public.profile_skin_purchases','INSERT')
     OR has_table_privilege('authenticated','public.profile_skin_purchases','UPDATE')
     OR has_table_privilege('authenticated','public.profile_skin_purchases','DELETE')
     OR has_table_privilege('authenticated','public.profile_skin_purchases','TRUNCATE')
     OR has_table_privilege('authenticated','public.profile_skin_purchases','REFERENCES')
     OR has_table_privilege('authenticated','public.profile_skin_purchases','TRIGGER') THEN
    RAISE EXCEPTION 'authenticated must retain SELECT only';
  END IF;

  IF NOT has_table_privilege('service_role','public.profile_skin_purchases','SELECT')
     OR NOT has_table_privilege('service_role','public.profile_skin_purchases','INSERT')
     OR NOT has_table_privilege('service_role','public.profile_skin_purchases','UPDATE')
     OR has_table_privilege('service_role','public.profile_skin_purchases','DELETE')
     OR has_table_privilege('service_role','public.profile_skin_purchases','TRUNCATE')
     OR has_table_privilege('service_role','public.profile_skin_purchases','REFERENCES')
     OR has_table_privilege('service_role','public.profile_skin_purchases','TRIGGER') THEN
    RAISE EXCEPTION 'service_role must retain SELECT/INSERT/UPDATE only';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid='public.profile_skin_purchases'::regclass
      AND polname='Members can read their own skin purchases'
      AND polcmd='r'
  ) THEN
    RAISE EXCEPTION 'Own-row SELECT policy must remain intact';
  END IF;
  IF has_column_privilege('anon','public.profile_skin_purchases','reference','REFERENCES')
     OR has_column_privilege('authenticated','public.profile_skin_purchases','reference','REFERENCES')
     OR has_column_privilege('service_role','public.profile_skin_purchases','reference','REFERENCES') THEN
    RAISE EXCEPTION 'Column-level skin purchase REFERENCES grants must also be removed';
  END IF;

END $$;

-- The earlier payment assertions already inserted this user's one allowed
-- Obsidian purchase. Use a second fixture user to test service_role writes
-- without violating the production-shaped (user_id, skin_id) unique key.
INSERT INTO auth.users (id)
VALUES ('00000000-0000-0000-0000-000000000004')
ON CONFLICT (id) DO NOTHING;

SET ROLE service_role;
INSERT INTO public.profile_skin_purchases(user_id,skin_id,amount_kes,reference,status)
VALUES ('00000000-0000-0000-0000-000000000004','obsidian-diamond',70,'fixture-grants-check','pending');
UPDATE public.profile_skin_purchases
SET status='successful', paid_at=now()
WHERE reference='fixture-grants-check';
RESET ROLE;

SELECT 'skin purchase grants hardening assertions passed' AS result;
