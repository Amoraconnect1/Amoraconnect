-- DRAFT ONLY — do not apply to production until isolated production-shaped tests pass.
-- Group 5: early renewal, timestamp-based expiry, and complete skin entitlement enforcement.
-- Preserves the existing payment RPC signature and its SECURITY DEFINER boundary.

begin;

-- Enforce one active subscription per member at the database level. Normalize
-- any historical duplicate active rows before creating the partial unique index.
with ranked_active as (
  select s.id,
         row_number() over (
           partition by s.user_id
           order by s.current_period_end desc nulls first, s.created_at desc, s.id desc
         ) as position
  from public.membership_subscriptions s
  where s.status = 'active'
)
update public.membership_subscriptions s
set status = 'expired',
    updated_at = now()
from ranked_active r
where r.id = s.id
  and r.position > 1;

create unique index if not exists membership_subscriptions_one_active_per_user_idx
  on public.membership_subscriptions (user_id)
  where status = 'active';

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
  if v_payment.user_id is null then
    raise exception 'Deleted-account payments cannot create membership entitlements';
  end if;

  v_expected_amount := case v_payment.plan
    when 'plus' then 299
    when 'vip' then 499
    when 'premium' then 799
    else -1
  end;
  if v_payment.currency <> 'KES' or v_payment.amount_kes <> v_expected_amount then
    raise exception 'Payment amount or currency does not match the membership plan';
  end if;

  -- Serialize separate payment references for the same member to avoid duplicate active subscriptions.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_payment.user_id::text, 0)
  );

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
    -- Normalize historical duplicate active rows: keep the selected canonical
    -- subscription and expire every other active row for this member.
    update public.membership_subscriptions s
    set status = 'expired',
        updated_at = now()
    where s.user_id = v_payment.user_id
      and s.status = 'active'
      and s.id <> v_subscription_id;

    -- Early renewal adds 30 days after the later of the existing end or payment time.
    v_period_anchor := greatest(coalesce(v_existing_period_end, v_paid_at), v_paid_at);
    update public.membership_subscriptions
    set plan = v_payment.plan,
        status = 'active',
        current_period_start = coalesce(v_existing_period_start, v_paid_at),
        current_period_end = v_period_anchor + interval '30 days',
        updated_at = now()
    where id = v_subscription_id;
  else
    -- ON CONFLICT is essential here: under READ COMMITTED, a function call
    -- waiting on an advisory lock can retain its statement snapshot. The unique
    -- index plus this upsert sees and reuses a concurrently-created active row.
    insert into public.membership_subscriptions (
      user_id, plan, status, current_period_start, current_period_end
    ) values (
      v_payment.user_id, v_payment.plan, 'active', v_paid_at, v_paid_at + interval '30 days'
    )
    on conflict (user_id) where status = 'active'
    do update set
      plan = excluded.plan,
      current_period_start = coalesce(
        public.membership_subscriptions.current_period_start,
        excluded.current_period_start
      ),
      current_period_end = greatest(
        coalesce(public.membership_subscriptions.current_period_end, excluded.current_period_start),
        excluded.current_period_start
      ) + interval '30 days',
      updated_at = now()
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

-- Trigger-side entitlement enforcement includes Obsidian Diamond with Premium;
-- retain successful legacy purchases as grandfathered ownership.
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
  owns_obsidian boolean := false;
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

  if new.skin_id = 'obsidian-diamond' then
    select exists (
      select 1
      from public.profile_skin_purchases p
      where p.user_id = new.user_id
        and p.skin_id = 'obsidian-diamond'
        and p.status = 'successful'
    ) into owns_obsidian;

    if active_plan <> 'premium' and not owns_obsidian then
      raise exception 'Obsidian Diamond requires Premium membership or a grandfathered completed purchase.';
    end if;
  else

    required_plan := case
      when new.skin_id in (
        'classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal'
      ) then 'free'
      when new.skin_id in (
        'pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom',
        'liquid-chrome','aurora-glass'
      ) then 'plus'
      when new.skin_id in (
        'royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury',
        'rose-gold','neon-pulse'
      ) then 'vip'
      when new.skin_id in (
        'crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora',
        'celestial'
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
  end if;

  new.updated_at := now();
  return new;
end;
$function$;

-- This RPC is called by app.js but was absent from the production function inventory.
-- It independently authenticates and checks the current period before writing a selection.
create or replace function public.select_amora_profile_skin(p_skin_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
  v_plan text;
  v_allowed boolean := false;
begin
  if v_user_id is null then
    raise exception 'Please log in first.' using errcode = '42501';
  end if;

  select ms.plan
    into v_plan
  from public.membership_subscriptions ms
  where ms.user_id = v_user_id
    and ms.status = 'active'
    and (ms.current_period_start is null or ms.current_period_start <= now())
    and (ms.current_period_end is null or ms.current_period_end > now())
  order by ms.current_period_end desc nulls first, ms.created_at desc
  limit 1;

  v_plan := coalesce(v_plan, 'free');

  if p_skin_id = 'obsidian-diamond' then
    select v_plan = 'premium' or exists (
      select 1
      from public.profile_skin_purchases p
      where p.user_id = v_user_id
        and p.skin_id = 'obsidian-diamond'
        and p.status = 'successful'
    ) into v_allowed;
  else
    v_allowed := case
      when p_skin_id in (
        'classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal'
      ) then true
      when p_skin_id in (
        'pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom',
        'liquid-chrome','aurora-glass'
      ) then v_plan in ('plus','vip','premium')
      when p_skin_id in (
        'royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury',
        'rose-gold','neon-pulse'
      ) then v_plan in ('vip','premium')
      when p_skin_id in (
        'crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora',
        'celestial'
      ) then v_plan = 'premium'
      else false
    end;
  end if;

  if not v_allowed then
    raise exception 'This profile skin is not included with your active membership or purchase.';
  end if;

  insert into public.profile_skin_selections(user_id, skin_id, updated_at)
  values (v_user_id, p_skin_id, now())
  on conflict (user_id) do update
    set skin_id = excluded.skin_id,
        updated_at = now();
end;
$function$;

revoke all on function public.select_amora_profile_skin(text) from public, anon;
grant execute on function public.select_amora_profile_skin(text) to authenticated;

commit;

-- Public-safe skin lookup for Discover: expose only current, entitled selections.
-- The base profile_skin_selections table remains owner-readable only.
create or replace function public.get_amora_visible_profile_skins(p_user_ids uuid[])
returns table(user_id uuid, skin_id text)
language sql
stable
security definer
set search_path = ''
as $function$
  with active_plans as (
    select distinct on (s.user_id) s.user_id, s.plan
    from public.membership_subscriptions s
    where s.status = 'active'
      and (s.current_period_start is null or s.current_period_start <= now())
      and (s.current_period_end is null or s.current_period_end > now())
    order by s.user_id, s.current_period_end desc nulls first, s.created_at desc
  )
  select sel.user_id, sel.skin_id
  from public.profile_skin_selections sel
  join public.profiles pr on pr.id = sel.user_id
  left join active_plans ap on ap.user_id = sel.user_id
  where sel.user_id = any(coalesce(p_user_ids, array[]::uuid[]))
    and pr.is_discoverable = true
    and pr.visibility = any(array['public','members']::text[])
    and (
      (sel.skin_id = 'obsidian-diamond' and (
        ap.plan = 'premium'
        or exists (
          select 1 from public.profile_skin_purchases purchase
          where purchase.user_id = sel.user_id
            and purchase.skin_id = 'obsidian-diamond'
            and purchase.status = 'successful'
        )
      ))
      or
      (sel.skin_id in (
        'classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal'
      ))
      or
      (sel.skin_id in (
        'pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom',
        'liquid-chrome','aurora-glass'
      ) and ap.plan in ('plus','vip','premium'))
      or
      (sel.skin_id in (
        'royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury',
        'rose-gold','neon-pulse'
      ) and ap.plan in ('vip','premium'))
      or
      (sel.skin_id in (
        'crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora',
        'celestial'
      ) and ap.plan = 'premium')
    );
$function$;

revoke all on function public.get_amora_visible_profile_skins(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_skins(uuid[]) to authenticated;

-- DRAFT validation checklist:
-- 1. Confirm function owner and EXECUTE ACL for process_amora_membership_payment remain postgres/service_role only.
-- 2. Confirm the existing BEFORE INSERT/UPDATE trigger remains attached to profile_skin_selections.
-- 3. Confirm select_amora_profile_skin is SECURITY DEFINER, has an empty search_path, and is executable only by authenticated.
-- 4. Test free/plus/vip/premium skin matrix, including Premium-included Obsidian and grandfathered legacy purchase, including expired/future periods and exact period-end boundary.
-- 5. Test early renewal, expiry, plan change, duplicate/replayed references, two concurrent references for one user, and rollback atomicity.
-- 6. Verify every listed skin ID against release UI assets and DB constraints before applying anywhere.
