create or replace function public.get_amora_likes_received()
returns table(id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamptz)
language sql stable security definer set search_path to ''
as $function$
  select p.id, p.display_name, p.username, p.avatar_url, p.country,
         (s.id is not null) as is_super_like, l.created_at
  from public.profile_likes l
  join public.profiles p on p.id = l.from_user_id
  left join public.profile_super_likes s on s.from_user_id = l.from_user_id and s.to_user_id = l.to_user_id
  where public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and l.to_user_id = (select auth.uid())
    and p.is_discoverable = true
    and coalesce(p.incognito_enabled, false) = false
    and p.visibility in ('public','members')
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = l.from_user_id and b.blocked_user_id = (select auth.uid()))
         or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.from_user_id)
    )
  order by l.created_at desc limit 50;
$function$;

create or replace function public.get_amora_nearby(p_radius_km integer default 50)
returns table(id uuid, display_name text, username text, avatar_url text, country text, distance_km integer)
language sql stable security definer set search_path to ''
as $function$
  with mine as (
    select latitude, longitude
    from public.member_discovery_locations
    where user_id = (select auth.uid())
      and public.is_amora_app_available()
      and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
  ), distances as (
    select p.id, p.display_name, p.username, p.avatar_url, p.country,
      6371 * 2 * asin(sqrt(
        power(sin(radians(l.latitude - mine.latitude) / 2), 2) +
        cos(radians(mine.latitude)) * cos(radians(l.latitude)) *
        power(sin(radians(l.longitude - mine.longitude) / 2), 2)
      )) as exact_distance
    from mine
    join public.member_discovery_locations l on l.share_approximate = true and l.user_id <> (select auth.uid())
    join public.profiles p on p.id = l.user_id
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled, false) = false
      and p.visibility in ('public','members')
    where not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = l.user_id and b.blocked_user_id = (select auth.uid()))
         or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.user_id)
    )
      and not exists (select 1 from public.profile_likes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
      and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
  )
  select d.id, d.display_name, d.username, d.avatar_url, d.country,
         (round(d.exact_distance / 5.0) * 5)::integer
  from distances d
  where d.exact_distance <= greatest(1, least(coalesce(p_radius_km,50),200))
  order by d.exact_distance asc limit 50;
$function$;

create or replace function public.send_amora_super_like(p_to_user_id uuid)
returns boolean language plpgsql security definer set search_path to ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_super_limit integer;
  v_like_limit integer;
  v_super_used integer;
  v_like_used integer;
begin
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if v_user is null then raise exception 'Please log in first.'; end if;
  if p_to_user_id is null or p_to_user_id = v_user then raise exception 'You cannot Super Like this profile.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  if exists (select 1 from public.profile_super_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    raise exception 'You have already Super Liked this member.';
  end if;
  if exists (select 1 from public.profile_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    raise exception 'You have already liked this member.';
  end if;
  if not exists (
    select 1 from public.profiles p where p.id = p_to_user_id
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled, false) = false
      and p.visibility in ('public','members')
  ) then raise exception 'This profile is not available.'; end if;
  if exists (select 1 from public.user_blocks b where (b.blocker_id = v_user and b.blocked_user_id = p_to_user_id) or (b.blocker_id = p_to_user_id and b.blocked_user_id = v_user)) then
    raise exception 'This profile is not available.';
  end if;
  v_plan := public.amora_current_membership_plan();
  v_super_limit := case v_plan when 'plus' then 3 when 'vip' then 5 when 'premium' then 10 else 1 end;
  v_like_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  select count(*)::integer into v_super_used from public.profile_super_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_super_used >= v_super_limit then raise exception 'You have used all your Super Likes for today. Your limit resets at midnight UTC.'; end if;
  select count(*)::integer into v_like_used from public.profile_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_like_limit is not null and v_like_used >= v_like_limit then raise exception 'You have reached daily like limit for your plan.'; end if;
  insert into public.profile_super_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  insert into public.profile_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  return true;
end;
$function$;

revoke execute on function public.process_amora_membership_payment(text,timestamptz) from public, anon, authenticated;
grant execute on function public.process_amora_membership_payment(text,timestamptz) to service_role;
