-- Production-specific Amora Communities foundation.
-- DRAFT ONLY. Do not apply to production until isolated actor tests, client cutover
-- and explicit owner approval are complete. Development migration uses a weaker
-- search_path and is intentionally not copied verbatim.

do $preflight$
begin
  if to_regclass('public.profiles') is null
     or to_regclass('public.user_blocks') is null
     or to_regprocedure('public.are_users_blocked(uuid,uuid)') is null
     or to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null then
    raise exception 'Communities requires profiles, block helper, app gate and feature-flag helper';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='username')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='display_name') then
    raise exception 'Communities requires profiles.username and profiles.display_name';
  end if;
  if to_regclass('public.amora_communities') is not null
     or to_regclass('public.amora_community_members') is not null
     or to_regclass('public.amora_community_posts') is not null
     or to_regprocedure('public.create_amora_community(text,text,text)') is not null
     or to_regprocedure('public.join_amora_community(uuid)') is not null
     or to_regprocedure('public.leave_amora_community(uuid)') is not null
     or to_regprocedure('public.create_amora_community_post(uuid,text)') is not null
     or to_regprocedure('public.get_amora_community_member_counts(uuid[])') is not null then
    raise exception 'A Communities object already exists; inspect and reconcile before applying this draft';
  end if;
end;
$preflight$;

begin;

create table public.amora_communities (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 3 and 60),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  topic text not null check (topic in (
    'Music','Movies & Anime','Food & Cooking','Travel','Fitness & Wellness',
    'Books & Learning','Gaming','Photography & Art','Faith & Values','Other'
  )),
  description text not null check (char_length(trim(description)) between 10 and 300),
  created_by uuid references auth.users(id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.amora_community_members (
  community_id uuid not null references public.amora_communities(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key(community_id,user_id)
);

create table public.amora_community_posts (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  community_id uuid not null references public.amora_communities(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);

create index amora_communities_topic_idx on public.amora_communities(topic,is_active);
create index amora_community_members_user_idx on public.amora_community_members(user_id,joined_at desc);
create index amora_community_posts_feed_idx on public.amora_community_posts(community_id,created_at desc);

alter table public.amora_communities enable row level security;
alter table public.amora_community_members enable row level security;
alter table public.amora_community_posts enable row level security;

revoke all on public.amora_communities,public.amora_community_members,public.amora_community_posts
  from public,anon,authenticated;
grant select on public.amora_communities,public.amora_community_members,public.amora_community_posts
  to authenticated;

create policy "Members can view active communities"
on public.amora_communities for select to authenticated
using (
  public.is_amora_app_available()
  and public.is_amora_feature_enabled('communities_enabled')
  and is_active
);

create policy "Members can view their own community memberships"
on public.amora_community_members for select to authenticated
using (
  user_id=(select auth.uid())
  and public.is_amora_app_available()
  and public.is_amora_feature_enabled('communities_enabled')
);

create policy "Unblocked members can view posts in joined communities"
on public.amora_community_posts for select to authenticated
using (
  public.is_amora_app_available()
  and public.is_amora_feature_enabled('communities_enabled')
  and exists (
    select 1 from public.amora_community_members m
    where m.community_id=amora_community_posts.community_id
      and m.user_id=(select auth.uid())
  )
  and not public.are_users_blocked((select auth.uid()),user_id)
);

create or replace function public.create_amora_community(
  p_name text,
  p_topic text,
  p_description text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_user uuid := (select auth.uid());
  v_id uuid;
  v_slug text;
  v_base text;
begin
  if v_user is null then
    raise exception 'Sign in to create a community.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'Communities are temporarily unavailable.' using errcode='55000';
  end if;
  if char_length(trim(coalesce(p_name,''))) not between 3 and 60 then
    raise exception 'Community name must be 3–60 characters.' using errcode='22023';
  end if;
  if char_length(trim(coalesce(p_description,''))) not between 10 and 300 then
    raise exception 'Description must be 10–300 characters.' using errcode='22023';
  end if;
  if p_topic is null or p_topic not in (
    'Music','Movies & Anime','Food & Cooking','Travel','Fitness & Wellness',
    'Books & Learning','Gaming','Photography & Art','Faith & Values','Other'
  ) then
    raise exception 'Choose a valid community topic.' using errcode='22023';
  end if;

  v_base:=trim(both '-' from regexp_replace(lower(trim(p_name)),'[^a-z0-9]+','-','g'));
  if char_length(v_base)<2 then
    raise exception 'Choose a community name with letters or numbers.' using errcode='22023';
  end if;
  v_slug:=left(v_base,48)||'-'||substr(replace(pg_catalog.gen_random_uuid()::text,'-',''),1,8);

  insert into public.amora_communities(name,slug,topic,description,created_by)
  values(trim(p_name),v_slug,p_topic,trim(p_description),v_user)
  returning id into v_id;

  insert into public.amora_community_members(community_id,user_id)
  values(v_id,v_user);

  return v_id;
end;
$fn$;

create or replace function public.join_amora_community(p_community_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_user uuid := (select auth.uid());
  v_creator uuid;
begin
  if v_user is null then
    raise exception 'Sign in first.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'Communities are temporarily unavailable.' using errcode='55000';
  end if;

  select created_by into v_creator
  from public.amora_communities
  where id=p_community_id and is_active;
  if not found then
    raise exception 'This community is not available.' using errcode='P0002';
  end if;
  if v_creator is not null and public.are_users_blocked(v_user,v_creator) then
    raise exception 'You cannot join this community.' using errcode='42501';
  end if;
  if exists (
    select 1 from public.amora_community_members m
    where m.community_id=p_community_id
      and m.user_id<>v_user
      and public.are_users_blocked(v_user,m.user_id)
  ) then
    raise exception 'You cannot join a community with a member you have blocked or who blocked you.' using errcode='42501';
  end if;

  insert into public.amora_community_members(community_id,user_id)
  values(p_community_id,v_user)
  on conflict(community_id,user_id) do nothing;
end;
$fn$;

create or replace function public.leave_amora_community(p_community_id uuid)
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
     or not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'Communities are temporarily unavailable.' using errcode='55000';
  end if;
  delete from public.amora_community_members
  where community_id=p_community_id and user_id=v_user;
end;
$fn$;

create or replace function public.create_amora_community_post(
  p_community_id uuid,
  p_body text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_user uuid := (select auth.uid());
  v_id uuid;
begin
  if v_user is null then
    raise exception 'Sign in first.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'Communities are temporarily unavailable.' using errcode='55000';
  end if;
  if char_length(trim(coalesce(p_body,''))) not between 1 and 1000 then
    raise exception 'Post must be 1–1000 characters.' using errcode='22023';
  end if;
  if not exists (
    select 1 from public.amora_community_members m
    join public.amora_communities c on c.id=m.community_id and c.is_active
    where m.community_id=p_community_id and m.user_id=v_user
  ) then
    raise exception 'Join this community before posting.' using errcode='42501';
  end if;

  insert into public.amora_community_posts(community_id,user_id,body)
  values(p_community_id,v_user,trim(p_body))
  returning id into v_id;
  return v_id;
end;
$fn$;

create or replace function public.get_amora_community_member_counts(p_community_ids uuid[])
returns table(community_id uuid,member_count bigint)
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
     or not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'Communities are temporarily unavailable.' using errcode='55000';
  end if;
  if coalesce(cardinality(p_community_ids),0)>100 then
    raise exception 'Request no more than 100 community counts.' using errcode='22023';
  end if;

  return query
  select m.community_id,count(*)::bigint
  from public.amora_community_members m
  join public.amora_communities c on c.id=m.community_id and c.is_active
  where m.community_id=any(coalesce(p_community_ids,'{}'::uuid[]))
  group by m.community_id;
end;
$fn$;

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

comment on table public.amora_communities is
  'Active Amora interest communities; reads are feature-gated and member content is scoped by membership and block state.';
comment on table public.amora_community_members is
  'Community memberships; all writes use checked RPCs and members can read only their own membership rows.';
comment on table public.amora_community_posts is
  'Community posts; only members can read and post, and blocked authors are hidden.';

commit;
