alter table public.profile_likes
  add column if not exists is_priority boolean not null default false;

create index if not exists profile_likes_priority_inbox_idx
  on public.profile_likes (to_user_id, is_priority desc, created_at desc);

create or replace function public.send_amora_priority_like(p_to_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_like_limit integer;
  v_like_used integer;
  v_priority_limit integer;
  v_priority_used integer;
begin
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if v_user is null then raise exception 'Please log in first.'; end if;
  if p_to_user_id is null or p_to_user_id = v_user then
    raise exception 'You cannot Priority Like this profile.';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));

  if exists (
    select 1 from public.profile_likes
    where from_user_id = v_user and to_user_id = p_to_user_id
  ) then
    raise exception 'You have already liked this member.';
  end if;

  if not exists (
    select 1 from public.profiles p
    where p.id = p_to_user_id
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled, false) = false
      and p.visibility in ('public','members')
  ) then
    raise exception 'This profile is not available.';
  end if;

  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = v_user and b.blocked_user_id = p_to_user_id)
       or (b.blocker_id = p_to_user_id and b.blocked_user_id = v_user)
  ) then
    raise exception 'This profile is not available.';
  end if;

  v_plan := public.amora_current_membership_plan();
  v_priority_limit := case v_plan when 'vip' then 3 when 'premium' then 5 else 0 end;
  if v_priority_limit = 0 then
    raise exception 'Priority Likes are available with VIP and Premium memberships.';
  end if;

  select count(*)::integer into v_priority_used
  from public.profile_likes
  where from_user_id = v_user
    and is_priority = true
    and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  if v_priority_used >= v_priority_limit then
    raise exception 'You have used all your Priority Likes for today. Your limit resets at midnight UTC.';
  end if;

  v_like_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  select count(*)::integer into v_like_used
  from public.profile_likes
  where from_user_id = v_user
    and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  if v_like_limit is not null and v_like_used >= v_like_limit then
    raise exception 'You have reached daily like limit for your plan.';
  end if;

  insert into public.profile_likes(from_user_id, to_user_id, is_priority)
  values (v_user, p_to_user_id, true);

  return true;
end;
$function$;

revoke all on function public.send_amora_priority_like(uuid) from public, anon;
grant execute on function public.send_amora_priority_like(uuid) to authenticated;

create or replace function public.get_amora_entitlement_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_likes_limit integer;
  v_super_limit integer;
  v_undo_limit integer;
  v_boost_limit integer;
  v_priority_limit integer;
  v_likes_used integer;
  v_super_used integer;
  v_priority_used integer;
  v_undo_used integer;
  v_boost_used integer;
  v_boost_until timestamptz;
  v_today date := (now() at time zone 'utc')::date;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if v_user is null then raise exception 'Please log in to view membership benefits.'; end if;

  v_plan := public.amora_current_membership_plan();
  v_likes_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  v_super_limit := case v_plan when 'plus' then 3 when 'vip' then 5 when 'premium' then 10 else 1 end;
  v_priority_limit := case v_plan when 'vip' then 3 when 'premium' then 5 else 0 end;
  v_undo_limit := case v_plan when 'plus' then 5 when 'vip' then 10 when 'premium' then null else 1 end;
  v_boost_limit := case v_plan when 'vip' then 1 when 'premium' then 4 else 0 end;

  select count(*)::integer into v_likes_used
  from public.profile_likes l
  where l.from_user_id = v_user
    and l.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select count(*)::integer into v_super_used
  from public.profile_super_likes s
  where s.from_user_id = v_user
    and s.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select count(*)::integer into v_priority_used
  from public.profile_likes l
  where l.from_user_id = v_user
    and l.is_priority = true
    and l.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select coalesce(u.used_count,0) into v_undo_used
  from public.member_entitlement_usage u
  where u.user_id = v_user and u.action = 'undo_pass' and u.period_start = v_today;
  v_undo_used := coalesce(v_undo_used,0);

  select count(*)::integer into v_boost_used
  from public.amora_profile_boosts b
  where b.user_id = v_user
    and b.created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc';

  select max(b.ends_at) into v_boost_until
  from public.amora_profile_boosts b
  where b.user_id = v_user and b.ends_at > now();

  return jsonb_build_object(
    'plan', v_plan,
    'daily_likes_limit', v_likes_limit,
    'daily_likes_used', coalesce(v_likes_used,0),
    'daily_super_likes_limit', v_super_limit,
    'daily_super_likes_used', coalesce(v_super_used,0),
    'daily_priority_likes_limit', v_priority_limit,
    'daily_priority_likes_used', coalesce(v_priority_used,0),
    'daily_undo_limit', v_undo_limit,
    'daily_undo_used', v_undo_used,
    'monthly_boost_limit', v_boost_limit,
    'monthly_boost_used', coalesce(v_boost_used,0),
    'boost_active_until', v_boost_until,
    'resets_at_utc', (date_trunc('day', now() at time zone 'utc') + interval '1 day') at time zone 'utc'
  );
end;
$function$;

create or replace function public.get_amora_likes_received_priority()
returns table(
  id uuid,
  display_name text,
  username text,
  avatar_url text,
  country text,
  is_super_like boolean,
  is_priority boolean,
  liked_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $function$
  select p.id, p.display_name, p.username, p.avatar_url, p.country,
         (s.id is not null) as is_super_like,
         l.is_priority,
         l.created_at
  from public.profile_likes l
  join public.profiles p on p.id = l.from_user_id
  left join public.profile_super_likes s
    on s.from_user_id = l.from_user_id and s.to_user_id = l.to_user_id
  where public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and l.to_user_id = (select auth.uid())
    and p.is_discoverable = true
    and p.visibility in ('public','members')
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = l.from_user_id and b.blocked_user_id = (select auth.uid()))
         or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.from_user_id)
    )
  order by (s.id is not null) desc, l.is_priority desc, l.created_at desc
  limit 50;
$function$;

revoke all on function public.get_amora_likes_received_priority() from public, anon;
grant execute on function public.get_amora_likes_received_priority() to authenticated;
