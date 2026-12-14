-- Secure Amora membership entitlements and Discover actions.
-- This migration is staged on the prelaunch branch only. Apply to a separate
-- development Supabase project after review; do not apply to production yet.
begin;

-- This table is required by the Super Like entitlement RPCs below. It was
-- missing from the original base schema, so create it before referencing it.
create table if not exists public.profile_super_likes (
  id uuid primary key default gen_random_uuid(),
  from_user_id uuid not null references auth.users(id) on delete cascade,
  to_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint profile_super_likes_unique_pair unique (from_user_id, to_user_id),
  constraint profile_super_likes_not_self check (from_user_id <> to_user_id)
);
create index if not exists profile_super_likes_from_created_idx
  on public.profile_super_likes (from_user_id, created_at desc);
alter table public.profile_super_likes enable row level security;
revoke all on public.profile_super_likes from anon, authenticated;

create table if not exists public.member_entitlement_usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  action text not null check (action in ('undo_pass')),
  period_start date not null,
  used_count integer not null default 0 check (used_count >= 0),
  updated_at timestamptz not null default now(),
  primary key (user_id, action, period_start)
);
alter table public.member_entitlement_usage enable row level security;
revoke all on public.member_entitlement_usage from anon, authenticated;

create table if not exists public.amora_profile_boosts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  created_at timestamptz not null default now(),
  constraint amora_profile_boosts_duration check (ends_at > starts_at and ends_at <= starts_at + interval '31 minutes')
);
create index if not exists amora_profile_boosts_active_idx
  on public.amora_profile_boosts (ends_at desc, user_id);
alter table public.amora_profile_boosts enable row level security;
revoke all on public.amora_profile_boosts from anon, authenticated;

create or replace function public.amora_current_membership_plan()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select s.plan
    from public.membership_subscriptions s
    where s.user_id = (select auth.uid())
      and s.status = 'active'
      and (s.current_period_start is null or s.current_period_start <= now())
      and (s.current_period_end is null or s.current_period_end > now())
    order by s.current_period_end desc nulls first, s.created_at desc
    limit 1
  ), 'free');
$$;
revoke all on function public.amora_current_membership_plan() from public, anon;
grant execute on function public.amora_current_membership_plan() to authenticated;

-- Keep the table trigger aligned with the RPC entitlement rules. Without this,
-- the legacy trigger rejects the newer luxury skin IDs even after the RPC allows them.
create or replace function public.enforce_profile_skin_membership()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_plan text := 'free';
  v_allowed boolean := false;
begin
  if new.skin_id = 'obsidian-diamond' then
    select exists (
      select 1 from public.profile_skin_purchases p
      where p.user_id = new.user_id
        and p.skin_id = 'obsidian-diamond'
        and p.status = 'successful'
    ) into v_allowed;
  else
    select s.plan into v_plan
    from public.membership_subscriptions s
    where s.user_id = new.user_id
      and s.status = 'active'
      and (s.current_period_start is null or s.current_period_start <= now())
      and (s.current_period_end is null or s.current_period_end > now())
    order by s.current_period_end desc nulls first, s.created_at desc
    limit 1;
    v_plan := coalesce(v_plan, 'free');
    v_allowed := case
      when new.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal') then true
      when new.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') then v_plan in ('plus','vip','premium')
      when new.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') then v_plan in ('vip','premium')
      when new.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') then v_plan = 'premium'
      else false
    end;
  end if;

  if not v_allowed then
    raise exception 'This profile skin is not included with your active membership or purchase.';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

create or replace function public.get_amora_entitlement_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_likes_limit integer;
  v_super_limit integer;
  v_undo_limit integer;
  v_boost_limit integer;
  v_likes_used integer;
  v_super_used integer;
  v_undo_used integer;
  v_boost_used integer;
  v_boost_until timestamptz;
  v_today date := (now() at time zone 'utc')::date;
  v_month date := date_trunc('month', now() at time zone 'utc')::date;
begin
  if v_user is null then raise exception 'Please log in to view membership benefits.'; end if;
  v_plan := public.amora_current_membership_plan();
  v_likes_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  v_super_limit := case v_plan when 'plus' then 3 when 'vip' then 5 when 'premium' then 10 else 1 end;
  v_undo_limit := case v_plan when 'plus' then 5 when 'vip' then 10 when 'premium' then null else 1 end;
  v_boost_limit := case v_plan when 'vip' then 1 when 'premium' then 4 else 0 end;

  select count(*)::integer into v_likes_used
  from public.profile_likes l
  where l.from_user_id = v_user and l.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select count(*)::integer into v_super_used
  from public.profile_super_likes s
  where s.from_user_id = v_user and s.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select coalesce(u.used_count,0) into v_undo_used
  from public.member_entitlement_usage u
  where u.user_id = v_user and u.action = 'undo_pass' and u.period_start = v_today;
  v_undo_used := coalesce(v_undo_used,0);

  select count(*)::integer into v_boost_used
  from public.amora_profile_boosts b
  where b.user_id = v_user and b.created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc';

  select max(b.ends_at) into v_boost_until
  from public.amora_profile_boosts b
  where b.user_id = v_user and b.ends_at > now();

  return jsonb_build_object(
    'plan', v_plan,
    'daily_likes_limit', v_likes_limit,
    'daily_likes_used', coalesce(v_likes_used,0),
    'daily_super_likes_limit', v_super_limit,
    'daily_super_likes_used', coalesce(v_super_used,0),
    'daily_undo_limit', v_undo_limit,
    'daily_undo_used', v_undo_used,
    'monthly_boost_limit', v_boost_limit,
    'monthly_boost_used', coalesce(v_boost_used,0),
    'boost_active_until', v_boost_until,
    'resets_at_utc', (date_trunc('day', now() at time zone 'utc') + interval '1 day') at time zone 'utc'
  );
end;
$$;
revoke all on function public.get_amora_entitlement_status() from public, anon;
grant execute on function public.get_amora_entitlement_status() to authenticated;

create or replace function public.send_amora_like(p_to_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_limit integer;
  v_used integer;
begin
  if v_user is null then raise exception 'Please log in first.'; end if;
  if p_to_user_id is null or p_to_user_id = v_user then raise exception 'You cannot like this profile.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  if exists (select 1 from public.profile_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    return false;
  end if;
  if not exists (select 1 from public.profiles p where p.id = p_to_user_id and p.is_discoverable = true and p.visibility in ('public','members')) then
    raise exception 'This profile is not available.';
  end if;
  if exists (select 1 from public.user_blocks b where (b.blocker_id = v_user and b.blocked_user_id = p_to_user_id) or (b.blocker_id = p_to_user_id and b.blocked_user_id = v_user)) then
    raise exception 'This profile is not available.';
  end if;
  v_plan := public.amora_current_membership_plan();
  v_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  select count(*)::integer into v_used from public.profile_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_limit is not null and v_used >= v_limit then
    raise exception 'You have reached daily like limit for your plan. Upgrade for more daily likes.';
  end if;
  insert into public.profile_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  return true;
end;
$$;
revoke all on function public.send_amora_like(uuid) from public, anon;
grant execute on function public.send_amora_like(uuid) to authenticated;

create or replace function public.send_amora_super_like(p_to_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_super_limit integer;
  v_like_limit integer;
  v_super_used integer;
  v_like_used integer;
begin
  if v_user is null then raise exception 'Please log in first.'; end if;
  if p_to_user_id is null or p_to_user_id = v_user then raise exception 'You cannot Super Like this profile.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  if exists (select 1 from public.profile_super_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    raise exception 'You have already Super Liked this member.';
  end if;
  if exists (select 1 from public.profile_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    raise exception 'You have already liked this member.';
  end if;
  if not exists (select 1 from public.profiles p where p.id = p_to_user_id and p.is_discoverable = true and p.visibility in ('public','members')) then
    raise exception 'This profile is not available.';
  end if;
  if exists (select 1 from public.user_blocks b where (b.blocker_id = v_user and b.blocked_user_id = p_to_user_id) or (b.blocker_id = p_to_user_id and b.blocked_user_id = v_user)) then
    raise exception 'This profile is not available.';
  end if;
  v_plan := public.amora_current_membership_plan();
  v_super_limit := case v_plan when 'plus' then 3 when 'vip' then 5 when 'premium' then 10 else 1 end;
  v_like_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  select count(*)::integer into v_super_used from public.profile_super_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_super_used >= v_super_limit then
    raise exception 'You have used all your Super Likes for today. Your limit resets at midnight UTC.';
  end if;
  select count(*)::integer into v_like_used from public.profile_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_like_limit is not null and v_like_used >= v_like_limit then
    raise exception 'You have reached daily like limit for your plan.';
  end if;
  insert into public.profile_super_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  insert into public.profile_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  return true;
end;
$$;
revoke all on function public.send_amora_super_like(uuid) from public, anon;
grant execute on function public.send_amora_super_like(uuid) to authenticated;

create or replace function public.undo_last_amora_pass()
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_limit integer;
  v_used integer;
  v_removed uuid;
begin
  if v_user is null then raise exception 'Please log in first.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  v_plan := public.amora_current_membership_plan();
  v_limit := case v_plan when 'plus' then 5 when 'vip' then 10 when 'premium' then null else 1 end;
  select coalesce(u.used_count,0) into v_used from public.member_entitlement_usage u
  where u.user_id = v_user and u.action = 'undo_pass' and u.period_start = (now() at time zone 'utc')::date;
  v_used := coalesce(v_used,0);
  if v_limit is not null and v_used >= v_limit then
    raise exception 'You have used all your Undo passes for today. Upgrade for more.';
  end if;
  delete from public.profile_passes p
  where p.id = (
    select id from public.profile_passes
    where from_user_id = v_user
    order by created_at desc, id desc limit 1
  ) returning p.id into v_removed;
  if v_removed is null then return false; end if;
  insert into public.member_entitlement_usage(user_id,action,period_start,used_count,updated_at)
  values (v_user,'undo_pass',(now() at time zone 'utc')::date,1,now())
  on conflict (user_id,action,period_start)
  do update set used_count = public.member_entitlement_usage.used_count + 1, updated_at = now();
  return true;
end;
$$;
revoke all on function public.undo_last_amora_pass() from public, anon;
grant execute on function public.undo_last_amora_pass() to authenticated;
revoke delete on public.profile_passes from authenticated;

create or replace function public.activate_amora_profile_boost()
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_limit integer;
  v_used integer;
  v_ends timestamptz;
begin
  if v_user is null then raise exception 'Please log in first.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  select max(ends_at) into v_ends from public.amora_profile_boosts
  where user_id = v_user and ends_at > now();
  if v_ends is not null then
    raise exception 'Your profile is already boosted until %.', to_char(v_ends at time zone 'UTC','YYYY-MM-DD HH24:MI') || ' UTC';
  end if;
  v_plan := public.amora_current_membership_plan();
  v_limit := case v_plan when 'vip' then 1 when 'premium' then 4 else 0 end;
  if v_limit = 0 then raise exception 'Profile Boosts are included with VIP and Premium memberships.'; end if;
  select count(*)::integer into v_used from public.amora_profile_boosts
  where user_id = v_user and created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc';
  if v_used >= v_limit then
    raise exception 'You have used all your Profile Boosts for this month.';
  end if;
  insert into public.amora_profile_boosts(user_id,starts_at,ends_at)
  values (v_user,now(),now() + interval '30 minutes')
  returning ends_at into v_ends;
  return v_ends;
end;
$$;
revoke all on function public.activate_amora_profile_boost() from public, anon;
grant execute on function public.activate_amora_profile_boost() to authenticated;

create or replace function public.get_amora_boosted_profile_ids()
returns table(user_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct b.user_id
  from public.amora_profile_boosts b
  join public.profiles p on p.id = b.user_id
  where b.starts_at <= now() and b.ends_at > now()
    and p.is_discoverable = true and p.visibility in ('public','members')
    and b.user_id <> (select auth.uid())
    and not exists (
      select 1 from public.user_blocks x
      where (x.blocker_id = b.user_id and x.blocked_user_id = (select auth.uid()))
         or (x.blocker_id = (select auth.uid()) and x.blocked_user_id = b.user_id)
    )
    and not exists (select 1 from public.profile_likes l where l.from_user_id = (select auth.uid()) and l.to_user_id = b.user_id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = b.user_id);
$$;
revoke all on function public.get_amora_boosted_profile_ids() from public, anon;
grant execute on function public.get_amora_boosted_profile_ids() to authenticated;

-- Prevent direct client writes from bypassing plan limits. Members use the RPCs above.
revoke insert on public.profile_likes from authenticated;
revoke insert on public.profile_super_likes from authenticated;
revoke delete on public.profile_passes from authenticated;


-- Secure skin entitlement selection and hide expired-plan skins from Discover.
revoke insert, update on public.profile_skin_selections from authenticated;

create or replace function public.select_amora_profile_skin(p_skin_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_plan text;
  v_allowed boolean := false;
begin
  if (select auth.uid()) is null then raise exception 'Please log in first.'; end if;
  if p_skin_id = 'obsidian-diamond' then
    select exists (
      select 1 from public.profile_skin_purchases p
      where p.user_id = (select auth.uid())
        and p.skin_id = 'obsidian-diamond' and p.status = 'successful'
    ) into v_allowed;
  else
    v_plan := public.amora_current_membership_plan();
    v_allowed := case
      when p_skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal') then true
      when p_skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') then v_plan in ('plus','vip','premium')
      when p_skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') then v_plan in ('vip','premium')
      when p_skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') then v_plan = 'premium'
      else false
    end;
  end if;
  if not v_allowed then raise exception 'This profile skin is not included with your active membership or purchase.'; end if;
  insert into public.profile_skin_selections(user_id,skin_id,updated_at)
  values ((select auth.uid()),p_skin_id,now())
  on conflict (user_id) do update set skin_id = excluded.skin_id, updated_at = now();
end;
$$;
revoke all on function public.select_amora_profile_skin(text) from public, anon;
grant execute on function public.select_amora_profile_skin(text) to authenticated;

create or replace function public.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
returns table(user_id uuid, skin_id text)
language sql
stable
security definer
set search_path = ''
as $$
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
  left join active_plans ap on ap.user_id = sel.user_id
  where sel.user_id = any(coalesce(p_user_ids, array[]::uuid[]))
    and (
      sel.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal')
      or (sel.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') and coalesce(ap.plan,'free') in ('plus','vip','premium'))
      or (sel.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') and coalesce(ap.plan,'free') in ('vip','premium'))
      or (sel.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') and ap.plan = 'premium')
      or (sel.skin_id = 'obsidian-diamond' and exists (
        select 1 from public.profile_skin_purchases p
        where p.user_id = sel.user_id and p.skin_id = 'obsidian-diamond' and p.status = 'successful'
      ))
    );
$$;
revoke all on function public.get_amora_visible_profile_skin_selections(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_skin_selections(uuid[]) to authenticated;


-- Process a verified Paystack membership payment atomically. The row lock and
-- conditional status transition make repeated or concurrent webhooks idempotent.
create or replace function public.process_amora_membership_payment(
  p_reference text,
  p_paid_at timestamptz
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payment record;
  v_subscription_id uuid;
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

  select s.id into v_subscription_id
  from public.membership_subscriptions s
  where s.user_id = v_payment.user_id
    and s.status = 'active'
    and (s.current_period_end is null or s.current_period_end > v_paid_at)
  order by s.current_period_end desc nulls first, s.created_at desc
  limit 1
  for update;

  if v_subscription_id is not null then
    update public.membership_subscriptions
    set plan = v_payment.plan,
        status = 'active',
        current_period_start = v_paid_at,
        current_period_end = v_paid_at + interval '30 days',
        updated_at = now()
    where id = v_subscription_id;
  else
    insert into public.membership_subscriptions (
      user_id, plan, status, current_period_start, current_period_end
    ) values (
      v_payment.user_id, v_payment.plan, 'active', v_paid_at, v_paid_at + interval '30 days'
    );
  end if;

  update public.membership_payments
  set status = 'successful', paid_at = v_paid_at
  where id = v_payment.id and status = 'pending';

  if not found then raise exception 'Payment was already processed'; end if;
  return true;
end;
$$;
revoke all on function public.process_amora_membership_payment(text,timestamptz) from public, anon, authenticated;
grant execute on function public.process_amora_membership_payment(text,timestamptz) to service_role;

-- Remove table-level privileges that bypass row-level security.
revoke all on public.user_blocks from anon;
revoke truncate, references, trigger on public.user_blocks from authenticated;
revoke all on public.profile_passes from anon;
revoke truncate, references, trigger on public.profile_passes from authenticated;
revoke all on public.profile_skin_purchases from anon;
revoke truncate, references, trigger on public.profile_skin_purchases from authenticated;

-- Server-side payment handlers need explicit SQL privileges; BYPASSRLS alone
-- does not grant table SELECT/INSERT/UPDATE.
grant select, insert, update on public.membership_subscriptions to service_role;
grant select, insert, update on public.profile_skin_purchases to service_role;

commit;
