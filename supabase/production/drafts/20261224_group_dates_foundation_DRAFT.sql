-- Production-specific Group Dates foundation.
-- DRAFT ONLY. Do not apply to production until its preflight, isolated actor tests,
-- feature UI contract and explicit owner approval are complete.
-- This replaces the development-only Group Dating migration with strict RPC-only writes,
-- empty search_path SECURITY DEFINER routines, feature/maintenance checks and block-aware reads.

do $preflight$
begin
  if to_regclass('public.matches') is null
     or to_regclass('public.user_blocks') is null
     or to_regclass('public.profiles') is null then
    raise exception 'Group Dates requires production matches, user_blocks and profiles tables';
  end if;
  if to_regprocedure('public.are_users_blocked(uuid,uuid)') is null
     or to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null then
    raise exception 'Group Dates requires block, app-availability and feature-flag helpers';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='matches' and column_name='user_a')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='matches' and column_name='user_b')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='avatar_url')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='username')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='display_name') then
    raise exception 'Group Dates production table columns do not match the reviewed contract';
  end if;
  if to_regclass('public.amora_group_dates') is not null
     or to_regclass('public.amora_group_date_members') is not null
     or to_regprocedure('public.create_amora_group_date(text,text,timestamptz,text,uuid[])') is not null
     or to_regprocedure('public.respond_amora_group_date(uuid,text)') is not null
     or to_regprocedure('public.cancel_amora_group_date(uuid)') is not null
     or to_regprocedure('public.get_amora_group_date_roster(uuid)') is not null then
    raise exception 'A Group Dates object already exists; inspect and reconcile it before applying this draft';
  end if;
end;
$preflight$;

begin;

create table public.amora_group_dates (
  id uuid primary key default gen_random_uuid(),
  host_user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 2 and 80),
  venue text not null check (char_length(trim(venue)) between 2 and 160),
  starts_at timestamptz not null,
  description text not null default '' check (char_length(description) <= 500),
  status text not null default 'planned' check (status in ('planned','cancelled')),
  created_at timestamptz not null default now(),
  constraint amora_group_date_future check (starts_at > created_at)
);

create table public.amora_group_date_members (
  group_date_id uuid not null references public.amora_group_dates(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'invited' check (status in ('invited','accepted','declined')),
  responded_at timestamptz,
  created_at timestamptz not null default now(),
  primary key (group_date_id,user_id)
);

create index amora_group_date_members_user_idx
  on public.amora_group_date_members(user_id,created_at desc);
create index amora_group_dates_start_idx
  on public.amora_group_dates(starts_at);

alter table public.amora_group_dates enable row level security;
alter table public.amora_group_date_members enable row level security;
revoke all on public.amora_group_dates, public.amora_group_date_members from public, anon, authenticated;
grant select on public.amora_group_dates, public.amora_group_date_members to authenticated;

create policy "Group date participants can view unblocked group dates"
on public.amora_group_dates for select to authenticated
using (
  public.is_amora_app_available()
  and public.is_amora_feature_enabled('group_dates_enabled')
  and exists (
    select 1
    from public.amora_group_date_members m
    where m.group_date_id = amora_group_dates.id
      and m.user_id = (select auth.uid())
  )
  and not public.are_users_blocked((select auth.uid()), host_user_id)
);

create policy "Members can view their own group date memberships"
on public.amora_group_date_members for select to authenticated
using (
  user_id = (select auth.uid())
  and public.is_amora_app_available()
  and public.is_amora_feature_enabled('group_dates_enabled')
);

create or replace function public.create_amora_group_date(
  p_title text,
  p_venue text,
  p_starts_at timestamptz,
  p_description text,
  p_invitee_ids uuid[]
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_user uuid := (select auth.uid());
  v_date_id uuid;
  v_invitee uuid;
  v_unique_ids uuid[];
begin
  if v_user is null then
    raise exception 'Sign in to create a group date.' using errcode = '42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'Group Dates are temporarily unavailable.' using errcode = '55000';
  end if;
  if char_length(trim(coalesce(p_title,''))) not between 2 and 80 then
    raise exception 'Enter a date name between 2 and 80 characters.' using errcode = '22023';
  end if;
  if char_length(trim(coalesce(p_venue,''))) not between 2 and 160 then
    raise exception 'Enter a venue between 2 and 160 characters.' using errcode = '22023';
  end if;
  if p_starts_at is null or p_starts_at <= now() or p_starts_at > now() + interval '90 days' then
    raise exception 'Choose a date within the next 90 days.' using errcode = '22023';
  end if;
  if char_length(coalesce(p_description,'')) > 500 then
    raise exception 'Details must be 500 characters or fewer.' using errcode = '22023';
  end if;

  select array_agg(distinct x order by x)
    into v_unique_ids
  from unnest(coalesce(p_invitee_ids,'{}'::uuid[])) as x
  where x is not null and x <> v_user;

  if coalesce(cardinality(v_unique_ids),0) not between 1 and 5 then
    raise exception 'Invite between 1 and 5 matches.' using errcode = '22023';
  end if;

  foreach v_invitee in array v_unique_ids loop
    if not exists (
      select 1 from public.matches m
      where (m.user_a = v_user and m.user_b = v_invitee)
         or (m.user_b = v_user and m.user_a = v_invitee)
    ) then
      raise exception 'You can only invite people you have matched with.' using errcode = '42501';
    end if;
    if public.are_users_blocked(v_user,v_invitee) then
      raise exception 'A blocked member cannot be invited.' using errcode = '42501';
    end if;
  end loop;

  -- Do not place two members who have blocked one another in the same group.
  if exists (
    select 1
    from unnest(v_unique_ids) as invitee_a(user_id)
    join unnest(v_unique_ids) as invitee_b(user_id)
      on invitee_a.user_id < invitee_b.user_id
    join public.user_blocks b
      on (b.blocker_id=invitee_a.user_id and b.blocked_user_id=invitee_b.user_id)
      or (b.blocker_id=invitee_b.user_id and b.blocked_user_id=invitee_a.user_id)
  ) then
    raise exception 'Some selected matches cannot be invited together.' using errcode = '42501';
  end if;

  insert into public.amora_group_dates(host_user_id,title,venue,starts_at,description)
  values(v_user,trim(p_title),trim(p_venue),p_starts_at,trim(coalesce(p_description,'')))
  returning id into v_date_id;

  insert into public.amora_group_date_members(group_date_id,user_id,status)
  values(v_date_id,v_user,'accepted');
  insert into public.amora_group_date_members(group_date_id,user_id,status)
  select v_date_id,x,'invited' from unnest(v_unique_ids) as x;

  return v_date_id;
end;
$fn$;

create or replace function public.respond_amora_group_date(
  p_group_date_id uuid,
  p_response text
)
returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_user uuid := (select auth.uid());
  v_host uuid;
begin
  if v_user is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'Group Dates are temporarily unavailable.' using errcode = '55000';
  end if;
  if p_response is null or p_response not in ('accepted','declined') then
    raise exception 'Invalid invitation response.' using errcode = '22023';
  end if;

  select d.host_user_id into v_host
  from public.amora_group_dates d
  join public.amora_group_date_members m on m.group_date_id=d.id
  where d.id=p_group_date_id
    and m.user_id=v_user
    and m.status='invited'
    and d.status='planned'
    and d.starts_at>now()
  for update of d;

  if v_host is null then
    raise exception 'This invitation is no longer available.' using errcode = 'P0002';
  end if;
  if public.are_users_blocked(v_user,v_host) or exists (
    select 1
    from public.amora_group_date_members m
    where m.group_date_id=p_group_date_id
      and m.user_id<>v_user
      and public.are_users_blocked(v_user,m.user_id)
  ) then
    raise exception 'This invitation is no longer available.' using errcode = '42501';
  end if;

  update public.amora_group_date_members
  set status=p_response, responded_at=now()
  where group_date_id=p_group_date_id and user_id=v_user and status='invited';
  if not found then
    raise exception 'This invitation is no longer available.' using errcode = 'P0002';
  end if;
end;
$fn$;

create or replace function public.cancel_amora_group_date(p_group_date_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare v_user uuid := (select auth.uid());
begin
  if v_user is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'Group Dates are temporarily unavailable.' using errcode = '55000';
  end if;
  update public.amora_group_dates
  set status='cancelled'
  where id=p_group_date_id and host_user_id=v_user and status='planned' and starts_at>now();
  if not found then
    raise exception 'You cannot cancel this group date.' using errcode = '42501';
  end if;
end;
$fn$;

create or replace function public.get_amora_group_date_roster(p_group_date_id uuid)
returns table(user_id uuid,display_name text,username text,avatar_url text,status text)
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_user uuid := (select auth.uid());
  v_host uuid;
begin
  if v_user is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'Group Dates are temporarily unavailable.' using errcode = '55000';
  end if;

  select d.host_user_id into v_host
  from public.amora_group_dates d
  join public.amora_group_date_members m on m.group_date_id=d.id
  where d.id=p_group_date_id and m.user_id=v_user;
  if v_host is null or public.are_users_blocked(v_user,v_host) then
    raise exception 'You are not part of this group date.' using errcode = '42501';
  end if;

  return query
  select m.user_id,p.display_name,p.username,p.avatar_url,m.status
  from public.amora_group_date_members m
  left join public.profiles p on p.id=m.user_id
  where m.group_date_id=p_group_date_id
    and (
      m.user_id=v_user
      or not public.are_users_blocked(v_user,m.user_id)
    )
  order by case m.status when 'accepted' then 1 when 'invited' then 2 else 3 end,p.display_name;
end;
$fn$;

revoke all on function public.create_amora_group_date(text,text,timestamptz,text,uuid[]) from public,anon;
revoke all on function public.respond_amora_group_date(uuid,text) from public,anon;
revoke all on function public.cancel_amora_group_date(uuid) from public,anon;
revoke all on function public.get_amora_group_date_roster(uuid) from public,anon;
grant execute on function public.create_amora_group_date(text,text,timestamptz,text,uuid[]) to authenticated;
grant execute on function public.respond_amora_group_date(uuid,text) to authenticated;
grant execute on function public.cancel_amora_group_date(uuid) to authenticated;
grant execute on function public.get_amora_group_date_roster(uuid) to authenticated;

comment on table public.amora_group_dates is
  'Private matched-member group dates; reads are limited to unblocked participants and all writes use guarded RPCs.';
comment on table public.amora_group_date_members is
  'Group date participants and invitations; direct writes are prohibited.';

commit;
