-- DRAFT ONLY — validate against production-shaped fixtures before approval.
-- Membership payment rows contain provider references and transaction details.
-- Keep all direct access server-side; the authenticated client must use safe RPCs.
-- RLS does not protect TRUNCATE, REFERENCES, or TRIGGER privileges.

do $preflight$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.membership_payments'::regclass
      and conname='membership_payments_status_check'
      and contype='c'
      and position('pending' in pg_get_constraintdef(oid))>0
      and position('successful' in pg_get_constraintdef(oid))>0
      and position('failed' in pg_get_constraintdef(oid))>0
      and position('refunded' in pg_get_constraintdef(oid))>0
      and position('captured_unapplied' in pg_get_constraintdef(oid))=0
  ) then
    raise exception 'Expected production membership_payments status constraint was not found';
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.profile_skin_purchases'::regclass
      and conname='profile_skin_purchases_status_check'
      and contype='c'
      and position('pending' in pg_get_constraintdef(oid))>0
      and position('successful' in pg_get_constraintdef(oid))>0
      and position('failed' in pg_get_constraintdef(oid))>0
      and position('captured_unapplied' in pg_get_constraintdef(oid))=0
  ) then
    raise exception 'Expected production profile_skin_purchases status constraint was not found';
  end if;
end;
$preflight$;

-- DRAFT ONLY — validate against production-shaped fixtures before approval.
-- Membership payment rows contain provider references and transaction details.
-- Keep all direct access server-side; the authenticated client must use safe RPCs.
-- RLS does not protect TRUNCATE, REFERENCES, or TRIGGER privileges.

begin;

-- A provider-confirmed payment can outlive its member account. Preserve the
-- captured audit row without granting a subscription or skin entitlement.
alter table public.membership_payments
  drop constraint membership_payments_status_check,
  add constraint membership_payments_status_check
  check (status in ('pending','successful','failed','refunded','captured_unapplied'));

alter table public.profile_skin_purchases
  drop constraint profile_skin_purchases_status_check,
  add constraint profile_skin_purchases_status_check
  check (status in ('pending','successful','failed','captured_unapplied'));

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

-- Narrow member-facing confirmation: expose only the caller's own plan/status
-- for an exact reference, never the payment ledger or provider details.
create or replace function public.get_amora_membership_payment_status(p_reference text)
returns table(plan text, status text)
language plpgsql
stable
security definer
set search_path = ''
as $fn$
begin
  if (select auth.uid()) is null or p_reference is null or length(p_reference) > 128 then
    return;
  end if;
  return query
    select p.plan, p.status
    from public.membership_payments p
    where p.user_id = (select auth.uid())
      and p.reference = p_reference
    limit 1;
end;
$fn$;
revoke all on function public.get_amora_membership_payment_status(text) from public, anon;
grant execute on function public.get_amora_membership_payment_status(text) to authenticated;

commit;

-- Validation requirements:
-- anon: no table privileges.
-- authenticated: no table privileges.
-- service_role: SELECT, INSERT, UPDATE only.
-- No role receives DELETE, TRUNCATE, REFERENCES, or TRIGGER.
-- Verify existing RLS policies are unchanged and webhook/initializer use service_role.
