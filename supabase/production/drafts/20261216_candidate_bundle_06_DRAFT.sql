-- AmoraConnect production compatibility candidate 06/07 — DRAFT, STAGING ONLY.
-- Source migrations 61–72 of the 80 post-baseline migrations, exact source order.
-- Core schema snapshot intentionally excluded; this is not approved for production.
-- SOURCE: supabase/migrations/20261215213519_require_server_side_like_quota_enforcement.sql
-- SHA: 6754fa02fb971cc806365dce7e65b2741a683d17
drop policy if exists "Members can like another profile once" on public.profile_likes;
drop policy if exists "Members can send super likes" on public.profile_super_likes;


-- SOURCE: supabase/migrations/20261215213602_hide_incognito_profiles_from_boost_ranking.sql
-- SHA: cb0db48171bb5a254a25c9f4542f177445ae8410
create or replace function public.get_amora_boosted_profile_ids()
returns table(user_id uuid)
language sql stable security definer set search_path to ''
as $function$
  select distinct b.user_id
  from public.amora_profile_boosts b
  join public.profiles p on p.id=b.user_id
  where public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and b.starts_at<=now() and b.ends_at>now()
    and p.is_discoverable=true
    and coalesce(p.incognito_enabled,false)=false
    and p.visibility in ('public','members')
    and b.user_id<>(select auth.uid())
    and not exists (
      select 1 from public.user_blocks x
      where (x.blocker_id=b.user_id and x.blocked_user_id=(select auth.uid()))
         or (x.blocker_id=(select auth.uid()) and x.blocked_user_id=b.user_id)
    )
    and not exists(select 1 from public.profile_likes l where l.from_user_id=(select auth.uid()) and l.to_user_id=b.user_id)
    and not exists(select 1 from public.profile_passes x where x.from_user_id=(select auth.uid()) and x.to_user_id=b.user_id);
$function$;


-- SOURCE: supabase/migrations/20261215213630_restrict_member_discovery_helper_rpcs.sql
-- SHA: bafe1b1f630524b59d8f58f5b8fa42188dbb785a
create or replace function public.get_amora_boosted_profile_ids()
returns table(user_id uuid)
language sql stable security definer set search_path to ''
as $function$
  select distinct b.user_id
  from public.amora_profile_boosts b
  join public.profiles p on p.id=b.user_id
  where (select auth.uid()) is not null
    and public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and b.starts_at<=now() and b.ends_at>now()
    and p.is_discoverable=true
    and coalesce(p.incognito_enabled,false)=false
    and p.visibility in ('public','members')
    and b.user_id<>(select auth.uid())
    and not exists (
      select 1 from public.user_blocks x
      where (x.blocker_id=b.user_id and x.blocked_user_id=(select auth.uid()))
         or (x.blocker_id=(select auth.uid()) and x.blocked_user_id=b.user_id)
    )
    and not exists(select 1 from public.profile_likes l where l.from_user_id=(select auth.uid()) and l.to_user_id=b.user_id)
    and not exists(select 1 from public.profile_passes x where x.from_user_id=(select auth.uid()) and x.to_user_id=b.user_id);
$function$;

revoke execute on function public.get_amora_boosted_profile_ids() from public, anon;
grant execute on function public.get_amora_boosted_profile_ids() to authenticated;

revoke execute on function public.get_amora_visible_profile_memberships(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_memberships(uuid[]) to authenticated;

revoke execute on function public.get_amora_visible_profile_skin_selections(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_skin_selections(uuid[]) to authenticated;


-- SOURCE: supabase/migrations/20261215214101_add_priority_likes.sql
-- SHA: e92d38a2dd5bbe3276c1d79da578c36771367fa0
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
  v_existing_priority boolean;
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

  select l.is_priority into v_existing_priority
  from public.profile_likes l
  where l.from_user_id = v_user and l.to_user_id = p_to_user_id;
  if found then
    if v_existing_priority then return false; end if;
    raise exception 'You have already liked this member.';
  end if;

  if not exists (
    select 1 from public.profiles p
    where p.id = p_to_user_id
      and p.is_discoverable = true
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
  if not exists (select 1 from public.get_amora_recommendations() r where r.id = p_to_user_id) then
    raise exception 'This profile is not available for matching.';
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
  v_has_undoable_pass boolean := false;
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
  select exists (
    select 1 from public.profile_passes p where p.from_user_id = v_user
  ) into v_has_undoable_pass;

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
    'has_undoable_pass', v_has_undoable_pass,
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


-- SOURCE: supabase/migrations/20261215214357_add_secure_speed_dating_sessions.sql
-- SHA: 598d35c02dac474153a888c483caefa07eaf965f
create table if not exists public.amora_speed_date_queue (
  user_id uuid primary key references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '5 minutes')
);

create table if not exists public.amora_speed_date_sessions (
  id uuid primary key default gen_random_uuid(),
  participant_a uuid not null references auth.users(id) on delete cascade,
  participant_b uuid not null references auth.users(id) on delete cascade,
  status text not null default 'active'
    check (status in ('active','awaiting_decision','matched','passed','expired','cancelled')),
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null default (now() + interval '3 minutes'),
  decision_expires_at timestamptz,
  participant_a_liked boolean,
  participant_b_liked boolean,
  match_id uuid references public.matches(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint amora_speed_date_distinct_members check (participant_a <> participant_b)
);

create index if not exists amora_speed_date_queue_expiry_idx
  on public.amora_speed_date_queue (expires_at, joined_at);
create index if not exists amora_speed_date_sessions_a_idx
  on public.amora_speed_date_sessions (participant_a, created_at desc);
create index if not exists amora_speed_date_sessions_b_idx
  on public.amora_speed_date_sessions (participant_b, created_at desc);

alter table public.amora_speed_date_queue enable row level security;
alter table public.amora_speed_date_sessions enable row level security;
revoke all on public.amora_speed_date_queue from anon, authenticated;
revoke all on public.amora_speed_date_sessions from anon, authenticated;
grant select on public.amora_speed_date_sessions to authenticated;

drop policy if exists "Speed date participants can read their sessions" on public.amora_speed_date_sessions;
create policy "Speed date participants can read their sessions"
on public.amora_speed_date_sessions for select to authenticated
using ((select auth.uid()) = participant_a or (select auth.uid()) = participant_b);

drop policy if exists "Speed date participants can receive call signals" on realtime.messages;
create policy "Speed date participants can receive call signals"
on realtime.messages for select to authenticated
using (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-speed-date'
  and exists (
    select 1 from public.amora_speed_date_sessions s
    where s.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = s.participant_a or (select auth.uid()) = s.participant_b)
      and s.status = 'active'
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id = s.participant_a and b.blocked_user_id = s.participant_b)
           or (b.blocker_id = s.participant_b and b.blocked_user_id = s.participant_a)
      )
  )
);

drop policy if exists "Speed date participants can send call signals" on realtime.messages;
create policy "Speed date participants can send call signals"
on realtime.messages for insert to authenticated
with check (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-speed-date'
  and exists (
    select 1 from public.amora_speed_date_sessions s
    where s.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = s.participant_a or (select auth.uid()) = s.participant_b)
      and s.status = 'active'
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id = s.participant_a and b.blocked_user_id = s.participant_b)
           or (b.blocker_id = s.participant_b and b.blocked_user_id = s.participant_a)
      )
  )
);

create or replace function public.join_amora_speed_date_queue()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_candidate uuid;
  v_session public.amora_speed_date_sessions%rowtype;
begin
  if v_user is null then raise exception 'Please sign in to join Speed Dating.'; end if;
  if not public.is_amora_app_available() or not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Speed Dating is temporarily unavailable.' using errcode='55000';
  end if;
  if not exists (
    select 1 from public.profiles p
    join public.private_user_details d on d.user_id = p.id
    where p.id = v_user
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled,false) = false
      and p.visibility in ('public','members')
      and d.date_of_birth <= (current_date - interval '18 years')::date
  ) then
    raise exception 'Complete an eligible 18+ discoverable profile before joining Speed Dating.';
  end if;
  if not exists (select 1 from public.member_match_profiles m where m.user_id = v_user) then
    raise exception 'Complete your dating preferences before joining Speed Dating.';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('amora-speed-date-queue', 0));

  select * into v_session
  from public.amora_speed_date_sessions s
  where s.status in ('active','awaiting_decision')
    and (s.participant_a = v_user or s.participant_b = v_user)
  order by s.created_at desc
  limit 1;

  if found then
    return jsonb_build_object('state','session','session_id',v_session.id,
      'status',v_session.status,'ends_at',v_session.ends_at);
  end if;

  delete from public.amora_speed_date_queue where expires_at <= now();

  with compatible as (
    select r.id from public.get_amora_recommendations() r
  )
  select q.user_id into v_candidate
  from public.amora_speed_date_queue q
  join compatible c on c.id = q.user_id
  join public.profiles p on p.id = q.user_id
  join public.private_user_details d on d.user_id = q.user_id
  where q.user_id <> v_user
    and q.expires_at > now()
    and p.is_discoverable = true
    and coalesce(p.incognito_enabled,false) = false
    and p.visibility in ('public','members')
    and d.date_of_birth <= (current_date - interval '18 years')::date
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = v_user and b.blocked_user_id = q.user_id)
         or (b.blocker_id = q.user_id and b.blocked_user_id = v_user)
    )
    and not exists (
      select 1 from public.amora_speed_date_sessions old
      where old.participant_a = least(v_user,q.user_id)
        and old.participant_b = greatest(v_user,q.user_id)
        and old.status in ('matched','passed')
    )
    and not exists (
      select 1 from public.amora_speed_date_sessions active
      where active.status in ('active','awaiting_decision')
        and (active.participant_a = q.user_id or active.participant_b = q.user_id)
    )
  order by q.joined_at
  for update of q skip locked
  limit 1;

  if v_candidate is not null then
    insert into public.amora_speed_date_sessions(participant_a,participant_b)
    values (v_candidate,v_user)
    returning * into v_session;
    delete from public.amora_speed_date_queue where user_id in (v_candidate,v_user);
    return jsonb_build_object('state','session','session_id',v_session.id,
      'status',v_session.status,'ends_at',v_session.ends_at);
  end if;

  insert into public.amora_speed_date_queue(user_id,joined_at,expires_at)
  values (v_user,now(),now()+interval '5 minutes')
  on conflict (user_id) do update set joined_at=excluded.joined_at, expires_at=excluded.expires_at;

  return jsonb_build_object('state','waiting','expires_at',now()+interval '5 minutes');
end;
$function$;

create or replace function public.get_amora_speed_date_status()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_partner uuid;
  v_partner_name text;
  v_partner_avatar text;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;

  update public.amora_speed_date_sessions
  set status='awaiting_decision', decision_expires_at=now()+interval '2 minutes'
  where status='active' and ends_at <= now()
    and (participant_a = v_user or participant_b = v_user);

  update public.amora_speed_date_sessions
  set status='expired'
  where status='awaiting_decision' and decision_expires_at <= now()
    and (participant_a = v_user or participant_b = v_user);

  select * into v_session
  from public.amora_speed_date_sessions s
  where s.participant_a = v_user or s.participant_b = v_user
  order by s.created_at desc limit 1;

  if found and v_session.status in ('active','awaiting_decision') then
    v_partner := case when v_session.participant_a = v_user then v_session.participant_b else v_session.participant_a end;
    select p.display_name,p.avatar_url into v_partner_name,v_partner_avatar
    from public.profiles p where p.id=v_partner;
    return jsonb_build_object(
      'state','session','session_id',v_session.id,'status',v_session.status,
      'participant_a',v_session.participant_a,'partner_id',v_partner,
      'partner_name',v_partner_name,'partner_avatar_url',v_partner_avatar,
      'ends_at',v_session.ends_at,'decision_expires_at',v_session.decision_expires_at,
      'liked_by_me',case when v_session.participant_a=v_user then v_session.participant_a_liked else v_session.participant_b_liked end,
      'liked_by_them',case when v_session.participant_a=v_user then v_session.participant_b_liked else v_session.participant_a_liked end
    );
  end if;

  if exists (select 1 from public.amora_speed_date_queue q where q.user_id=v_user and q.expires_at>now()) then
    return jsonb_build_object('state','waiting');
  end if;
  delete from public.amora_speed_date_queue where user_id=v_user;

  if found then
    return jsonb_build_object('state',v_session.status,'session_id',v_session.id,'match_id',v_session.match_id);
  end if;
  return jsonb_build_object('state','idle');
end;
$function$;

create or replace function public.leave_amora_speed_date()
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('amora-speed-date-queue', 0));
  delete from public.amora_speed_date_queue where user_id=v_user;
  update public.amora_speed_date_sessions
  set status='cancelled'
  where status in ('active','awaiting_decision')
    and (participant_a=v_user or participant_b=v_user);
  return true;
end;
$function$;

create or replace function public.respond_amora_speed_date(p_session_id uuid,p_like boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_match_id uuid;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  select * into v_session from public.amora_speed_date_sessions
  where id=p_session_id for update;
  if not found or (v_session.participant_a<>v_user and v_session.participant_b<>v_user) then
    raise exception 'Speed date session not found.';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Speed Dating is temporarily unavailable.' using errcode='55000';
  end if;
  if public.are_users_blocked(v_session.participant_a,v_session.participant_b) then
    raise exception 'This Speed Dating session is no longer available.' using errcode='42501';
  end if;
  if v_session.status not in ('active','awaiting_decision') or now()<v_session.ends_at then
    raise exception 'You can choose Like or Pass after the speed date ends.';
  end if;

  if v_user=v_session.participant_a then
    update public.amora_speed_date_sessions
    set participant_a_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  else
    update public.amora_speed_date_sessions
    set participant_b_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  end if;

  if v_session.participant_a_liked is true and v_session.participant_b_liked is true then
    insert into public.matches(user_a,user_b)
    values (least(v_session.participant_a,v_session.participant_b),greatest(v_session.participant_a,v_session.participant_b))
    on conflict (user_a,user_b) do nothing;
    select m.id into v_match_id from public.matches m
    where m.user_a=least(v_session.participant_a,v_session.participant_b)
      and m.user_b=greatest(v_session.participant_a,v_session.participant_b)
    limit 1;
    insert into public.conversations(match_id) values (v_match_id)
    on conflict (match_id) do nothing;
    update public.amora_speed_date_sessions
    set status='matched',match_id=v_match_id,decision_expires_at=null
    where id=p_session_id;
    return jsonb_build_object('status','matched','match_id',v_match_id);
  end if;

  if not p_like then
    update public.amora_speed_date_sessions set status='passed' where id=p_session_id;
    return jsonb_build_object('status','passed');
  end if;

  return jsonb_build_object('status','awaiting_decision');
end;
$function$;

revoke all on function public.join_amora_speed_date_queue() from public,anon;
revoke all on function public.get_amora_speed_date_status() from public,anon;
revoke all on function public.leave_amora_speed_date() from public,anon;
revoke all on function public.respond_amora_speed_date(uuid,boolean) from public,anon;
grant execute on function public.join_amora_speed_date_queue() to authenticated;
grant execute on function public.get_amora_speed_date_status() to authenticated;
grant execute on function public.leave_amora_speed_date() to authenticated;
grant execute on function public.respond_amora_speed_date(uuid,boolean) to authenticated;


-- SOURCE: supabase/migrations/20261215214410_harden_speed_date_session_decisions.sql
-- SHA: b8bfe8420666687644dc955487428e5d9cc2db15
create or replace function public.get_amora_speed_date_status()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_partner uuid;
  v_partner_name text;
  v_partner_avatar text;
  v_has_session boolean := false;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;

  update public.amora_speed_date_sessions
  set status='awaiting_decision', decision_expires_at=now()+interval '2 minutes'
  where status='active' and ends_at <= now()
    and (participant_a = v_user or participant_b = v_user);

  update public.amora_speed_date_sessions
  set status='expired'
  where status='awaiting_decision' and decision_expires_at <= now()
    and (participant_a = v_user or participant_b = v_user);

  select * into v_session
  from public.amora_speed_date_sessions s
  where s.participant_a = v_user or s.participant_b = v_user
  order by s.created_at desc limit 1;
  v_has_session := found;

  if v_has_session and v_session.status in ('active','awaiting_decision') then
    v_partner := case when v_session.participant_a = v_user then v_session.participant_b else v_session.participant_a end;
    select p.display_name,p.avatar_url into v_partner_name,v_partner_avatar
    from public.profiles p where p.id=v_partner;
    return jsonb_build_object(
      'state','session','session_id',v_session.id,'status',v_session.status,
      'participant_a',v_session.participant_a,'partner_id',v_partner,
      'partner_name',v_partner_name,'partner_avatar_url',v_partner_avatar,
      'ends_at',v_session.ends_at,'decision_expires_at',v_session.decision_expires_at,
      'liked_by_me',case when v_session.participant_a=v_user then v_session.participant_a_liked else v_session.participant_b_liked end,
      'liked_by_them',case when v_session.participant_a=v_user then v_session.participant_b_liked else v_session.participant_a_liked end
    );
  end if;

  if exists (select 1 from public.amora_speed_date_queue q where q.user_id=v_user and q.expires_at>now()) then
    return jsonb_build_object('state','waiting');
  end if;
  delete from public.amora_speed_date_queue where user_id=v_user;

  if v_has_session then
    return jsonb_build_object('state',v_session.status,'session_id',v_session.id,'match_id',v_session.match_id);
  end if;
  return jsonb_build_object('state','idle');
end;
$function$;

create or replace function public.respond_amora_speed_date(p_session_id uuid,p_like boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_match_id uuid;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  select * into v_session from public.amora_speed_date_sessions
  where id=p_session_id for update;
  if not found or (v_session.participant_a<>v_user and v_session.participant_b<>v_user) then
    raise exception 'Speed date session not found.';
  end if;
  if v_session.status not in ('active','awaiting_decision') or now()<v_session.ends_at then
    raise exception 'You can choose Like or Pass after the speed date ends.';
  end if;
  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id=v_session.participant_a and b.blocked_user_id=v_session.participant_b)
       or (b.blocker_id=v_session.participant_b and b.blocked_user_id=v_session.participant_a)
  ) then
    update public.amora_speed_date_sessions set status='cancelled' where id=p_session_id;
    raise exception 'This speed date is no longer available.';
  end if;

  if v_user=v_session.participant_a then
    update public.amora_speed_date_sessions
    set participant_a_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  else
    update public.amora_speed_date_sessions
    set participant_b_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  end if;

  if v_session.participant_a_liked is true and v_session.participant_b_liked is true then
    insert into public.matches(user_a,user_b)
    values (least(v_session.participant_a,v_session.participant_b),greatest(v_session.participant_a,v_session.participant_b))
    on conflict (user_a,user_b) do nothing;
    select m.id into v_match_id from public.matches m
    where m.user_a=least(v_session.participant_a,v_session.participant_b)
      and m.user_b=greatest(v_session.participant_a,v_session.participant_b)
    limit 1;
    insert into public.conversations(match_id) values (v_match_id)
    on conflict (match_id) do nothing;
    update public.amora_speed_date_sessions
    set status='matched',match_id=v_match_id,decision_expires_at=null
    where id=p_session_id;
    return jsonb_build_object('status','matched','match_id',v_match_id);
  end if;

  if not p_like then
    update public.amora_speed_date_sessions set status='passed' where id=p_session_id;
    return jsonb_build_object('status','passed');
  end if;

  return jsonb_build_object('status','awaiting_decision');
end;
$function$;


-- SOURCE: supabase/migrations/20261215214428_allow_early_speed_date_decisions.sql
-- SHA: da388d188bac08d2e2de50957870cb9bdf69c1ad
create or replace function public.respond_amora_speed_date(p_session_id uuid,p_like boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_match_id uuid;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  select * into v_session from public.amora_speed_date_sessions
  where id=p_session_id for update;
  if not found or (v_session.participant_a<>v_user and v_session.participant_b<>v_user) then
    raise exception 'Speed date session not found.';
  end if;
  if v_session.status not in ('active','awaiting_decision') then
    raise exception 'This speed date is no longer accepting responses.';
  end if;
  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id=v_session.participant_a and b.blocked_user_id=v_session.participant_b)
       or (b.blocker_id=v_session.participant_b and b.blocked_user_id=v_session.participant_a)
  ) then
    raise exception 'This speed date is no longer available.';
  end if;

  if v_user=v_session.participant_a then
    update public.amora_speed_date_sessions
    set participant_a_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  else
    update public.amora_speed_date_sessions
    set participant_b_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  end if;

  if v_session.participant_a_liked is true and v_session.participant_b_liked is true then
    insert into public.matches(user_a,user_b)
    values (least(v_session.participant_a,v_session.participant_b),greatest(v_session.participant_a,v_session.participant_b))
    on conflict (user_a,user_b) do nothing;
    select m.id into v_match_id from public.matches m
    where m.user_a=least(v_session.participant_a,v_session.participant_b)
      and m.user_b=greatest(v_session.participant_a,v_session.participant_b)
    limit 1;
    insert into public.conversations(match_id) values (v_match_id)
    on conflict (match_id) do nothing;
    update public.amora_speed_date_sessions
    set status='matched',match_id=v_match_id,decision_expires_at=null
    where id=p_session_id;
    return jsonb_build_object('status','matched','match_id',v_match_id);
  end if;

  if not p_like then
    update public.amora_speed_date_sessions set status='passed' where id=p_session_id;
    return jsonb_build_object('status','passed');
  end if;

  return jsonb_build_object('status','awaiting_decision');
end;
$function$;


-- SOURCE: supabase/migrations/20261215214559_require_speed_date_preference_profiles.sql
-- SHA: 62552e958b1940111168096d56eb186d5265d282
create or replace function public.join_amora_speed_date_queue()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_candidate uuid;
  v_session public.amora_speed_date_sessions%rowtype;
begin
  if v_user is null then raise exception 'Please sign in to join Speed Dating.'; end if;
  if not public.is_amora_app_available() or not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Speed Dating is temporarily unavailable.' using errcode='55000';
  end if;
  if not exists (
    select 1 from public.profiles p
    join public.private_user_details d on d.user_id = p.id
    where p.id = v_user
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled,false) = false
      and p.visibility in ('public','members')
      and d.date_of_birth <= (current_date - interval '18 years')::date
  ) then
    raise exception 'Complete an eligible 18+ discoverable profile before joining Speed Dating.';
  end if;
  if not exists (select 1 from public.member_match_profiles m where m.user_id = v_user) then
    raise exception 'Complete your dating preferences before joining Speed Dating.';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('amora-speed-date-queue', 0));

  select * into v_session
  from public.amora_speed_date_sessions s
  where s.status in ('active','awaiting_decision')
    and (s.participant_a = v_user or s.participant_b = v_user)
  order by s.created_at desc limit 1;
  if found then
    return jsonb_build_object('state','session','session_id',v_session.id,
      'status',v_session.status,'ends_at',v_session.ends_at);
  end if;

  delete from public.amora_speed_date_queue where expires_at <= now();

  with compatible as (select r.id from public.get_amora_recommendations() r)
  select q.user_id into v_candidate
  from public.amora_speed_date_queue q
  join compatible c on c.id=q.user_id
  join public.profiles p on p.id=q.user_id
  join public.private_user_details d on d.user_id=q.user_id
  join public.member_match_profiles mp on mp.user_id=q.user_id
  where q.user_id<>v_user and q.expires_at>now()
    and p.is_discoverable=true and coalesce(p.incognito_enabled,false)=false
    and p.visibility in ('public','members')
    and d.date_of_birth <= (current_date - interval '18 years')::date
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=v_user and b.blocked_user_id=q.user_id)
         or (b.blocker_id=q.user_id and b.blocked_user_id=v_user)
    )
    and not exists (
      select 1 from public.amora_speed_date_sessions old
      where old.participant_a=least(v_user,q.user_id)
        and old.participant_b=greatest(v_user,q.user_id)
        and old.status in ('matched','passed')
    )
    and not exists (
      select 1 from public.amora_speed_date_sessions active
      where active.status in ('active','awaiting_decision')
        and (active.participant_a=q.user_id or active.participant_b=q.user_id)
    )
  order by q.joined_at
  for update of q skip locked limit 1;

  if v_candidate is not null then
    insert into public.amora_speed_date_sessions(participant_a,participant_b)
    values(v_candidate,v_user) returning * into v_session;
    delete from public.amora_speed_date_queue where user_id in(v_candidate,v_user);
    return jsonb_build_object('state','session','session_id',v_session.id,
      'status',v_session.status,'ends_at',v_session.ends_at);
  end if;

  insert into public.amora_speed_date_queue(user_id,joined_at,expires_at)
  values(v_user,now(),now()+interval '5 minutes')
  on conflict(user_id) do update set joined_at=excluded.joined_at,expires_at=excluded.expires_at;
  return jsonb_build_object('state','waiting','expires_at',now()+interval '5 minutes');
end;
$function$;


-- SOURCE: supabase/migrations/20261215214633_add_finish_speed_date_rpc.sql
-- SHA: fb0a9e7efc12c86a2946337454aaa546252f5793
create or replace function public.finish_amora_speed_date(p_session_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  select * into v_session from public.amora_speed_date_sessions
  where id=p_session_id for update;
  if not found or (v_session.participant_a<>v_user and v_session.participant_b<>v_user) then
    raise exception 'Speed date session not found.';
  end if;
  if v_session.status='awaiting_decision' then return true; end if;
  if v_session.status<>'active' then return false; end if;
  update public.amora_speed_date_sessions
  set status='awaiting_decision',
      ends_at=least(ends_at,now()),
      decision_expires_at=now()+interval '2 minutes'
  where id=p_session_id;
  return true;
end;
$function$;
revoke all on function public.finish_amora_speed_date(uuid) from public,anon;
grant execute on function public.finish_amora_speed_date(uuid) to authenticated;


-- SOURCE: supabase/migrations/20261215214655_require_finished_speed_date_before_choice.sql
-- SHA: 080693f1707e54ec93e75d72f51f8347665ebb9e
create or replace function public.respond_amora_speed_date(p_session_id uuid,p_like boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_match_id uuid;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  select * into v_session from public.amora_speed_date_sessions
  where id=p_session_id for update;
  if not found or (v_session.participant_a<>v_user and v_session.participant_b<>v_user) then
    raise exception 'Speed date session not found.';
  end if;
  if v_session.status<>'awaiting_decision' then
    raise exception 'Finish your video date before choosing Like or Pass.';
  end if;
  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id=v_session.participant_a and b.blocked_user_id=v_session.participant_b)
       or (b.blocker_id=v_session.participant_b and b.blocked_user_id=v_session.participant_a)
  ) then
    raise exception 'This speed date is no longer available.';
  end if;

  if v_user=v_session.participant_a then
    update public.amora_speed_date_sessions
    set participant_a_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  else
    update public.amora_speed_date_sessions
    set participant_b_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  end if;

  if v_session.participant_a_liked is true and v_session.participant_b_liked is true then
    insert into public.matches(user_a,user_b)
    values (least(v_session.participant_a,v_session.participant_b),greatest(v_session.participant_a,v_session.participant_b))
    on conflict (user_a,user_b) do nothing;
    select m.id into v_match_id from public.matches m
    where m.user_a=least(v_session.participant_a,v_session.participant_b)
      and m.user_b=greatest(v_session.participant_a,v_session.participant_b)
    limit 1;
    insert into public.conversations(match_id) values (v_match_id)
    on conflict (match_id) do nothing;
    update public.amora_speed_date_sessions
    set status='matched',match_id=v_match_id,decision_expires_at=null
    where id=p_session_id;
    return jsonb_build_object('status','matched','match_id',v_match_id);
  end if;

  if not p_like then
    update public.amora_speed_date_sessions set status='passed' where id=p_session_id;
    return jsonb_build_object('status','passed');
  end if;

  return jsonb_build_object('status','awaiting_decision');
end;
$function$;


-- SOURCE: supabase/migrations/20261215214727_bind_speed_date_signals_to_session_members.sql
-- SHA: 7943a16b320528fc0913d7bae1f76617b8031ab8
drop policy if exists "Speed date participants can receive call signals" on realtime.messages;
create policy "Speed date participants can receive call signals"
on realtime.messages for select to authenticated
using (
  extension='broadcast'
  and split_part(realtime.topic(),':',1)='amora-speed-date'
  and payload->>'to'=(select auth.uid())::text
  and exists (
    select 1 from public.amora_speed_date_sessions s
    where s.id::text=split_part(realtime.topic(),':',2)
      and ((select auth.uid())=s.participant_a or (select auth.uid())=s.participant_b)
      and s.status='active'
      and payload->>'from'=case when (select auth.uid())=s.participant_a then s.participant_b::text else s.participant_a::text end
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id=s.participant_a and b.blocked_user_id=s.participant_b)
           or (b.blocker_id=s.participant_b and b.blocked_user_id=s.participant_a)
      )
  )
);

drop policy if exists "Speed date participants can send call signals" on realtime.messages;
create policy "Speed date participants can send call signals"
on realtime.messages for insert to authenticated
with check (
  extension='broadcast'
  and split_part(realtime.topic(),':',1)='amora-speed-date'
  and payload->>'from'=(select auth.uid())::text
  and exists (
    select 1 from public.amora_speed_date_sessions s
    where s.id::text=split_part(realtime.topic(),':',2)
      and ((select auth.uid())=s.participant_a or (select auth.uid())=s.participant_b)
      and s.status='active'
      and payload->>'to'=case when (select auth.uid())=s.participant_a then s.participant_b::text else s.participant_a::text end
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id=s.participant_a and b.blocked_user_id=s.participant_b)
           or (b.blocker_id=s.participant_b and b.blocked_user_id=s.participant_a)
      )
  )
);


-- SOURCE: supabase/migrations/20261215214740_enforce_speed_date_decision_deadline.sql
-- SHA: 860471a1a320493c821d504386a61dee2e5ba36d
create or replace function public.respond_amora_speed_date(p_session_id uuid,p_like boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_match_id uuid;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  select * into v_session from public.amora_speed_date_sessions
  where id=p_session_id for update;
  if not found or (v_session.participant_a<>v_user and v_session.participant_b<>v_user) then
    raise exception 'Speed date session not found.';
  end if;
  if v_session.status<>'awaiting_decision' then
    raise exception 'Finish your video date before choosing Like or Pass.';
  end if;
  if v_session.decision_expires_at is not null and v_session.decision_expires_at<=now() then
    raise exception 'The Speed Dating decision window has expired.';
  end if;
  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id=v_session.participant_a and b.blocked_user_id=v_session.participant_b)
       or (b.blocker_id=v_session.participant_b and b.blocked_user_id=v_session.participant_a)
  ) then
    raise exception 'This speed date is no longer available.';
  end if;

  if v_user=v_session.participant_a then
    update public.amora_speed_date_sessions
    set participant_a_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  else
    update public.amora_speed_date_sessions
    set participant_b_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  end if;

  if v_session.participant_a_liked is true and v_session.participant_b_liked is true then
    insert into public.matches(user_a,user_b)
    values (least(v_session.participant_a,v_session.participant_b),greatest(v_session.participant_a,v_session.participant_b))
    on conflict (user_a,user_b) do nothing;
    select m.id into v_match_id from public.matches m
    where m.user_a=least(v_session.participant_a,v_session.participant_b)
      and m.user_b=greatest(v_session.participant_a,v_session.participant_b)
    limit 1;
    insert into public.conversations(match_id) values (v_match_id)
    on conflict (match_id) do nothing;
    update public.amora_speed_date_sessions
    set status='matched',match_id=v_match_id,decision_expires_at=null
    where id=p_session_id;
    return jsonb_build_object('status','matched','match_id',v_match_id);
  end if;

  if not p_like then
    update public.amora_speed_date_sessions set status='passed' where id=p_session_id;
    return jsonb_build_object('status','passed');
  end if;

  return jsonb_build_object('status','awaiting_decision');
end;
$function$;


-- Include Priority Like usage in the member entitlement summary. This override
-- belongs after is_priority is added to profile_likes in this bundle.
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
  v_priority_limit integer;
  v_undo_limit integer;
  v_boost_limit integer;
  v_likes_used integer;
  v_super_used integer;
  v_priority_used integer;
  v_undo_used integer;
  v_has_undoable_pass boolean := false;
  v_boost_used integer;
  v_boost_until timestamptz;
  v_today date := (now() at time zone 'utc')::date;
  v_month date := date_trunc('month', now() at time zone 'utc')::date;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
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
  where l.from_user_id = v_user and l.is_priority = true
    and l.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select coalesce(u.used_count,0) into v_undo_used
  from public.member_entitlement_usage u
  where u.user_id = v_user and u.action = 'undo_pass' and u.period_start = v_today;
  v_undo_used := coalesce(v_undo_used,0);

  select exists (
    select 1 from public.profile_passes p
    where p.from_user_id = v_user
  ) into v_has_undoable_pass;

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
    'daily_undo_used', coalesce(v_undo_used,0),
    'has_undoable_pass', v_has_undoable_pass,
    'monthly_boost_limit', v_boost_limit,
    'monthly_boost_used', coalesce(v_boost_used,0),
    'boost_active_until', v_boost_until,
    'resets_at_utc', (date_trunc('day', now() at time zone 'utc') + interval '1 day') at time zone 'utc'
  );
end;
$function$;
revoke all on function public.get_amora_entitlement_status() from public, anon, service_role;
grant execute on function public.get_amora_entitlement_status() to authenticated;
