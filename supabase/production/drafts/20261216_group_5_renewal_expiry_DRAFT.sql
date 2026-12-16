-- DRAFT ONLY — do not apply to production until isolated production-shaped tests pass.
-- Group 5: renewal extension and period-based skin entitlement enforcement.
-- This migration intentionally preserves the existing RPC signature and SECURITY DEFINER boundary.

begin;

create or replace function public.process_amora_membership_payment(
  p_reference text,
  p_paid_at timestamptz
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_payment record;
  v_subscription_id uuid;
  v_existing_period_start timestamptz;
  v_existing_period_end timestamptz;
  v_period_anchor timestamptz;
  v_expected_amount integer;
  v_paid_at timestamptz := coalesce(p_paid_at, now());
begin
  select p.id, p.user_id, p.plan, p.amount_kes, p.currency, p.status
    into v_payment
  from public.membership_payments p
  where p.reference = p_reference
  for update;

  if not found then raise exception 'Payment reference not found'; end if;
  if v_payment.status = 'successful' then return false; end if;
  if v_payment.status <> 'pending' then raise exception 'Payment is not pending'; end if;

  v_expected_amount := case v_payment.plan
    when 'plus' then 299
    when 'vip' then 499
    when 'premium' then 799
    else -1
  end;
  if v_payment.currency <> 'KES' or v_payment.amount_kes <> v_expected_amount then
    raise exception 'Payment amount or currency does not match the membership plan';
  end if;

  -- Close stale active rows first; entitlement checks also enforce the period timestamps.
  update public.membership_subscriptions s
  set status = 'expired',
      updated_at = now()
  where s.user_id = v_payment.user_id
    and s.status = 'active'
    and s.current_period_end is not null
    and s.current_period_end <= v_paid_at;

  select s.id, s.current_period_start, s.current_period_end
    into v_subscription_id, v_existing_period_start, v_existing_period_end
  from public.membership_subscriptions s
  where s.user_id = v_payment.user_id
    and s.status = 'active'
    and (s.current_period_start is null or s.current_period_start <= v_paid_at)
    and (s.current_period_end is null or s.current_period_end > v_paid_at)
  order by s.current_period_end desc nulls first, s.created_at desc
  limit 1
  for update;

  if v_subscription_id is not null then
    -- Early renewal: add 30 days after the later of the existing end or payment time.
    v_period_anchor := greatest(coalesce(v_existing_period_end, v_paid_at), v_paid_at);
    update public.membership_subscriptions
    set plan = v_payment.plan,
        status = 'active',
        current_period_start = coalesce(v_existing_period_start, v_paid_at),
        current_period_end = v_period_anchor + interval '30 days',
        updated_at = now()
    where id = v_subscription_id;
  else
    insert into public.membership_subscriptions (
      user_id, plan, status, current_period_start, current_period_end
    ) values (
      v_payment.user_id, v_payment.plan, 'active', v_paid_at, v_paid_at + interval '30 days'
    )
    returning id into v_subscription_id;
  end if;

  update public.membership_payments
  set status = 'successful',
      paid_at = v_paid_at,
      subscription_id = v_subscription_id
  where id = v_payment.id and status = 'pending';

  if not found then raise exception 'Payment was already processed'; end if;
  return true;
end;
$function$;

create or replace function public.enforce_profile_skin_membership()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
  active_plan text;
  required_plan text;
  active_rank integer;
  required_rank integer;
begin
  select ms.plan
    into active_plan
  from public.membership_subscriptions as ms
  where ms.user_id = new.user_id
    and ms.status = 'active'
    and (ms.current_period_start is null or ms.current_period_start <= now())
    and (ms.current_period_end is null or ms.current_period_end > now())
  order by ms.current_period_end desc nulls first, ms.created_at desc
  limit 1;

  active_plan := coalesce(active_plan, 'free');

  required_plan := case
    when new.skin_id in (
      'classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal'
    ) then 'free'
    when new.skin_id in (
      'pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom'
    ) then 'plus'
    when new.skin_id in (
      'royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury'
    ) then 'vip'
    when new.skin_id in (
      'crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora'
    ) then 'premium'
    else null
  end;

  if required_plan is null then
    raise exception 'This profile skin is not available.';
  end if;

  active_rank := case active_plan
    when 'plus' then 2
    when 'vip' then 3
    when 'premium' then 4
    else 1
  end;
  required_rank := case required_plan
    when 'plus' then 2
    when 'vip' then 3
    when 'premium' then 4
    else 1
  end;

  if active_rank < required_rank then
    raise exception 'Your current membership does not include this skin.';
  end if;

  new.updated_at := now();
  return new;
end;
$function$;

commit;

-- Existing function EXECUTE ACL is preserved by CREATE OR REPLACE; verify it remains
-- restricted to postgres/service_role after applying in the isolated test database.
