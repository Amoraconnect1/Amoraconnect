-- Production-specific Amora Events foundation.
-- DRAFT ONLY. Requires live profiles, block helper and app/feature gates.
-- Uses RPC-only writes, capacity locking, block-aware attendance and empty search paths.

do $preflight$
begin
  if to_regclass('public.profiles') is null
     or to_regclass('public.user_blocks') is null
     or to_regprocedure('public.are_users_blocked(uuid,uuid)') is null
     or to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null then
    raise exception 'Events requires profiles, block helper, app gate and feature-flag helper';
  end if;
  if to_regclass('public.amora_events') is not null
     or to_regclass('public.amora_event_rsvps') is not null
     or to_regprocedure('public.create_amora_event(text,text,text,timestamptz,text,integer)') is not null
     or to_regprocedure('public.rsvp_amora_event(uuid)') is not null
     or to_regprocedure('public.leave_amora_event(uuid)') is not null
     or to_regprocedure('public.cancel_amora_event(uuid)') is not null
     or to_regprocedure('public.get_amora_event_rsvp_counts(uuid[])') is not null then
    raise exception 'An Events object already exists; inspect and reconcile before applying this draft';
  end if;
end;
$preflight$;

begin;

create table public.amora_events (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  host_user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 3 and 80),
  category text not null check (category in (
    'Social & Coffee','Food & Dining','Outdoor & Adventure','Sports & Fitness',
    'Music & Entertainment','Arts & Culture','Learning & Networking','Other'
  )),
  venue text not null check (char_length(trim(venue)) between 3 and 180),
  starts_at timestamptz not null,
  description text not null check (char_length(trim(description)) between 5 and 600),
  capacity integer check (capacity is null or capacity between 2 and 200),
  status text not null default 'planned' check (status in ('planned','cancelled','completed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint amora_event_start_after_creation check (starts_at > created_at)
);

create table public.amora_event_rsvps (
  event_id uuid not null references public.amora_events(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'going' check (status in ('going','interested')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key(event_id,user_id)
);

create index amora_events_upcoming_idx on public.amora_events(status,starts_at);
create index amora_events_host_idx on public.amora_events(host_user_id,starts_at desc);
create index amora_event_rsvps_user_idx on public.amora_event_rsvps(user_id,created_at desc);
create index amora_event_rsvps_event_status_idx on public.amora_event_rsvps(event_id,status);

alter table public.amora_events enable row level security;
alter table public.amora_event_rsvps enable row level security;
revoke all on public.amora_events,public.amora_event_rsvps from public,anon,authenticated;
grant select on public.amora_events,public.amora_event_rsvps to authenticated;

create policy "Members view active unblocked events"
on public.amora_events for select to authenticated
using (
  public.is_amora_app_available()
  and public.is_amora_feature_enabled('events_enabled')
  and status='planned'
  and starts_at>now()
  and not public.are_users_blocked((select auth.uid()),host_user_id)
);

create policy "Members view their own event RSVPs"
on public.amora_event_rsvps for select to authenticated
using (
  user_id=(select auth.uid())
  and public.is_amora_app_available()
  and public.is_amora_feature_enabled('events_enabled')
);

create or replace function public.create_amora_event(
  p_title text,
  p_category text,
  p_venue text,
  p_starts_at timestamptz,
  p_description text,
  p_capacity integer default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_user uuid := (select auth.uid());
  v_event_id uuid;
begin
  if v_user is null then
    raise exception 'Sign in to host an event.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('events_enabled') then
    raise exception 'Events are temporarily unavailable.' using errcode='55000';
  end if;
  if char_length(trim(coalesce(p_title,''))) not between 3 and 80 then
    raise exception 'Event name must be 3–80 characters.' using errcode='22023';
  end if;
  if p_category is null or p_category not in (
    'Social & Coffee','Food & Dining','Outdoor & Adventure','Sports & Fitness',
    'Music & Entertainment','Arts & Culture','Learning & Networking','Other'
  ) then
    raise exception 'Choose a valid event category.' using errcode='22023';
  end if;
  if char_length(trim(coalesce(p_venue,''))) not between 3 and 180 then
    raise exception 'Enter a public venue or meeting point.' using errcode='22023';
  end if;
  if p_starts_at is null or p_starts_at<=now() or p_starts_at>now()+interval '365 days' then
    raise exception 'Choose an event date within the next year.' using errcode='22023';
  end if;
  if char_length(trim(coalesce(p_description,''))) not between 5 and 600 then
    raise exception 'Event details must be 5–600 characters.' using errcode='22023';
  end if;
  if p_capacity is not null and p_capacity not between 2 and 200 then
    raise exception 'Capacity must be between 2 and 200, or left blank.' using errcode='22023';
  end if;

  insert into public.amora_events(host_user_id,title,category,venue,starts_at,description,capacity)
  values(v_user,trim(p_title),p_category,trim(p_venue),p_starts_at,trim(p_description),p_capacity)
  returning id into v_event_id;

  insert into public.amora_event_rsvps(event_id,user_id,status)
  values(v_event_id,v_user,'going');
  return v_event_id;
end;
$fn$;

create or replace function public.rsvp_amora_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_user uuid := (select auth.uid());
  v_event public.amora_events%rowtype;
  v_existing text;
  v_going integer;
begin
  if v_user is null then
    raise exception 'Sign in first.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('events_enabled') then
    raise exception 'Events are temporarily unavailable.' using errcode='55000';
  end if;

  select * into v_event
  from public.amora_events
  where id=p_event_id
  for update;
  if not found or v_event.status<>'planned' or v_event.starts_at<=now() then
    raise exception 'This event is no longer available.' using errcode='P0002';
  end if;
  if public.are_users_blocked(v_user,v_event.host_user_id) then
    raise exception 'You cannot join this event.' using errcode='42501';
  end if;
  if exists (
    select 1 from public.amora_event_rsvps r
    where r.event_id=p_event_id
      and r.user_id<>v_user
      and public.are_users_blocked(v_user,r.user_id)
  ) then
    raise exception 'You cannot join an event with a member who blocked you or whom you blocked.' using errcode='42501';
  end if;

  select status into v_existing
  from public.amora_event_rsvps
  where event_id=p_event_id and user_id=v_user;
  if v_existing='going' then return; end if;

  select count(*)::integer into v_going
  from public.amora_event_rsvps
  where event_id=p_event_id and status='going';
  if v_event.capacity is not null and v_going>=v_event.capacity then
    raise exception 'This event is full.' using errcode='P0001';
  end if;

  insert into public.amora_event_rsvps(event_id,user_id,status)
  values(p_event_id,v_user,'going')
  on conflict(event_id,user_id) do update
  set status='going',updated_at=now();
end;
$fn$;

create or replace function public.leave_amora_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare v_user uuid := (select auth.uid());
begin
  if v_user is null then
    raise exception 'Sign in first.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('events_enabled') then
    raise exception 'Events are temporarily unavailable.' using errcode='55000';
  end if;
  if exists(select 1 from public.amora_events where id=p_event_id and host_user_id=v_user) then
    raise exception 'The event host cannot leave their own event. Cancel it instead.' using errcode='42501';
  end if;
  delete from public.amora_event_rsvps where event_id=p_event_id and user_id=v_user;
end;
$fn$;

create or replace function public.cancel_amora_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare v_user uuid := (select auth.uid());
begin
  if v_user is null then
    raise exception 'Sign in first.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('events_enabled') then
    raise exception 'Events are temporarily unavailable.' using errcode='55000';
  end if;
  update public.amora_events
  set status='cancelled',updated_at=now()
  where id=p_event_id and host_user_id=v_user and status='planned' and starts_at>now();
  if not found then
    raise exception 'You cannot cancel this event.' using errcode='42501';
  end if;
end;
$fn$;

create or replace function public.get_amora_event_rsvp_counts(p_event_ids uuid[])
returns table(event_id uuid,going_count bigint)
language plpgsql
stable
security definer
set search_path = ''
as $fn$
begin
  if (select auth.uid()) is null then
    raise exception 'Sign in first.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('events_enabled') then
    raise exception 'Events are temporarily unavailable.' using errcode='55000';
  end if;
  if coalesce(cardinality(p_event_ids),0)>100 then
    raise exception 'Request no more than 100 event counts.' using errcode='22023';
  end if;

  return query
  select r.event_id,count(*)::bigint
  from public.amora_event_rsvps r
  join public.amora_events e on e.id=r.event_id
  where r.status='going'
    and e.status='planned'
    and e.starts_at>now()
    and r.event_id=any(coalesce(p_event_ids,'{}'::uuid[]))
  group by r.event_id;
end;
$fn$;

revoke all on function public.create_amora_event(text,text,text,timestamptz,text,integer) from public,anon;
revoke all on function public.rsvp_amora_event(uuid) from public,anon;
revoke all on function public.leave_amora_event(uuid) from public,anon;
revoke all on function public.cancel_amora_event(uuid) from public,anon;
revoke all on function public.get_amora_event_rsvp_counts(uuid[]) from public,anon;
grant execute on function public.create_amora_event(text,text,text,timestamptz,text,integer) to authenticated;
grant execute on function public.rsvp_amora_event(uuid) to authenticated;
grant execute on function public.leave_amora_event(uuid) to authenticated;
grant execute on function public.cancel_amora_event(uuid) to authenticated;
grant execute on function public.get_amora_event_rsvp_counts(uuid[]) to authenticated;

comment on table public.amora_events is
  'Upcoming public Amora events; reads are feature-gated and hide hosts blocked with the viewer.';
comment on table public.amora_event_rsvps is
  'Event attendance; member reads are self-only and all writes use capacity-locked RPCs.';

commit;
