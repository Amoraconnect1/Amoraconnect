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
