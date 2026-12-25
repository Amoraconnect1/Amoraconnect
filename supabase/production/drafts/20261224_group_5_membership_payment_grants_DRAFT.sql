-- DRAFT ONLY — validate against production-shaped fixtures before approval.
-- Membership payment rows contain provider references and transaction details.
-- Keep all direct access server-side; the authenticated client must use safe RPCs.
-- RLS does not protect TRUNCATE, REFERENCES, or TRIGGER privileges.

do $preflight$
begin
  if to_regprocedure('public.is_amora_admin()') is null then
    raise exception 'Owner authorization helper is required for payment reconciliation';
  end if;
  -- The earlier payment-attempt safeguards migration owns this status change.
  -- Refuse to harden grants until both ledgers can retain a captured payment
  -- that cannot receive an entitlement after account deletion.
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.membership_payments'::regclass
      and conname='membership_payments_status_check'
      and contype='c'
      and position('captured_unapplied' in pg_get_constraintdef(oid))>0
  ) then
    raise exception 'Apply payment-attempt safeguards before membership payment grants';
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.profile_skin_purchases'::regclass
      and conname='profile_skin_purchases_status_check'
      and contype='c'
      and position('captured_unapplied' in pg_get_constraintdef(oid))>0
  ) then
    raise exception 'Apply payment-attempt safeguards before skin purchase grants';
  end if;
end;
$preflight$;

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

-- Owner-only reconciliation view for provider-captured payments that did not
-- grant an entitlement (for example, the member account was already deleted).
-- Never expose the account UUID or email; the provider reference is needed for
-- manual reconciliation in the Paystack dashboard.
create or replace function public.admin_list_captured_unapplied_payments()
returns table(
  payment_kind text,
  reference text,
  plan_or_skin text,
  amount_kes integer,
  currency text,
  provider text,
  paid_at timestamptz,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $admin$
begin
  if not public.is_amora_admin() then
    raise exception 'Owner administrator access required' using errcode='42501';
  end if;
  return query
  select captured.payment_kind,captured.reference,captured.plan_or_skin,
    captured.amount_kes,captured.currency,captured.provider,captured.paid_at,captured.created_at
  from (
    select 'membership'::text as payment_kind,p.reference,p.plan as plan_or_skin,
      p.amount_kes,p.currency,p.provider,p.paid_at,p.created_at
    from public.membership_payments p
    where p.status='captured_unapplied'
    union all
    select 'skin'::text as payment_kind,s.reference,s.skin_id as plan_or_skin,
      s.amount_kes,s.currency,s.provider,s.paid_at,s.created_at
    from public.profile_skin_purchases s
    where s.status='captured_unapplied'
  ) captured
  order by captured.paid_at desc nulls last,captured.created_at desc
  limit 500;
end;
$admin$;
revoke all on function public.admin_list_captured_unapplied_payments() from public, anon;
grant execute on function public.admin_list_captured_unapplied_payments() to authenticated;

commit;

-- Validation requirements:
-- anon: no table privileges.
-- authenticated: no table privileges.
-- service_role: SELECT, INSERT, UPDATE only.
-- No role receives DELETE, TRUNCATE, REFERENCES, or TRIGGER.
-- Verify existing RLS policies are unchanged and webhook/initializer use service_role.
