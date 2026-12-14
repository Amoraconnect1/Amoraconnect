-- AmoraConnect Interest Communities.
-- Apply only to a separate development database before any production rollout.
begin;

create table if not exists public.amora_communities (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 3 and 60),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  topic text not null check (topic in ('Music','Movies & Anime','Food & Cooking','Travel','Fitness & Wellness','Books & Learning','Gaming','Photography & Art','Faith & Values','Other')),
  description text not null check (char_length(trim(description)) between 10 and 300),
  created_by uuid not null references auth.users(id) on delete cascade,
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
('Anime & Movie Fans','anime-movie-fans','Movies & Anime','Share favourite anime, films, characters and recommendations.','00000000-0000-0000-0000-000000000000'),
('Music Lovers','music-lovers','Music','Discover songs, artists, playlists and music from around the world.','00000000-0000-0000-0000-000000000000'),
('Travel & Adventure','travel-adventure','Travel','Share destinations, travel dreams and memorable adventures.','00000000-0000-0000-0000-000000000000'),
('Foodies Corner','foodies-corner','Food & Cooking','Talk recipes, restaurants, favourite meals and food culture.','00000000-0000-0000-0000-000000000000'),
('Fitness & Healthy Living','fitness-healthy-living','Fitness & Wellness','Encourage each other with movement, wellbeing and healthy habits.','00000000-0000-0000-0000-000000000000'),
('Gaming Lounge','gaming-lounge','Gaming','Meet gamers, discuss games and share gaming experiences.','00000000-0000-0000-0000-000000000000'),
('Books & Big Ideas','books-big-ideas','Books & Learning','Share books, learning goals and interesting ideas.','00000000-0000-0000-0000-000000000000'),
('Art & Photography','art-photography','Photography & Art','Celebrate creativity, photography, design and visual art.','00000000-0000-0000-0000-000000000000')
on conflict(slug) do nothing;

commit;
