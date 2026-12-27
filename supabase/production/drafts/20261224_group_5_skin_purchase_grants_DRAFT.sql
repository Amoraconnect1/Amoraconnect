-- DRAFT ONLY — stage and validate before production approval.
-- Tighten direct privileges on profile_skin_purchases.
-- RLS does not protect TRUNCATE, REFERENCES, or TRIGGER privileges.
-- Preserve authenticated own-row reads and service-role payment processing.

begin;

revoke all privileges on table public.profile_skin_purchases
  from anon, authenticated, service_role;

-- Remove explicit column-level grants as well; table-level REVOKE alone
-- does not remove them.
revoke all privileges (
  id, user_id, skin_id, amount_kes, currency,
  provider, reference, status, paid_at, created_at
) on table public.profile_skin_purchases
  from anon, authenticated, service_role;

grant select on table public.profile_skin_purchases
  to authenticated;

grant select, insert, update on table public.profile_skin_purchases
  to service_role;

commit;

-- Required validation in a disposable production-shaped database:
-- 1. anon has no table privileges.
-- 2. authenticated has SELECT only (RLS still limits rows to auth.uid()).
-- 3. authenticated cannot INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, or TRIGGER.
-- 4. service_role has SELECT, INSERT, UPDATE only; no TRUNCATE/REFERENCES/TRIGGER.
-- 5. Paystack webhook can still create/update a skin purchase.
-- 6. Existing own-row SELECT policy remains intact.
