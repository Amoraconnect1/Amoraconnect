-- AMORA OWNER ANALYTICS + MEMBER ACTIVITY
-- DRAFT ONLY. Apply only to an isolated test database until release approval.
begin;

create table if not exists public.amora_member_activity (
  user_id uuid primary key references auth.users(id) on delete cascade,
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
alter table public.amora_member_activity enable row level security;
revoke all on public.amora_member_activity from public, anon, authenticated;
grant all on public.amora_member_activity to service_role;
create index if not exists amora_member_activity_last_seen_idx
  on public.amora_member_activity(last_seen_at desc);

create or replace function public.record_amora_member_activity()
returns void
language plpgsql
security definer
set search_path = ''
as $activity$
declare v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode='42501';
  end if;
  insert into public.amora_member_activity(user_id,last_seen_at)
  values (v_user_id,now())
  on conflict (user_id) do update
    set last_seen_at=excluded.last_seen_at
    where public.amora_member_activity.last_seen_at < now() - interval '1 minute';
end;
$activity$;
revoke all on function public.record_amora_member_activity() from public, anon;
grant execute on function public.record_amora_member_activity() to authenticated;

create or replace function public.admin_get_amora_analytics(p_days integer default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $analytics$
declare
  v_since timestamptz;
  v_result jsonb;
begin
  if not public.is_amora_staff('analytics') then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  if p_days is null or p_days not in (7,30,90,365,0) then
    raise exception 'Choose 7, 30, 90, 365 days, or 0 for all time' using errcode='22023';
  end if;
  v_since := case when p_days=0 then '-infinity'::timestamptz
                  else now() - make_interval(days => p_days) end;

  select jsonb_build_object(
    'period_days',p_days,
    'total_members',(select count(*) from auth.users),
    'new_members',(select count(*) from auth.users u where u.created_at>=v_since),
    'active_24h',(select count(*) from public.amora_member_activity a where a.last_seen_at>=now()-interval '24 hours'),
    'active_7d',(select count(*) from public.amora_member_activity a where a.last_seen_at>=now()-interval '7 days'),
    'active_30d',(select count(*) from public.amora_member_activity a where a.last_seen_at>=now()-interval '30 days'),
    'online_5m',(select count(*) from public.amora_member_activity a where a.last_seen_at>=now()-interval '5 minutes'),
    'matches_created',(select count(*) from public.matches m where m.created_at>=v_since),
    'likes_sent',(select count(*) from public.profile_likes l where l.created_at>=v_since),
    'messages_sent',(select count(*) from public.messages m where m.created_at>=v_since),
    'paid_members',(select count(*) from (
      select distinct on (s.user_id) s.user_id
      from public.membership_subscriptions s
      where s.status='active' and (s.current_period_start is null or s.current_period_start<=now())
        and (s.current_period_end is null or s.current_period_end>now())
      order by s.user_id, s.current_period_end desc nulls last, s.created_at desc
    ) active_paid),
    'membership_tiers',(
      with active_paid as (
        select distinct on (s.user_id) s.user_id, lower(s.plan) as plan
        from public.membership_subscriptions s
        where s.status='active' and (s.current_period_start is null or s.current_period_start<=now())
          and (s.current_period_end is null or s.current_period_end>now())
        order by s.user_id, s.current_period_end desc nulls last, s.created_at desc
      ),
      counts as (
        select plan,count(*)::bigint as member_count from active_paid group by plan
        union all
        select 'free'::text,
          greatest(0,(select count(*) from auth.users) - (select count(*) from active_paid))::bigint
      )
      select jsonb_object_agg(plan,member_count) from counts
    ),
    'successful_payments',(select count(*) from public.membership_payments p
      where lower(p.status) in ('success','successful','paid','completed')
        and coalesce(p.paid_at,p.created_at)>=v_since),
    'revenue_kes',(select coalesce(sum(p.amount_kes),0) from public.membership_payments p
      where lower(p.status) in ('success','successful','paid','completed')
        and coalesce(p.paid_at,p.created_at)>=v_since)
  ) into v_result;
  return v_result;
end;
$analytics$;
revoke all on function public.admin_get_amora_analytics(integer) from public, anon;
grant execute on function public.admin_get_amora_analytics(integer) to authenticated;

commit;
