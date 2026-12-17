-- AmoraConnect direct-write feature/maintenance gates — DRAFT ONLY.
-- The final source removed broad restrictive feature/maintenance policies.
-- A client scan confirms these operations remain direct PostgREST writes.
-- This draft adds narrow direct-write, read-visibility and SECURITY DEFINER RPC gates without blocking safety actions or own-content management.
-- Apply only after helper functions and all referenced tables are installed.

begin;

do $preflight$
begin
  if to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null
     or to_regprocedure('public.is_amora_admin()') is null
     or to_regprocedure('public.amora_current_membership_plan()') is null then
    raise exception 'Feature/maintenance or membership authorization helpers are missing';
  end if;
  if to_regclass('public.messages') is null
     or to_regclass('public.profile_passes') is null
     or to_regclass('public.matches') is null
     or to_regclass('public.conversations') is null
     or to_regclass('public.moments') is null
     or to_regclass('public.moment_comments') is null
     or to_regclass('public.moment_likes') is null
     or to_regclass('storage.objects') is null
     or to_regclass('public.profile_super_likes') is null
     or to_regclass('public.member_entitlement_usage') is null
     or to_regclass('public.amora_profile_boosts') is null
     or to_regclass('public.amora_speed_date_sessions') is null
     or to_regclass('public.amora_communities') is null
     or to_regclass('public.amora_community_posts') is null
     or to_regclass('public.amora_community_members') is null
     or to_regclass('public.amora_group_dates') is null
     or to_regclass('public.amora_group_date_members') is null
     or to_regclass('public.amora_events') is null
     or to_regclass('public.amora_event_rsvps') is null
     or to_regprocedure('public.are_users_blocked(uuid,uuid)') is null
     or to_regprocedure('public.amora_is_active_speed_date_peer(uuid)') is null
     or to_regprocedure('public.amora_is_shared_community_member(uuid)') is null
     or to_regprocedure('public.amora_is_shared_group_date_member(uuid)') is null
     or to_regprocedure('public.amora_is_shared_event_attendee(uuid)') is null then
    raise exception 'One or more direct-write, privacy or Discover RPC dependencies are missing';
  end if;
end;
$preflight$;

-- Direct member messages are allowed only while the app is available.
drop policy if exists amora_message_insert_available on public.messages;
create policy amora_message_insert_available
on public.messages as restrictive
for insert to authenticated
with check (public.is_amora_app_available());

-- A member must not create a match directly while Discover is disabled or
-- maintenance is active, even when mutual likes already exist.
drop policy if exists amora_match_insert_feature_gate on public.matches;
create policy amora_match_insert_feature_gate
on public.matches as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
  )
);

-- Existing matches may start their first conversation while Discover is off,
-- but no new conversation may be created during platform maintenance.
drop policy if exists amora_conversation_insert_maintenance_gate on public.conversations;
create policy amora_conversation_insert_maintenance_gate
on public.conversations as restrictive
for insert to authenticated
with check (public.is_amora_app_available());

-- Passes remain a direct client upsert in the current app; gate Discover and
-- maintenance while preserving the intended owner-scoped pass policy.
drop policy if exists amora_pass_insert_feature_gate on public.profile_passes;
create policy amora_pass_insert_feature_gate
on public.profile_passes as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
  )
);

-- Moments, likes and comments are direct client writes. Gate new activity when
-- Moments is disabled or the platform is in maintenance. Deletes remain
-- available to owners so members can remove their own content.
drop policy if exists amora_moment_insert_feature_gate on public.moments;
create policy amora_moment_insert_feature_gate
on public.moments as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('moments_enabled')
  )
);

drop policy if exists amora_moment_comment_insert_feature_gate on public.moment_comments;
create policy amora_moment_comment_insert_feature_gate
on public.moment_comments as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('moments_enabled')
  )
);

drop policy if exists amora_moment_like_insert_feature_gate on public.moment_likes;
create policy amora_moment_like_insert_feature_gate
on public.moment_likes as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('moments_enabled')
  )
);

-- Read access is also disabled with Moments, while members retain access to
-- their own content so they can manage or remove it.
drop policy if exists amora_moments_read_feature_gate on public.moments;
create policy amora_moments_read_feature_gate
on public.moments as restrictive
for select to authenticated
using (
  public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
  or user_id=(select auth.uid())
);

drop policy if exists amora_moment_comments_read_feature_gate on public.moment_comments;
create policy amora_moment_comments_read_feature_gate
on public.moment_comments as restrictive
for select to authenticated
using (
  public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
  or user_id=(select auth.uid())
);

drop policy if exists amora_moment_likes_read_feature_gate on public.moment_likes;
create policy amora_moment_likes_read_feature_gate
on public.moment_likes as restrictive
for select to authenticated
using (
  public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
  or user_id=(select auth.uid())
);

drop policy if exists amora_moments_media_read_feature_gate on storage.objects;
create policy amora_moments_media_read_feature_gate
on storage.objects as restrictive
for select to authenticated
using (
  bucket_id <> 'moments'
  or public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
  or (storage.foldername(name))[1]=(select auth.uid())::text
);

-- Keep private media uploads aligned with maintenance and the Moments switch.
drop policy if exists amora_media_upload_maintenance_gate on storage.objects;
create policy amora_media_upload_maintenance_gate
on storage.objects as restrictive
for insert to authenticated
with check (
  bucket_id not in ('chat-media','profile-media','moments')
  or public.is_amora_app_available()
);

drop policy if exists amora_moments_upload_feature_gate on storage.objects;
create policy amora_moments_upload_feature_gate
on storage.objects as restrictive
for insert to authenticated
with check (
  bucket_id <> 'moments'
  or public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
);


-- SECURITY DEFINER RPCs bypass table RLS, so enforce feature and maintenance
-- state here as well as on the underlying direct-write policies.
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
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily unavailable while maintenance is active.';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.';
  end if;
  if p_to_user_id is null or p_to_user_id = v_user then raise exception 'You cannot like this profile.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  if exists (select 1 from public.profile_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    return false;
  end if;
  if not exists (
    select 1 from public.profiles p
    where p.id = p_to_user_id
      and p.is_discoverable = true
      and p.visibility in ('public','members')
      and coalesce(p.incognito_enabled,false) = false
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
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily unavailable while maintenance is active.';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.';
  end if;
  if p_to_user_id is null or p_to_user_id = v_user then raise exception 'You cannot Super Like this profile.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  if exists (select 1 from public.profile_super_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    raise exception 'You have already Super Liked this member.';
  end if;
  if exists (select 1 from public.profile_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    raise exception 'You have already liked this member.';
  end if;
  if not exists (
    select 1 from public.profiles p
    where p.id = p_to_user_id
      and p.is_discoverable = true
      and p.visibility in ('public','members')
      and coalesce(p.incognito_enabled,false) = false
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
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily unavailable while maintenance is active.';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.';
  end if;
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
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily unavailable while maintenance is active.';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.';
  end if;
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
  where public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and b.starts_at <= now() and b.ends_at > now()
    and p.is_discoverable = true
    and p.visibility in ('public','members')
    and coalesce(p.incognito_enabled,false) = false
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

-- Feature-off read gates are restrictive because the base table policies
-- are intentionally permissive for active members/approved content.
drop policy if exists amora_communities_read_feature_gate on public.amora_communities;
create policy amora_communities_read_feature_gate
on public.amora_communities as restrictive
for select to authenticated
using (public.is_amora_admin() or public.is_amora_feature_enabled('communities_enabled'));

drop policy if exists amora_community_posts_read_feature_gate on public.amora_community_posts;
create policy amora_community_posts_read_feature_gate
on public.amora_community_posts as restrictive
for select to authenticated
using (
  public.is_amora_admin()
  or public.is_amora_feature_enabled('communities_enabled')
  or user_id=(select auth.uid())
);

drop policy if exists amora_community_members_read_feature_gate on public.amora_community_members;
create policy amora_community_members_read_feature_gate
on public.amora_community_members as restrictive
for select to authenticated
using (
  public.is_amora_admin()
  or public.is_amora_feature_enabled('communities_enabled')
  or user_id=(select auth.uid())
);

drop policy if exists amora_group_dates_read_feature_gate on public.amora_group_dates;
create policy amora_group_dates_read_feature_gate
on public.amora_group_dates as restrictive
for select to authenticated
using (public.is_amora_admin() or public.is_amora_feature_enabled('group_dates_enabled'));

drop policy if exists amora_group_date_members_read_feature_gate on public.amora_group_date_members;
create policy amora_group_date_members_read_feature_gate
on public.amora_group_date_members as restrictive
for select to authenticated
using (
  public.is_amora_admin()
  or public.is_amora_feature_enabled('group_dates_enabled')
  or user_id=(select auth.uid())
);

drop policy if exists amora_events_read_feature_gate on public.amora_events;
create policy amora_events_read_feature_gate
on public.amora_events as restrictive
for select to authenticated
using (public.is_amora_admin() or public.is_amora_feature_enabled('events_enabled'));

drop policy if exists amora_event_rsvps_read_feature_gate on public.amora_event_rsvps;
create policy amora_event_rsvps_read_feature_gate
on public.amora_event_rsvps as restrictive
for select to authenticated
using (
  public.is_amora_admin()
  or public.is_amora_feature_enabled('events_enabled')
  or user_id=(select auth.uid())
);

drop policy if exists amora_music_shares_read_feature_gate on public.amora_music_shares;
create policy amora_music_shares_read_feature_gate
on public.amora_music_shares as restrictive
for select to authenticated
using (
  user_id=(select auth.uid())
  or public.is_amora_admin()
  or (public.is_amora_app_available() and public.is_amora_feature_enabled('music_enabled'))
);

-- Restrict direct profile reads to Discover-visible members, existing
-- relationships and active Speed Date peers. The separate maintenance policy
-- continues to close normal member reads while maintenance is active.
drop policy if exists amora_profile_discover_privacy_gate on public.profiles;
create policy amora_profile_discover_privacy_gate
on public.profiles as restrictive
for select to authenticated
using (
  id=(select auth.uid())
  or public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and not public.are_users_blocked(id,(select auth.uid()))
    and (
      (
        public.is_amora_feature_enabled('discover_enabled')
        and is_discoverable=true
        and visibility in ('public','members')
        and (
          coalesce(incognito_enabled,false)=false
          or exists (
            select 1 from public.profile_likes l
            where l.from_user_id=profiles.id and l.to_user_id=(select auth.uid())
          )
          or exists (
            select 1 from public.matches m
            where (m.user_a=profiles.id and m.user_b=(select auth.uid()))
               or (m.user_b=profiles.id and m.user_a=(select auth.uid()))
          )
        )
      )
      or exists (
        select 1 from public.profile_likes l
        where l.from_user_id=profiles.id and l.to_user_id=(select auth.uid())
      )
      or exists (
        select 1 from public.matches m
        where (m.user_a=profiles.id and m.user_b=(select auth.uid()))
           or (m.user_b=profiles.id and m.user_a=(select auth.uid()))
      )
      or public.amora_is_active_speed_date_peer(id)
      or public.amora_is_shared_community_member(id)
      or public.amora_is_shared_group_date_member(id)
      or public.amora_is_shared_event_attendee(id)
    )
  )
);

create or replace function public.get_amora_visible_profile_memberships(p_user_ids uuid[])
returns table(user_id uuid, plan text)
language sql
stable
security definer
set search_path = ''
as $function$
  with active_plans as (
    select distinct on (s.user_id) s.user_id,s.plan
    from public.membership_subscriptions s
    where s.status='active'
      and (s.current_period_start is null or s.current_period_start<=now())
      and (s.current_period_end is null or s.current_period_end>now())
    order by s.user_id,s.current_period_end desc nulls first,s.created_at desc
  )
  select ap.user_id,ap.plan
  from active_plans ap
  join public.profiles p on p.id=ap.user_id
  where public.is_amora_app_available()
    and ap.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
    and (
      ap.user_id=(select auth.uid())
      or public.is_amora_admin()
      or (
        not public.are_users_blocked(ap.user_id,(select auth.uid()))
        and (
          (
            public.is_amora_feature_enabled('discover_enabled')
            and p.is_discoverable=true
            and p.visibility in ('public','members')
            and (
              coalesce(p.incognito_enabled,false)=false
              or exists(select 1 from public.profile_likes l where l.from_user_id=ap.user_id and l.to_user_id=(select auth.uid()))
              or exists(select 1 from public.matches m where (m.user_a=ap.user_id and m.user_b=(select auth.uid())) or (m.user_b=ap.user_id and m.user_a=(select auth.uid())))
            )
          )
          or exists(select 1 from public.profile_likes l where l.from_user_id=ap.user_id and l.to_user_id=(select auth.uid()))
          or exists(select 1 from public.matches m where (m.user_a=ap.user_id and m.user_b=(select auth.uid())) or (m.user_b=ap.user_id and m.user_a=(select auth.uid())))
          or public.amora_is_active_speed_date_peer(ap.user_id)
          or public.amora_is_shared_community_member(ap.user_id)
          or public.amora_is_shared_group_date_member(ap.user_id)
          or public.amora_is_shared_event_attendee(ap.user_id)
        )
      )
    );
$function$;
revoke all on function public.get_amora_visible_profile_memberships(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_memberships(uuid[]) to authenticated;

commit;

-- Test feature-on/off and maintenance-on/off for direct writes, reads and RPC entry points.
-- Confirm owner deletes, blocking/reporting, notification reads, billing and
-- account safety actions remain available according to the intended policy.
