-- DRAFT ONLY — validate against production-shaped fixtures before approval.
-- Membership payment rows contain provider references and transaction details.
-- Keep all direct access server-side; the authenticated client must use safe RPCs.
-- RLS does not protect TRUNCATE, REFERENCES, or TRIGGER privileges.

begin;

revoke all privileges on table public.membership_payments
  from public, anon, authenticated, service_role;

-- Table-level REVOKE does not remove column-level grants. Production has
-- explicit per-column SELECT/REFERENCES grants, so revoke those separately.
revoke all privileges (
  id, user_id, subscription_id, plan, amount_kes, currency,
  provider, reference, status, paid_at, created_at
) on table public.membership_payments
  from public, anon, authenticated, service_role;

grant select, insert, update on table public.membership_payments
  to service_role;

commit;

-- Validation requirements:
-- anon: no table privileges.
-- authenticated: no table privileges.
-- service_role: SELECT, INSERT, UPDATE only.
-- No role receives DELETE, TRUNCATE, REFERENCES, or TRIGGER.
-- Verify existing RLS policies are unchanged and webhook/initializer use service_role.
