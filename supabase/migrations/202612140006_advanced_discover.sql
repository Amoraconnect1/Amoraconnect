-- Advanced Discover tools for AmoraConnect. Apply only to the separate development database.
begin;

create table if not exists public.profile_super_likes (
  id uuid primary key default gen_random_uuid(),
  from_user_id uuid not null references auth.users(id) on delete cascade,
  to_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint profile_super_likes_not_self check (from_user_id <> to_user_id),
  constraint profile_super_likes_once unique (from_user_id,to_user_id)
);
alter table public.profile_super_likes enable row level security;
revoke all on public.profile_super_likes from anon;
grant select, insert on public.profile_super_likes to authenticated;
drop policy if exists "Members can send super likes" on public.profile_super_likes;
create policy "Members can send super likes" on public.profile_super_likes for insert to authenticated
with check (auth.uid() = from_user_id and exists (select 1 from public.profiles p where p.id = to_user_id and p.is_discoverable = true and p.visibility in ('public','members')));
drop policy if exists "Members can view super likes involving them" on public.profile_super_likes;
create policy "Members can view super likes involving them" on public.profile_super_likes for select to authenticated
using (auth.uid() = from_user_id or auth.uid() = to_user_id);

drop policy if exists "Members can undo their own passes" on public.profile_passes;
create policy "Members can undo their own passes" on public.profile_passes for delete to authenticated
using (auth.uid() = from_user_id);

create or replace function public.undo_last_amora_pass()
returns boolean language plpgsql security definer set search_path = ''
as $$
declare removed_id uuid;
begin
  delete from public.profile_passes p
  where p.id = (
    select id from public.profile_passes
    where from_user_id = (select auth.uid())
    order by created_at desc, id desc limit 1
  ) returning p.id into removed_id;
  return removed_id is not null;
end;
$$;
revoke all on function public.undo_last_amora_pass() from public, anon;
grant execute on function public.undo_last_amora_pass() to authenticated;

create or replace function public.get_amora_likes_received()
returns table (id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.display_name, p.username, p.avatar_url, p.country,
         (s.id is not null) as is_super_like, l.created_at
  from public.profile_likes l
  join public.profiles p on p.id = l.from_user_id
  left join public.profile_super_likes s on s.from_user_id = l.from_user_id and s.to_user_id = l.to_user_id
  where l.to_user_id = (select auth.uid())
    and p.is_discoverable = true and p.visibility in ('public','members')
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = l.from_user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.from_user_id))
  order by l.created_at desc limit 50;
$$;
revoke all on function public.get_amora_likes_received() from public, anon;
grant execute on function public.get_amora_likes_received() to authenticated;

create table if not exists public.member_discovery_locations (
  user_id uuid primary key references auth.users(id) on delete cascade,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  share_approximate boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.member_discovery_locations enable row level security;
revoke all on public.member_discovery_locations from anon, authenticated;
grant select, insert, update, delete on public.member_discovery_locations to authenticated;
drop policy if exists "Members manage own discovery location" on public.member_discovery_locations;
create policy "Members manage own discovery location" on public.member_discovery_locations
for all to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

create or replace function public.save_amora_discovery_location(p_latitude double precision, p_longitude double precision, p_share_approximate boolean default false)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if p_latitude is null or p_longitude is null or p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
    raise exception 'Invalid location coordinates';
  end if;
  insert into public.member_discovery_locations(user_id, latitude, longitude, share_approximate, updated_at)
  values ((select auth.uid()), p_latitude, p_longitude, coalesce(p_share_approximate,false), now())
  on conflict (user_id) do update set latitude = excluded.latitude, longitude = excluded.longitude,
    share_approximate = excluded.share_approximate, updated_at = now();
end;
$$;
revoke all on function public.save_amora_discovery_location(double precision,double precision,boolean) from public, anon;
grant execute on function public.save_amora_discovery_location(double precision,double precision,boolean) to authenticated;

create or replace function public.set_amora_nearby_sharing(p_share boolean)
returns void language sql security definer set search_path = ''
as $$
  update public.member_discovery_locations
  set share_approximate = coalesce(p_share,false), updated_at = now()
  where user_id = (select auth.uid());
$$;
revoke all on function public.set_amora_nearby_sharing(boolean) from public, anon;
grant execute on function public.set_amora_nearby_sharing(boolean) to authenticated;

create or replace function public.get_amora_nearby(p_radius_km integer default 50)
returns table(id uuid, display_name text, username text, avatar_url text, country text, distance_km integer)
language sql stable security definer set search_path = ''
as $$
  with mine as (
    select latitude, longitude from public.member_discovery_locations where user_id = (select auth.uid())
  ), distances as (
    select p.id, p.display_name, p.username, p.avatar_url, p.country,
      6371 * 2 * asin(sqrt(
        power(sin(radians(l.latitude - mine.latitude) / 2), 2) +
        cos(radians(mine.latitude)) * cos(radians(l.latitude)) *
        power(sin(radians(l.longitude - mine.longitude) / 2), 2)
      )) as exact_distance
    from mine
    join public.member_discovery_locations l on l.share_approximate = true and l.user_id <> (select auth.uid())
    join public.profiles p on p.id = l.user_id and p.is_discoverable = true and p.visibility in ('public','members')
    where not exists (select 1 from public.user_blocks b where (b.blocker_id = l.user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.user_id))
      and not exists (select 1 from public.profile_likes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
      and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
  )
  select d.id, d.display_name, d.username, d.avatar_url, d.country,
         (round(d.exact_distance / 5.0) * 5)::integer
  from distances d
  where d.exact_distance <= greatest(1, least(coalesce(p_radius_km,50),200))
  order by d.exact_distance asc limit 50;
$$;
revoke all on function public.get_amora_nearby(integer) from public, anon;
grant execute on function public.get_amora_nearby(integer) to authenticated;

commit;
