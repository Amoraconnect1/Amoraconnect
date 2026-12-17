-- AmoraConnect production compatibility candidate 02/07 — DRAFT, STAGING ONLY.
-- Source migrations 13–24 of the 80 post-baseline migrations, exact source order.
-- Core schema snapshot intentionally excluded; this is not approved for production.
-- SOURCE: supabase/migrations/20261214204455_moments_24_hour_stories.sql
-- SHA: 5da3e93b4c6a301fbc5c921f779cf9658ca5a17a
-- AmoraConnect Stories: each Moment expires 24 hours after creation.
-- Apply only to a separate development database before any production rollout.
begin;

alter table public.moments
  add column if not exists expires_at timestamptz;

update public.moments
set expires_at = created_at + interval '24 hours'
where expires_at is null;

-- Do not use now()+24h as a column default: imported rows with a supplied
-- historical created_at would receive a fresh 24-hour window from import time.
update public.moments
set expires_at = created_at + interval '24 hours'
where expires_at is null
   or expires_at <= created_at
   or expires_at > created_at + interval '24 hours';

alter table public.moments
  alter column expires_at drop default,
  alter column expires_at set not null;

create or replace function public.amora_set_moment_expiry()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if tg_op = 'INSERT' then
    if new.expires_at is null then
      new.expires_at := new.created_at + interval '24 hours';
    end if;
  elsif new.created_at is distinct from old.created_at
        and new.expires_at is not distinct from old.expires_at then
    new.expires_at := new.created_at + interval '24 hours';
  end if;
  return new;
end;
$function$;

revoke all on function public.amora_set_moment_expiry() from public, anon, authenticated, service_role;
drop trigger if exists moments_set_expiry on public.moments;
create trigger moments_set_expiry
before insert or update of created_at on public.moments
for each row execute function public.amora_set_moment_expiry();

alter table public.moments
  drop constraint if exists moments_expiry_after_creation;
alter table public.moments
  add constraint moments_expiry_after_creation
  check (expires_at > created_at and expires_at <= created_at + interval '24 hours');

drop policy if exists "Members can view approved moments or their own" on public.moments;
create policy "Members can view active approved moments or own active moments"
on public.moments for select to authenticated
using (
  expires_at > now()
  and (user_id = (select auth.uid()) or moderation_status = 'approved')
);

drop policy if exists "Members can view likes on visible moments" on public.moment_likes;
create policy "Members can view likes on active moments"
on public.moment_likes for select to authenticated
using (exists (
  select 1 from public.moments m
  where m.id = moment_likes.moment_id and m.expires_at > now()
));

drop policy if exists "Members can view approved comments or their own" on public.moment_comments;
create policy "Members can view comments on active approved moments or own pending"
on public.moment_comments for select to authenticated
using (
  (user_id = (select auth.uid()) and moderation_status = 'pending'
    and exists (select 1 from public.moments m where m.id = moment_comments.moment_id and m.moderation_status = 'approved' and m.expires_at > now()))
  or
  (moderation_status = 'approved' and exists (
    select 1 from public.moments m
    where m.id = moment_comments.moment_id
      and m.moderation_status = 'approved'
      and m.expires_at > now()
  ))
);

commit;


-- SOURCE: supabase/migrations/20261214204507_group_dating.sql
-- SHA: be296bdabd9a62ba52fd106dc330c1db49f2c2cf
-- AmoraConnect private Double Date and Group Dating invitations.
-- Apply only to a separate development database before any production rollout.
begin;

create table if not exists public.amora_group_dates (
  id uuid primary key default gen_random_uuid(),
  host_user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 2 and 80),
  venue text not null check (char_length(trim(venue)) between 2 and 160),
  starts_at timestamptz not null,
  description text not null default '' check (char_length(description) <= 500),
  status text not null default 'planned' check (status in ('planned','cancelled')),
  created_at timestamptz not null default now(),
  constraint group_date_future check (starts_at > created_at)
);

create table if not exists public.amora_group_date_members (
  group_date_id uuid not null references public.amora_group_dates(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'invited' check (status in ('invited','accepted','declined')),
  responded_at timestamptz,
  created_at timestamptz not null default now(),
  primary key (group_date_id,user_id)
);

create index if not exists amora_group_date_members_user_idx
  on public.amora_group_date_members(user_id,created_at desc);
create index if not exists amora_group_dates_start_idx
  on public.amora_group_dates(starts_at);

alter table public.amora_group_dates enable row level security;
alter table public.amora_group_date_members enable row level security;

drop policy if exists "Members can view group dates they belong to" on public.amora_group_dates;
create policy "Members can view group dates they belong to"
on public.amora_group_dates for select to authenticated
using (exists (
  select 1 from public.amora_group_date_members m
  where m.group_date_id = amora_group_dates.id and m.user_id = (select auth.uid())
));

drop policy if exists "Members can view their own group date membership" on public.amora_group_date_members;
create policy "Members can view their own group date membership"
on public.amora_group_date_members for select to authenticated
using (user_id = (select auth.uid()));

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
set search_path = public, auth
as $$
declare
  v_user uuid := auth.uid();
  v_date_id uuid;
  v_invitee uuid;
  v_unique_ids uuid[];
begin
  if v_user is null then raise exception 'Sign in to create a group date.'; end if;
  if char_length(trim(coalesce(p_title,''))) not between 2 and 80 then raise exception 'Enter a date name between 2 and 80 characters.'; end if;
  if char_length(trim(coalesce(p_venue,''))) not between 2 and 160 then raise exception 'Enter a venue between 2 and 160 characters.'; end if;
  if p_starts_at <= now() or p_starts_at > now() + interval '90 days' then raise exception 'Choose a date within the next 90 days.'; end if;
  if char_length(coalesce(p_description,'')) > 500 then raise exception 'Details must be 500 characters or fewer.'; end if;
  select array_agg(distinct x) into v_unique_ids from unnest(coalesce(p_invitee_ids,'{}'::uuid[])) x where x is not null and x <> v_user;
  if coalesce(cardinality(v_unique_ids),0) not between 1 and 5 then raise exception 'Invite between 1 and 5 matches.'; end if;

  foreach v_invitee in array v_unique_ids loop
    if not exists (
      select 1 from public.matches m
      where (m.user_a = v_user and m.user_b = v_invitee)
         or (m.user_b = v_user and m.user_a = v_invitee)
    ) then raise exception 'You can only invite people you have matched with.'; end if;
    if exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = v_user and b.blocked_user_id = v_invitee)
         or (b.blocker_id = v_invitee and b.blocked_user_id = v_user)
    ) then raise exception 'A blocked member cannot be invited.'; end if;
  end loop;

  insert into public.amora_group_dates(host_user_id,title,venue,starts_at,description)
  values(v_user,trim(p_title),trim(p_venue),p_starts_at,trim(coalesce(p_description,'')))
  returning id into v_date_id;

  insert into public.amora_group_date_members(group_date_id,user_id,status)
  values(v_date_id,v_user,'accepted');
  insert into public.amora_group_date_members(group_date_id,user_id,status)
  select v_date_id,x,'invited' from unnest(v_unique_ids) x;
  return v_date_id;
end;
$$;

create or replace function public.respond_amora_group_date(
  p_group_date_id uuid,
  p_response text
)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  if p_response not in ('accepted','declined') then raise exception 'Invalid invitation response.'; end if;
  update public.amora_group_date_members m
  set status = p_response, responded_at = now()
  from public.amora_group_dates d
  where m.group_date_id = d.id
    and m.group_date_id = p_group_date_id
    and m.user_id = v_user
    and m.status = 'invited'
    and d.status = 'planned'
    and d.starts_at > now();
  if not found then raise exception 'This invitation is no longer available.'; end if;
end;
$$;

create or replace function public.cancel_amora_group_date(p_group_date_id uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  update public.amora_group_dates
  set status = 'cancelled'
  where id = p_group_date_id and host_user_id = auth.uid() and status = 'planned' and starts_at > now();
  if not found then raise exception 'You cannot cancel this group date.'; end if;
end;
$$;


create or replace function public.get_amora_group_date_roster(p_group_date_id uuid)
returns table(user_id uuid, display_name text, username text, avatar_url text, status text)
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.amora_group_date_members m
    where m.group_date_id = p_group_date_id and m.user_id = auth.uid()
  ) then
    raise exception 'You are not part of this group date.';
  end if;
  return query
  select m.user_id, p.display_name, p.username, p.avatar_url, m.status
  from public.amora_group_date_members m
  left join public.profiles p on p.id = m.user_id
  where m.group_date_id = p_group_date_id
  order by case m.status when 'accepted' then 1 when 'invited' then 2 else 3 end, p.display_name;
end;
$$;

revoke all on function public.get_amora_group_date_roster(uuid) from public, anon;
grant execute on function public.get_amora_group_date_roster(uuid) to authenticated;

revoke all on function public.create_amora_group_date(text,text,timestamptz,text,uuid[]) from public, anon;
revoke all on function public.respond_amora_group_date(uuid,text) from public, anon;
revoke all on function public.cancel_amora_group_date(uuid) from public, anon;
grant execute on function public.create_amora_group_date(text,text,timestamptz,text,uuid[]) to authenticated;
grant execute on function public.respond_amora_group_date(uuid,text) to authenticated;
grant execute on function public.cancel_amora_group_date(uuid) to authenticated;

grant select on public.amora_group_dates, public.amora_group_date_members to authenticated;
commit;


-- SOURCE: supabase/migrations/20261214204514_interest_communities.sql
-- SHA: 93a1fae0870f7c95ef817a8180f142b8440f7ad4
-- AmoraConnect Interest Communities.
-- Apply only to a separate development database before any production rollout.
begin;

create table if not exists public.amora_communities (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 3 and 60),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  topic text not null check (topic in ('Music','Movies & Anime','Food & Cooking','Travel','Fitness & Wellness','Books & Learning','Gaming','Photography & Art','Faith & Values','Other')),
  description text not null check (char_length(trim(description)) between 10 and 300),
  created_by uuid references auth.users(id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.amora_community_members (
  community_id uuid not null references public.amora_communities(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key(community_id,user_id)
);
create table if not exists public.amora_community_posts (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.amora_communities(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists amora_communities_topic_idx on public.amora_communities(topic,is_active);
create index if not exists amora_community_members_user_idx on public.amora_community_members(user_id);
create index if not exists amora_community_posts_feed_idx on public.amora_community_posts(community_id,created_at desc);

alter table public.amora_communities enable row level security;
alter table public.amora_community_members enable row level security;
alter table public.amora_community_posts enable row level security;

drop policy if exists "Members can view active communities" on public.amora_communities;
create policy "Members can view active communities" on public.amora_communities
for select to authenticated using (is_active);
drop policy if exists "Members can view own community memberships" on public.amora_community_members;
create policy "Members can view own community memberships" on public.amora_community_members
for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "Community members can view posts" on public.amora_community_posts;
create policy "Community members can view posts" on public.amora_community_posts
for select to authenticated using (
  exists(select 1 from public.amora_community_members m where m.community_id = amora_community_posts.community_id and m.user_id = (select auth.uid()))
);

create or replace function public.create_amora_community(p_name text,p_topic text,p_description text)
returns uuid language plpgsql security definer set search_path=public,auth as $$
declare v_user uuid:=auth.uid(); v_id uuid; v_slug text; v_base text;
begin
  if v_user is null then raise exception 'Sign in to create a community.'; end if;
  if char_length(trim(coalesce(p_name,''))) not between 3 and 60 then raise exception 'Community name must be 3–60 characters.'; end if;
  if char_length(trim(coalesce(p_description,''))) not between 10 and 300 then raise exception 'Description must be 10–300 characters.'; end if;
  if p_topic not in ('Music','Movies & Anime','Food & Cooking','Travel','Fitness & Wellness','Books & Learning','Gaming','Photography & Art','Faith & Values','Other') then raise exception 'Choose a valid community topic.'; end if;
  v_base:=trim(both '-' from regexp_replace(lower(trim(p_name)),'[^a-z0-9]+','-','g'));
  if char_length(v_base)<2 then raise exception 'Choose a community name with letters or numbers.'; end if;
  v_slug:=left(v_base,48)||'-'||substr(replace(gen_random_uuid()::text,'-',''),1,8);
  insert into public.amora_communities(name,slug,topic,description,created_by)
  values(trim(p_name),v_slug,p_topic,trim(p_description),v_user) returning id into v_id;
  insert into public.amora_community_members(community_id,user_id) values(v_id,v_user);
  return v_id;
end; $$;

create or replace function public.join_amora_community(p_community_id uuid)
returns void language plpgsql security definer set search_path=public,auth as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  if not exists(select 1 from public.amora_communities where id=p_community_id and is_active) then raise exception 'This community is not available.'; end if;
  insert into public.amora_community_members(community_id,user_id) values(p_community_id,auth.uid()) on conflict do nothing;
end; $$;

create or replace function public.leave_amora_community(p_community_id uuid)
returns void language plpgsql security definer set search_path=public,auth as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  delete from public.amora_community_members where community_id=p_community_id and user_id=auth.uid();
end; $$;

create or replace function public.create_amora_community_post(p_community_id uuid,p_body text)
returns uuid language plpgsql security definer set search_path=public,auth as $$
declare v_id uuid;
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  if char_length(trim(coalesce(p_body,''))) not between 1 and 1000 then raise exception 'Post must be 1–1000 characters.'; end if;
  if not exists(select 1 from public.amora_community_members where community_id=p_community_id and user_id=auth.uid()) then raise exception 'Join this community before posting.'; end if;
  insert into public.amora_community_posts(community_id,user_id,body) values(p_community_id,auth.uid(),trim(p_body)) returning id into v_id;
  return v_id;
end; $$;

create or replace function public.get_amora_community_member_counts(p_community_ids uuid[])
returns table(community_id uuid,member_count bigint)
language sql stable security definer set search_path=public,auth as $$
  select m.community_id,count(*) from public.amora_community_members m
  join public.amora_communities c on c.id=m.community_id and c.is_active
  where auth.uid() is not null and m.community_id=any(coalesce(p_community_ids,'{}'::uuid[]))
  group by m.community_id;
$$;

revoke all on function public.create_amora_community(text,text,text) from public,anon;
revoke all on function public.join_amora_community(uuid) from public,anon;
revoke all on function public.leave_amora_community(uuid) from public,anon;
revoke all on function public.create_amora_community_post(uuid,text) from public,anon;
revoke all on function public.get_amora_community_member_counts(uuid[]) from public,anon;
grant execute on function public.create_amora_community(text,text,text) to authenticated;
grant execute on function public.join_amora_community(uuid) to authenticated;
grant execute on function public.leave_amora_community(uuid) to authenticated;
grant execute on function public.create_amora_community_post(uuid,text) to authenticated;
grant execute on function public.get_amora_community_member_counts(uuid[]) to authenticated;
grant select on public.amora_communities,public.amora_community_members,public.amora_community_posts to authenticated;

insert into public.amora_communities(name,slug,topic,description,created_by) values
('Anime & Movie Fans','anime-movie-fans','Movies & Anime','Share favourite anime, films, characters and recommendations.',null),
('Music Lovers','music-lovers','Music','Discover songs, artists, playlists and music from around the world.',null),
('Travel & Adventure','travel-adventure','Travel','Share destinations, travel dreams and memorable adventures.',null),
('Foodies Corner','foodies-corner','Food & Cooking','Talk recipes, restaurants, favourite meals and food culture.',null),
('Fitness & Healthy Living','fitness-healthy-living','Fitness & Wellness','Encourage each other with movement, wellbeing and healthy habits.',null),
('Gaming Lounge','gaming-lounge','Gaming','Meet gamers, discuss games and share gaming experiences.',null),
('Books & Big Ideas','books-big-ideas','Books & Learning','Share books, learning goals and interesting ideas.',null),
('Art & Photography','art-photography','Photography & Art','Celebrate creativity, photography, design and visual art.',null)
on conflict(slug) do nothing;

commit;


-- SOURCE: supabase/migrations/20261214204519_events_group_meetups.sql
-- SHA: 5b1d27c5cc94bffc571c042441e33fcc6c96b4c1
-- AmoraConnect public Events & Group Meetups.
-- Apply to a separate development database first. This migration is not applied to production.
begin;

create table if not exists public.amora_events (
  id uuid primary key default gen_random_uuid(),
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

create table if not exists public.amora_event_rsvps (
  event_id uuid not null references public.amora_events(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'going' check (status in ('going','interested')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key(event_id,user_id)
);

create index if not exists amora_events_upcoming_idx
  on public.amora_events(status,starts_at);
create index if not exists amora_events_host_idx
  on public.amora_events(host_user_id,starts_at desc);
create index if not exists amora_event_rsvps_user_idx
  on public.amora_event_rsvps(user_id,created_at desc);
create index if not exists amora_event_rsvps_event_status_idx
  on public.amora_event_rsvps(event_id,status);

alter table public.amora_events enable row level security;
alter table public.amora_event_rsvps enable row level security;

drop policy if exists "Authenticated members can view upcoming events" on public.amora_events;
create policy "Authenticated members can view upcoming events"
on public.amora_events for select to authenticated
using (status = 'planned' and starts_at > now());

drop policy if exists "Members can view their own event RSVPs" on public.amora_event_rsvps;
create policy "Members can view their own event RSVPs"
on public.amora_event_rsvps for select to authenticated
using (user_id = (select auth.uid()));

-- All writes go through checked RPCs; clients receive no direct table write privileges.
revoke insert, update, delete on public.amora_events from anon, authenticated;
revoke insert, update, delete on public.amora_event_rsvps from anon, authenticated;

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
set search_path = public, auth
as $$
declare
  v_user uuid := auth.uid();
  v_event_id uuid;
begin
  if v_user is null then raise exception 'Sign in to host an event.'; end if;
  if char_length(trim(coalesce(p_title,''))) not between 3 and 80 then
    raise exception 'Event name must be 3–80 characters.';
  end if;
  if p_category not in ('Social & Coffee','Food & Dining','Outdoor & Adventure','Sports & Fitness','Music & Entertainment','Arts & Culture','Learning & Networking','Other') then
    raise exception 'Choose a valid event category.';
  end if;
  if char_length(trim(coalesce(p_venue,''))) not between 3 and 180 then
    raise exception 'Enter a public venue or meeting point.';
  end if;
  if p_starts_at is null or p_starts_at <= now() or p_starts_at > now() + interval '365 days' then
    raise exception 'Choose an event date within the next year.';
  end if;
  if char_length(trim(coalesce(p_description,''))) not between 5 and 600 then
    raise exception 'Event details must be 5–600 characters.';
  end if;
  if p_capacity is not null and p_capacity not between 2 and 200 then
    raise exception 'Capacity must be between 2 and 200, or left blank.';
  end if;

  insert into public.amora_events(host_user_id,title,category,venue,starts_at,description,capacity)
  values(v_user,trim(p_title),p_category,trim(p_venue),p_starts_at,trim(p_description),p_capacity)
  returning id into v_event_id;

  -- The host occupies one attendee place automatically.
  insert into public.amora_event_rsvps(event_id,user_id,status)
  values(v_event_id,v_user,'going');
  return v_event_id;
end;
$$;

create or replace function public.rsvp_amora_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user uuid := auth.uid();
  v_event public.amora_events%rowtype;
  v_blocked boolean;
  v_existing text;
  v_going integer;
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  select * into v_event from public.amora_events
  where id = p_event_id for update;
  if not found or v_event.status <> 'planned' or v_event.starts_at <= now() then
    raise exception 'This event is no longer available.';
  end if;

  if v_event.host_user_id <> v_user then
    select exists(
      select 1 from public.user_blocks b
      where (b.blocker_id = v_user and b.blocked_user_id = v_event.host_user_id)
         or (b.blocker_id = v_event.host_user_id and b.blocked_user_id = v_user)
    ) into v_blocked;
    if v_blocked then raise exception 'You cannot join this event.'; end if;
  end if;

  select status into v_existing from public.amora_event_rsvps
  where event_id = p_event_id and user_id = v_user;
  if v_existing = 'going' then return; end if;

  select count(*)::integer into v_going from public.amora_event_rsvps
  where event_id = p_event_id and status = 'going';
  if v_event.capacity is not null and v_going >= v_event.capacity then
    raise exception 'This event is full.';
  end if;

  insert into public.amora_event_rsvps(event_id,user_id,status)
  values(p_event_id,v_user,'going')
  on conflict(event_id,user_id) do update
    set status = 'going', updated_at = now();
end;
$$;

create or replace function public.leave_amora_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  if exists(select 1 from public.amora_events where id=p_event_id and host_user_id=v_user) then
    raise exception 'The event host cannot leave their own event. Cancel it instead.';
  end if;
  delete from public.amora_event_rsvps
  where event_id=p_event_id and user_id=v_user;
end;
$$;

create or replace function public.cancel_amora_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  update public.amora_events
  set status='cancelled',updated_at=now()
  where id=p_event_id and host_user_id=auth.uid()
    and status='planned' and starts_at>now();
  if not found then raise exception 'You cannot cancel this event.'; end if;
end;
$$;

create or replace function public.get_amora_event_rsvp_counts(p_event_ids uuid[])
returns table(event_id uuid,going_count bigint)
language sql
stable
security definer
set search_path = public, auth
as $$
  select r.event_id,count(*)::bigint
  from public.amora_event_rsvps r
  join public.amora_events e on e.id=r.event_id
  where auth.uid() is not null
    and r.status='going'
    and e.status='planned'
    and e.starts_at>now()
    and r.event_id = any(coalesce(p_event_ids,'{}'::uuid[]))
  group by r.event_id;
$$;

revoke all on function public.create_amora_event(text,text,text,timestamptz,text,integer) from public, anon;
revoke all on function public.rsvp_amora_event(uuid) from public, anon;
revoke all on function public.leave_amora_event(uuid) from public, anon;
revoke all on function public.cancel_amora_event(uuid) from public, anon;
revoke all on function public.get_amora_event_rsvp_counts(uuid[]) from public, anon;
grant execute on function public.create_amora_event(text,text,text,timestamptz,text,integer) to authenticated;
grant execute on function public.rsvp_amora_event(uuid) to authenticated;
grant execute on function public.leave_amora_event(uuid) to authenticated;
grant execute on function public.cancel_amora_event(uuid) to authenticated;
grant execute on function public.get_amora_event_rsvp_counts(uuid[]) to authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204526_music_discovery.sql
-- SHA: 2c48b837fd600298b15112c5ca1a788d05eaa61f
-- Amora music sharing and discovery.
-- Apply to a separate development database first; not applied to production.
begin;
create table if not exists public.amora_music_shares(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 title text not null check(char_length(trim(title)) between 1 and 100),
 artist text not null check(char_length(trim(artist)) between 1 and 100),
 music_url text check(music_url is null or (char_length(music_url)<=500 and music_url like 'https://%')),
 note text check(note is null or char_length(note)<=240),
 created_at timestamptz not null default now()
);
create index if not exists amora_music_shares_recent_idx on public.amora_music_shares(created_at desc);
alter table public.amora_music_shares enable row level security;
revoke all on public.amora_music_shares from anon,authenticated;
grant select on public.amora_music_shares to authenticated;
drop policy if exists "Members view music shares" on public.amora_music_shares;
create policy "Members view music shares" on public.amora_music_shares for select to authenticated
using(exists(select 1 from public.profiles p where p.id=user_id and p.is_discoverable=true and p.visibility in ('public','members')));
create or replace function public.create_amora_music_share(p_title text,p_artist text,p_music_url text default null,p_note text default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid;
begin
 if (select auth.uid()) is null then raise exception 'Sign in to share music.'; end if;
 if char_length(trim(coalesce(p_title,''))) not between 1 and 100 then raise exception 'Song title must be 1–100 characters.'; end if;
 if char_length(trim(coalesce(p_artist,''))) not between 1 and 100 then raise exception 'Artist name must be 1–100 characters.'; end if;
 if p_music_url is not null and (char_length(p_music_url)>500 or p_music_url !~ '^https://') then raise exception 'Use a valid HTTPS music link.'; end if;
 if p_note is not null and char_length(p_note)>240 then raise exception 'Your note is too long.'; end if;
 insert into public.amora_music_shares(user_id,title,artist,music_url,note)
 values((select auth.uid()),trim(p_title),trim(p_artist),nullif(trim(p_music_url),''),nullif(trim(p_note),'')) returning id into v_id;
 return v_id;
end;$$;
create or replace function public.delete_amora_music_share(p_share_id uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
 delete from public.amora_music_shares where id=p_share_id and user_id=(select auth.uid());
 if not found then raise exception 'Song share not found.'; end if;
end;$$;
revoke all on function public.create_amora_music_share(text,text,text,text) from public,anon;
revoke all on function public.delete_amora_music_share(uuid) from public,anon;
grant execute on function public.create_amora_music_share(text,text,text,text) to authenticated;
grant execute on function public.delete_amora_music_share(uuid) to authenticated;
commit;


-- SOURCE: supabase/migrations/20261214204600_membership_entitlements.sql
-- SHA: 5bc090f20844d7ae3a10c1a2399ca34bbc85dd58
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
revoke all on function public.enforce_profile_skin_membership() from public, anon, authenticated, service_role;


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


-- The deleted-account payment path records provider-confirmed charges as
-- captured_unapplied. Expand the production status allowlist in this bundle so
-- the RPC and webhook can use that state without depending on a later group bundle.
alter table public.membership_payments
  drop constraint if exists membership_payments_status_check;
alter table public.membership_payments
  add constraint membership_payments_status_check
  check (status in ('pending','successful','failed','refunded','captured_unapplied'));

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
  if v_payment.status in ('successful','captured_unapplied') then return false; end if;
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

  -- Account deletion may null the owner link while a provider callback is delayed.
  -- Record the verified charge as captured but unapplied; never create an entitlement
  -- or subscription for an account that no longer exists. The Group 5 payment
  -- safeguards migration must install the captured_unapplied status allowlist first.
  if v_payment.user_id is null then
    update public.membership_payments
       set status = 'captured_unapplied',
           paid_at = v_paid_at
     where id = v_payment.id
       and status = 'pending'
       and user_id is null;

    if not found then
      raise exception 'Deleted-account payment was already reconciled';
    end if;
    return true;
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


-- SOURCE: supabase/migrations/20261214204606_account_deletion_audit.sql
-- SHA: 726f351f573d448a3c3e9381382cdafde39b2c70
-- Preserve payment audit references when a member deletes their Amora account.
-- Personal account linkage is removed; transaction reference, amount, provider and status remain.

alter table public.membership_payments
  alter column user_id drop not null;

alter table public.membership_payments
  drop constraint if exists membership_payments_user_id_fkey;

alter table public.membership_payments
  add constraint membership_payments_user_id_fkey
  foreign key (user_id)
  references auth.users(id)
  on delete set null;

comment on column public.membership_payments.user_id is
  'Nullable so payment audit rows can be retained without identifying a deleted member.';

-- This narrowly scoped RPC exposes only storage object paths owned by the requested user.
-- It is executable only by the service_role key used inside trusted server-side functions.
create or replace function public.amora_list_owned_storage_objects(p_user_id uuid)
returns table(bucket_id text, name text)
language plpgsql
security definer
set search_path = pg_catalog, storage, public
as $$
begin
  if current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'forbidden';
  end if;

  return query
    select o.bucket_id, o.name
    from storage.objects as o
    where o.owner_id = p_user_id::text
       or o.owner = p_user_id
    order by o.bucket_id, o.name;
end;
$$;

revoke all on function public.amora_list_owned_storage_objects(uuid) from public;
revoke all on function public.amora_list_owned_storage_objects(uuid) from anon, authenticated;
grant execute on function public.amora_list_owned_storage_objects(uuid) to service_role;


-- SOURCE: supabase/migrations/20261214204615_notification_preferences.sql
-- SHA: bc26c5c09f1dc64b4d81e736fc2aab47b4520675
-- Member-controlled notification preferences.
-- Staged for prelaunch only; do not apply to production until the full migration set is tested.

create table if not exists public.member_notification_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  likes_matches boolean not null default true,
  messages boolean not null default true,
  moments boolean not null default true,
  community_activity boolean not null default true,
  music_discovery boolean not null default true,
  product_updates boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.member_notification_preferences enable row level security;

drop policy if exists "Members read their own notification preferences"
  on public.member_notification_preferences;
create policy "Members read their own notification preferences"
  on public.member_notification_preferences
  for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Members create their own notification preferences"
  on public.member_notification_preferences;
create policy "Members create their own notification preferences"
  on public.member_notification_preferences
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Members update their own notification preferences"
  on public.member_notification_preferences;
create policy "Members update their own notification preferences"
  on public.member_notification_preferences
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on public.member_notification_preferences from public, anon;
grant select, insert, update on public.member_notification_preferences to authenticated;

-- Only the match notification event currently exists in the database schema.
-- Unknown/future notification types remain allowed until their event source is
-- explicitly wired to the matching preference category.
create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_type = 'new_match' then coalesce(
      (select pref.likes_matches
       from public.member_notification_preferences as pref
       where pref.user_id = p_user_id),
      true
    )
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text) from public;
revoke all on function private.amora_notification_allowed(uuid, text) from anon, authenticated;

-- Respect each member's likes/matches setting at the moment a match is created.
create or replace function private.create_match_notifications()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.notifications (user_id, type, title, body, match_id)
  select
    recipient.user_id,
    'new_match',
    'It’s a match!',
    'You and another member liked each other. You can now start a conversation.',
    new.id
  from (values (new.user_a), (new.user_b)) as recipient(user_id)
  where private.amora_notification_allowed(recipient.user_id, 'new_match')
  on conflict (user_id, match_id, type) do nothing;

  return new;
end;
$function$;

comment on table public.member_notification_preferences is
  'Per-member notification category choices. Essential account, security and billing notices are not user-disableable.';


-- SOURCE: supabase/migrations/20261214204621_notification_event_triggers.sql
-- SHA: 4394152b16f5db5b473e3fcadcb72d970cb9d2f6
-- Connect real-time database events to member notification preferences.
-- Staged for the Amora pre-launch branch only. Apply only after the full
-- migration set has been reviewed and tested in a separate development project.

begin;

-- The preference helper is private and intentionally not callable by clients.
create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_type in ('new_match') then coalesce(
      (select pref.likes_matches
       from public.member_notification_preferences as pref
       where pref.user_id = p_user_id),
      true
    )
    when p_type = 'new_message' then coalesce(
      (select pref.messages
       from public.member_notification_preferences as pref
       where pref.user_id = p_user_id),
      true
    )
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text) from public, anon, authenticated;

-- A mutual match creates one inbox notification for each member, unless
-- that member has disabled likes/matches notifications.
create or replace function private.create_match_notifications()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.notifications (user_id, type, title, body, match_id)
  select recipient.user_id,
    'new_match',
    'It’s a match!',
    'You and another member liked each other. You can now start a conversation.',
    new.id
  from (values (new.user_a), (new.user_b)) as recipient(user_id)
  where private.amora_notification_allowed(recipient.user_id, 'new_match')
  on conflict (user_id, match_id, type) do nothing;

  return new;
end;
$function$;

drop trigger if exists amora_match_notification_after_insert on public.matches;
create trigger amora_match_notification_after_insert
after insert on public.matches
for each row execute function private.create_match_notifications();

-- A new message notifies only the other participant. Message text and media
-- paths are deliberately excluded from notification payloads for privacy.
create or replace function private.create_message_notification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_match_id uuid;
  v_recipient uuid;
begin
  select c.match_id,
    case
      when m.user_a = new.sender_id then m.user_b
      when m.user_b = new.sender_id then m.user_a
      else null
    end
  into v_match_id, v_recipient
  from public.conversations as c
  join public.matches as m on m.id = c.match_id
  where c.id = new.conversation_id;

  if v_recipient is null or v_match_id is null then
    return new;
  end if;

  if not private.amora_notification_allowed(v_recipient, 'new_message') then
    return new;
  end if;

  insert into public.notifications (user_id, type, title, body, match_id)
  values (
    v_recipient,
    'new_message',
    'New message',
    'You have a new message. Open Amora to read it.',
    v_match_id
  )
  on conflict (user_id, match_id, type) do update
    set title = excluded.title,
        body = excluded.body,
        created_at = now(),
        read_at = null;

  return new;
end;
$function$;

drop trigger if exists amora_message_notification_after_insert on public.messages;
create trigger amora_message_notification_after_insert
after insert on public.messages
for each row execute function private.create_message_notification();

revoke all on function private.create_match_notifications() from public, anon, authenticated;
revoke all on function private.create_message_notification() from public, anon, authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204625_moment_notification_events.sql
-- SHA: 34b5b2753e1d0da41f46b6024b594b9eafe6ee1b
-- Moment likes and approved comments create private inbox notifications.
-- Staged on amora-prelaunch only. Test against a separate development database
-- before applying the complete migration set anywhere else.

begin;

-- Production currently requires every notification to reference a match and
-- restricts type to 'new_match'. Social-event notifications intentionally use
-- their own nullable event FK, so make the match link optional and expand the
-- type allowlist before installing any of those event producers.
alter table public.notifications
  alter column match_id drop not null;

alter table public.notifications
  drop constraint if exists notifications_type_check;
alter table public.notifications
  add constraint notifications_type_check
  check (type in (
    'new_match',
    'new_message',
    'moment_like',
    'moment_comment',
    'community_post',
    'event_rsvp',
    'event_cancelled',
    'music_share'
  ));

alter table public.notifications
  add column if not exists moment_id uuid references public.moments(id) on delete set null;

create unique index if not exists notifications_user_moment_type_uidx
  on public.notifications(user_id, moment_id, type)
  where moment_id is not null;

create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_type = 'new_match' then coalesce(
      (select pref.likes_matches from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type = 'new_message' then coalesce(
      (select pref.messages from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type in ('moment_like','moment_comment') then coalesce(
      (select pref.moments from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text)
  from public, anon, authenticated;

create or replace function private.notify_amora_moment_like()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_owner uuid;
begin
  select m.user_id into v_owner
  from public.moments m
  where m.id = new.moment_id
    and m.expires_at > now()
    and m.moderation_status = 'approved';

  if v_owner is null or v_owner = new.user_id then
    return new;
  end if;

  if not private.amora_notification_allowed(v_owner, 'moment_like') then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,moment_id)
  values(v_owner,'moment_like','Someone liked your Moment',
    'A member liked one of your Moments.',new.moment_id)
  on conflict (user_id,moment_id,type) where moment_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

create or replace function private.notify_amora_moment_comment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_owner uuid;
begin
  if new.moderation_status <> 'approved' then
    return new;
  end if;

  select m.user_id into v_owner
  from public.moments m
  where m.id = new.moment_id
    and m.expires_at > now()
    and m.moderation_status = 'approved';

  if v_owner is null or v_owner = new.user_id then
    return new;
  end if;

  if not private.amora_notification_allowed(v_owner, 'moment_comment') then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,moment_id)
  values(v_owner,'moment_comment','New comment on your Moment',
    'A member commented on one of your Moments.',new.moment_id)
  on conflict (user_id,moment_id,type) where moment_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_moment_like_notification_after_insert on public.moment_likes;
create trigger amora_moment_like_notification_after_insert
after insert on public.moment_likes
for each row execute function private.notify_amora_moment_like();

drop trigger if exists amora_moment_comment_notification_after_approval on public.moment_comments;
create trigger amora_moment_comment_notification_after_approval
after insert or update on public.moment_comments
for each row
when (new.moderation_status = 'approved')
execute function private.notify_amora_moment_comment();

revoke all on function private.notify_amora_moment_like() from public, anon, authenticated;
revoke all on function private.notify_amora_moment_comment() from public, anon, authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204631_community_event_notification_events.sql
-- SHA: 045c00f0ce0bf6f7182752671b27113a42fbdebe
-- Community and event activity notifications.
-- Staged on amora-prelaunch only. Validate against a separate development
-- database after the full migration chain is reviewed; never apply to production
-- as part of this pre-launch build.

begin;

alter table public.notifications
  add column if not exists community_id uuid references public.amora_communities(id) on delete set null,
  add column if not exists event_id uuid references public.amora_events(id) on delete set null;

create unique index if not exists notifications_user_community_type_uidx
  on public.notifications(user_id, community_id, type)
  where community_id is not null;

create unique index if not exists notifications_user_event_type_uidx
  on public.notifications(user_id, event_id, type)
  where event_id is not null;

-- Extend the private preference gate without changing existing match,
-- message, or Moment behavior.
create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_type = 'new_match' then coalesce(
      (select pref.likes_matches from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type = 'new_message' then coalesce(
      (select pref.messages from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type in ('moment_like','moment_comment') then coalesce(
      (select pref.moments from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type in ('community_post','event_rsvp','event_cancelled') then coalesce(
      (select pref.community_activity from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text)
  from public, anon, authenticated;

-- Notify current members when someone posts in a community. The post body is
-- not copied into the notification, and the author never receives their own.
create or replace function private.notify_amora_community_post()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.notifications(user_id,type,title,body,community_id)
  select cm.user_id,
    'community_post',
    'New community activity',
    'A member shared a new post in a community you joined.',
    new.community_id
  from public.amora_community_members cm
  join public.amora_communities community
    on community.id = cm.community_id and community.is_active
  where cm.community_id = new.community_id
    and cm.user_id <> new.user_id
    and private.amora_notification_allowed(cm.user_id, 'community_post')
  on conflict (user_id,community_id,type) where community_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_community_post_notification_after_insert
  on public.amora_community_posts;
create trigger amora_community_post_notification_after_insert
after insert on public.amora_community_posts
for each row execute function private.notify_amora_community_post();

-- Notify an event host when another member confirms attendance.
create or replace function private.notify_amora_event_rsvp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_host uuid;
  v_title text;
begin
  if new.status <> 'going' then
    return new;
  end if;

  select ev.host_user_id, ev.title
  into v_host, v_title
  from public.amora_events ev
  where ev.id = new.event_id
    and ev.status = 'planned'
    and ev.starts_at > now();

  if v_host is null or v_host = new.user_id then
    return new;
  end if;

  if not private.amora_notification_allowed(v_host, 'event_rsvp') then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,event_id)
  values(v_host,'event_rsvp','Someone joined your event',
    'A member is going to "' || left(v_title, 70) || '".',new.event_id)
  on conflict (user_id,event_id,type) where event_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_event_rsvp_notification_after_change
  on public.amora_event_rsvps;
create trigger amora_event_rsvp_notification_after_change
after insert or update on public.amora_event_rsvps
for each row execute function private.notify_amora_event_rsvp();

-- Notify attendees when the host cancels a planned event.
create or replace function private.notify_amora_event_cancelled()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if old.status = 'cancelled' or new.status <> 'cancelled' then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,event_id)
  select rsvp.user_id,
    'event_cancelled',
    'An event was cancelled',
    'The host cancelled "' || left(new.title, 70) || '".',
    new.id
  from public.amora_event_rsvps rsvp
  where rsvp.event_id = new.id
    and rsvp.user_id <> new.host_user_id
    and private.amora_notification_allowed(rsvp.user_id, 'event_cancelled')
  on conflict (user_id,event_id,type) where event_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_event_cancelled_notification_after_update
  on public.amora_events;
create trigger amora_event_cancelled_notification_after_update
after update of status on public.amora_events
for each row execute function private.notify_amora_event_cancelled();

revoke all on function private.notify_amora_community_post() from public, anon, authenticated;
revoke all on function private.notify_amora_event_rsvp() from public, anon, authenticated;
revoke all on function private.notify_amora_event_cancelled() from public, anon, authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204637_music_discovery_notification_events.sql
-- SHA: 4ab58c36a28c7ede1ee046e77f5229ae8b5896cd
-- Notify existing matches when a member shares music for discovery.
-- Staged on amora-prelaunch only. Validate in a separate development
-- database after the complete migration chain is available.

begin;

alter table public.notifications
  add column if not exists music_share_id uuid
    references public.amora_music_shares(id) on delete set null;

create unique index if not exists notifications_user_music_share_type_uidx
  on public.notifications(user_id, music_share_id, type)
  where music_share_id is not null;

-- Require each notification to reference exactly the event family represented
-- by its type. This prevents malformed rows with a null or unrelated parent.
alter table public.notifications
  drop constraint if exists notifications_event_reference_check;
alter table public.notifications
  add constraint notifications_event_reference_check
  check (
    (type in ('new_match','new_message')
      and match_id is not null
      and moment_id is null and community_id is null
      and event_id is null and music_share_id is null)
    or
    (type in ('moment_like','moment_comment')
      and match_id is null and moment_id is not null
      and community_id is null and event_id is null and music_share_id is null)
    or
    (type = 'community_post'
      and match_id is null and moment_id is null and community_id is not null
      and event_id is null and music_share_id is null)
    or
    (type in ('event_rsvp','event_cancelled')
      and match_id is null and moment_id is null and community_id is null
      and event_id is not null and music_share_id is null)
    or
    (type = 'music_share'
      and match_id is null and moment_id is null and community_id is null
      and event_id is null and music_share_id is not null)
  );

-- Preserve every existing notification preference gate and add the
-- dedicated Music Discovery preference.
create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_type = 'new_match' then coalesce(
      (select pref.likes_matches from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type = 'new_message' then coalesce(
      (select pref.messages from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type in ('moment_like','moment_comment') then coalesce(
      (select pref.moments from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type in ('community_post','event_rsvp','event_cancelled') then coalesce(
      (select pref.community_activity from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type = 'music_share' then coalesce(
      (select pref.music_discovery from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text)
  from public, anon, authenticated;

-- Music shares are visible only from discoverable profiles. Notify only
-- existing mutual matches (not every member), and suppress either-direction
-- blocks. No private note or external music URL is copied to the inbox.
create or replace function private.notify_amora_music_share()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if not exists (
    select 1
    from public.profiles profile
    where profile.id = new.user_id
      and profile.is_discoverable = true
      and profile.visibility in ('public','members')
  ) then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,music_share_id)
  select
    case when mt.user_a = new.user_id then mt.user_b else mt.user_a end,
    'music_share',
    'New music from your match',
    'Your match shared "' || left(new.title, 80) || '" by ' || left(new.artist, 80) || '.',
    new.id
  from public.matches mt
  where (mt.user_a = new.user_id or mt.user_b = new.user_id)
    and private.amora_notification_allowed(
      case when mt.user_a = new.user_id then mt.user_b else mt.user_a end,
      'music_share'
    )
    and not exists (
      select 1
      from public.user_blocks block_record
      where (block_record.blocker_id = new.user_id
             and block_record.blocked_user_id =
               case when mt.user_a = new.user_id then mt.user_b else mt.user_a end)
         or (block_record.blocker_id =
               case when mt.user_a = new.user_id then mt.user_b else mt.user_a end
             and block_record.blocked_user_id = new.user_id)
    )
  on conflict (user_id,music_share_id,type) where music_share_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_music_share_notification_after_insert
  on public.amora_music_shares;
create trigger amora_music_share_notification_after_insert
after insert on public.amora_music_shares
for each row execute function private.notify_amora_music_share();

revoke all on function private.notify_amora_music_share()
  from public, anon, authenticated;

commit;
