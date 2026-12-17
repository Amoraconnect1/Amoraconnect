-- AmoraConnect production compatibility candidate 05/07 — DRAFT, STAGING ONLY.
-- Source migrations 49–60 of the 80 post-baseline migrations, exact source order.
-- Core schema snapshot intentionally excluded; this is not approved for production.
-- SOURCE: supabase/migrations/20261215050548_group_date_feature_response_guard.sql
-- SHA: 02eef85486cfed7d827f0a755864c74630eb54a7
-- When Group Dates are switched off, members may decline existing invites
-- but cannot accept new participation. Hosts can still cancel dates.
begin;
CREATE OR REPLACE FUNCTION public.respond_amora_group_date(p_group_date_id uuid, p_response text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_user uuid := auth.uid();
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if v_user is null then raise exception 'Sign in first.'; end if;
  if p_response not in ('accepted','declined') then raise exception 'Invalid invitation response.'; end if;
  if p_response='accepted' and not public.is_amora_admin()
     and not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'Group Dates are temporarily unavailable.' using errcode='55000';
  end if;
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
$function$;
create or replace function public.send_amora_like(p_to_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_limit integer;
  v_used integer;
begin
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
  if not exists (select 1 from public.get_amora_recommendations() r where r.id = p_to_user_id) then
    raise exception 'This profile is not available for matching.';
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
$function$;
revoke all on function public.send_amora_like(uuid) from public, anon, service_role;
grant execute on function public.send_amora_like(uuid) to authenticated;

commit;


-- SOURCE: supabase/migrations/20261215061648_discover_age_distance_preferences.sql
-- SHA: a35a3019323e3e442c98f6e5a74fb886fac32e10
alter table public.member_match_profiles
  add column if not exists preferred_min_age integer not null default 18,
  add column if not exists preferred_max_age integer not null default 99,
  add column if not exists preferred_max_distance_km integer;

alter table public.member_match_profiles
  drop constraint if exists member_match_profiles_preferred_min_age_check,
  drop constraint if exists member_match_profiles_preferred_max_age_check,
  drop constraint if exists member_match_profiles_preferred_age_range_check,
  drop constraint if exists member_match_profiles_preferred_max_distance_km_check;

alter table public.member_match_profiles
  add constraint member_match_profiles_preferred_min_age_check
    check (preferred_min_age between 18 and 99),
  add constraint member_match_profiles_preferred_max_age_check
    check (preferred_max_age between 18 and 99),
  add constraint member_match_profiles_preferred_age_range_check
    check (preferred_min_age <= preferred_max_age),
  add constraint member_match_profiles_preferred_max_distance_km_check
    check (preferred_max_distance_km is null or preferred_max_distance_km between 1 and 5000);

create or replace function public.get_amora_recommendations()
returns table(
  id uuid, username text, display_name text, bio text, avatar_url text, country text,
  is_verified boolean, compatibility_score integer, shared_interests text[],
  match_reasons text[], is_daily_pick boolean, gender text, age integer
)
language sql
stable
security definer
set search_path to ''
as $function$
with me as (
  select m.*,
         l.latitude as my_latitude,
         l.longitude as my_longitude,
         coalesce(l.share_approximate, false) as my_shares_location,
         case when m.birth_date is null then null
              else extract(year from age(current_date, m.birth_date))::integer end as my_age
  from public.member_match_profiles m
  left join public.member_discovery_locations l on l.user_id = m.user_id
  where m.user_id = (select auth.uid())
    and m.birth_date is not null
    and public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
), candidates as (
  select p.id, p.username, p.display_name, p.bio, p.avatar_url, p.country, p.is_verified,
         coalesce(m.interests, '{}'::text[]) as interests,
         coalesce(m.lifestyle_tags, '{}'::text[]) as lifestyle_tags,
         coalesce(m.personality_answers, '{}'::jsonb) as personality_answers,
         m.gender,
         case when m.birth_date is null then null
              else extract(year from age(current_date, m.birth_date))::integer end as age,
         m.relationship_intention, m.preferred_intentions,
         m.preferred_min_age, m.preferred_max_age,
         l.latitude as candidate_latitude, l.longitude as candidate_longitude,
         coalesce(l.share_approximate, false) as candidate_shares_location
  from public.profiles p
  left join public.member_match_profiles m on m.user_id = p.id
  left join public.member_discovery_locations l on l.user_id = p.id
  cross join me
  where p.id <> (select auth.uid())
    and p.is_discoverable = true
    and p.visibility in ('public','members')
    and m.birth_date is not null
    and (
      coalesce(p.incognito_enabled,false)=false
      or exists (
        select 1 from public.profile_likes incoming
        where incoming.from_user_id=p.id
          and incoming.to_user_id=(select auth.uid())
      )
    )
    and (
      (m.gender is null and array['male','female','nonbinary']::text[] <@ me.preferred_genders)
      or m.gender = any(me.preferred_genders)
    )
    and (
      (me.gender is null and (m.preferred_genders is null or array['male','female','nonbinary']::text[] <@ m.preferred_genders))
      or (me.gender is not null and (m.preferred_genders is null or me.gender = any(m.preferred_genders)))
    )
    and (m.birth_date is null or extract(year from age(current_date, m.birth_date))::integer
         between me.preferred_min_age and me.preferred_max_age)
    and (me.my_age is null or m.birth_date is null or
         me.my_age between coalesce(m.preferred_min_age, 18) and coalesce(m.preferred_max_age, 99))
    and (
      me.preferred_max_distance_km is null
      or l.latitude is null or l.longitude is null
      or me.my_latitude is null or me.my_longitude is null
      or not me.my_shares_location or not coalesce(l.share_approximate, false)
      or 6371.0 * acos(least(1.0, greatest(-1.0,
          sin(radians(me.my_latitude)) * sin(radians(l.latitude)) +
          cos(radians(me.my_latitude)) * cos(radians(l.latitude)) *
          cos(radians(l.longitude - me.my_longitude))
      ))) <= me.preferred_max_distance_km
    )
    and not exists (select 1 from public.profile_likes x where x.from_user_id = (select auth.uid()) and x.to_user_id = p.id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = p.id)
    and not exists (select 1 from public.user_blocks b where
      (b.blocker_id = (select auth.uid()) and b.blocked_user_id = p.id)
      or (b.blocker_id = p.id and b.blocked_user_id = (select auth.uid())))
    and (
      m.relationship_intention is null
      or (m.relationship_intention = 'both' and (m.preferred_intentions is null or m.preferred_intentions && me.preferred_intentions))
      or (m.relationship_intention <> 'both' and m.relationship_intention = any(me.preferred_intentions))
    )
    and (
      me.relationship_intention is null
      or (me.relationship_intention = 'both' and (m.preferred_intentions is null or me.preferred_intentions && m.preferred_intentions))
      or (me.relationship_intention <> 'both' and (m.preferred_intentions is null or me.relationship_intention = any(m.preferred_intentions)))
    )
), metrics as (
  select c.*,
    (select count(*)::numeric from (select unnest(c.interests) intersect select unnest(me.interests)) s) as shared_count,
    (select count(*)::numeric from (select unnest(c.interests) union select unnest(me.interests)) s) as interest_union,
    (select count(*)::numeric from jsonb_object_keys(me.personality_answers) as q(key) where c.personality_answers ? q.key) as personality_common,
    (select count(*)::numeric from jsonb_object_keys(me.personality_answers) as q(key) where c.personality_answers ? q.key and c.personality_answers->>q.key = me.personality_answers->>q.key) as personality_same,
    (select count(*)::numeric from (select unnest(c.lifestyle_tags) intersect select unnest(me.lifestyle_tags)) s) as lifestyle_shared,
    (select count(*)::numeric from (select unnest(c.lifestyle_tags) union select unnest(me.lifestyle_tags)) s) as lifestyle_union,
    case when me.relationship_intention is null or c.relationship_intention is null then null
         when me.relationship_intention = 'both' or c.relationship_intention = 'both' then 100
         else 100 end as intention_score,
    array(select unnest(c.interests) intersect select unnest(me.interests)) as common_interests
  from candidates c cross join me
), scored as (
  select m.*,
    round(
      coalesce((shared_count / nullif(interest_union,0))*100,0)*0.40 +
      coalesce((personality_same / nullif(personality_common,0))*100,0)*0.30 +
      coalesce((lifestyle_shared / nullif(lifestyle_union,0))*100,0)*0.15 +
      coalesce(intention_score,0)*0.15
    )::integer as score,
    array_remove(array[
      case when interest_union > 0 and shared_count > 0 then 'Shared interests' end,
      case when personality_common > 0 and personality_same > 0 then 'Similar personality' end,
      case when lifestyle_union > 0 and lifestyle_shared > 0 then 'Similar lifestyle' end,
      case when intention_score is not null then 'Compatible dating intentions' end
    ], null)::text[] as reasons
  from metrics m
), ranked as (
  select s.*, row_number() over(order by coalesce(s.score,0) desc,
    md5(s.id::text || (now() at time zone 'utc')::date::text || (select auth.uid())::text)) as recommendation_rank
  from scored s
)
select r.id, r.username, r.display_name, r.bio, r.avatar_url, r.country, r.is_verified,
       coalesce(r.score,0), coalesce(r.common_interests,'{}'::text[]),
       coalesce(r.reasons,'{}'::text[]), (r.recommendation_rank = 1 and coalesce(r.score,0) > 0), r.gender, r.age
from ranked r
order by coalesce(r.score,0) desc, r.recommendation_rank;
$function$;

revoke all on function public.get_amora_recommendations() from public, anon;
grant execute on function public.get_amora_recommendations() to authenticated;


-- SOURCE: supabase/migrations/20261215081616_visible_profile_membership_labels.sql
-- SHA: d0f59f64a9ba54c68c2cb8465f5ecb023f810a6d
create or replace function private.get_amora_visible_profile_memberships(p_user_ids uuid[])
returns table(user_id uuid, plan text)
language sql
stable
security definer
set search_path = ''
as $function$
  with active_plans as (
    select distinct on (s.user_id) s.user_id, s.plan
    from public.membership_subscriptions s
    where s.status = 'active'
      and (s.current_period_start is null or s.current_period_start <= now())
      and (s.current_period_end is null or s.current_period_end > now())
    order by s.user_id, s.current_period_end desc nulls first, s.created_at desc
  )
  select ap.user_id, ap.plan
  from active_plans ap
  where cardinality(coalesce(p_user_ids,array[]::uuid[])) between 1 and 100
    and public.is_amora_app_available()
    and ap.user_id = any(coalesce(p_user_ids, array[]::uuid[]))
    and (
      ap.user_id = (select auth.uid())
      or public.is_amora_admin()
      or (
        public.is_amora_feature_enabled('discover_enabled')
        and exists (
          select 1 from public.profiles p
          where p.id = ap.user_id
            and p.is_discoverable = true
            and p.visibility = any(array['public','members']::text[])
        )
      )
    );
$function$;

revoke all on function private.get_amora_visible_profile_memberships(uuid[]) from public, anon, service_role;
grant usage on schema private to authenticated;
grant execute on function private.get_amora_visible_profile_memberships(uuid[]) to authenticated;

create or replace function public.get_amora_visible_profile_memberships(p_user_ids uuid[])
returns table(user_id uuid, plan text)
language sql
stable
security invoker
set search_path = ''
as $function$
  select * from private.get_amora_visible_profile_memberships(p_user_ids);
$function$;
revoke all on function public.get_amora_visible_profile_memberships(uuid[]) from public;
grant execute on function public.get_amora_visible_profile_memberships(uuid[]) to authenticated;


-- SOURCE: supabase/migrations/20261215212822_add_incognito_profile_privacy.sql
-- SHA: 0ba36b61eb41587c033da0284e4503d40316f71d
alter table public.profiles
  add column if not exists incognito_enabled boolean not null default false;

do $$
declare
  v_def text;
begin
  -- Keep the existing recommendation scoring intact; only exclude incognito members.
  v_def := pg_get_functiondef('public.get_amora_recommendations()'::regprocedure);
  if position('coalesce(p.incognito_enabled, false) = false' in v_def) = 0 then
    if position('and p.is_discoverable = true' in v_def) = 0 then
      raise exception 'Expected Discover visibility predicate was not found; aborting safely.';
    end if;
    v_def := replace(
      v_def,
      'and p.is_discoverable = true',
      E'and p.is_discoverable = true\n    and coalesce(p.incognito_enabled, false) = false'
    );
    execute v_def;
  end if;

  -- Incognito users cannot receive new likes while hidden.
  v_def := pg_get_functiondef('public.send_amora_like(uuid)'::regprocedure);
  if position('coalesce(p.incognito_enabled, false) = false' in v_def) = 0 then
    if position('p.is_discoverable = true and p.visibility in' in v_def) = 0 then
      raise exception 'Expected Like visibility predicate was not found; aborting safely.';
    end if;
    v_def := replace(
      v_def,
      'p.is_discoverable = true and p.visibility in',
      'p.is_discoverable = true and coalesce(p.incognito_enabled, false) = false and p.visibility in'
    );
    execute v_def;
  end if;
end $$;

drop policy if exists "Users can view discoverable member profiles" on public.profiles;
create policy "Users can view discoverable member profiles"
on public.profiles for select to authenticated
using (
  id = (select auth.uid())
  or (
    is_discoverable = true
    and visibility = any (array['public'::text, 'members'::text])
    and (
      coalesce(incognito_enabled, false) = false
      or exists (
        select 1 from public.matches m
        where (m.user_a = profiles.id and m.user_b = (select auth.uid()))
           or (m.user_b = profiles.id and m.user_a = (select auth.uid()))
      )
    )
  )
);

drop policy if exists "amora_feature_discover_profiles" on public.profiles;
create policy "amora_feature_discover_profiles"
on public.profiles for select to authenticated
using (
  id = (select auth.uid())
  or public.is_amora_admin()
  or (
    public.is_amora_feature_enabled('discover_enabled'::text)
    and is_discoverable = true
    and visibility = any (array['public'::text, 'members'::text])
    and (
      coalesce(incognito_enabled, false) = false
      or exists (
        select 1 from public.matches m
        where (m.user_a = profiles.id and m.user_b = (select auth.uid()))
           or (m.user_b = profiles.id and m.user_a = (select auth.uid()))
      )
    )
  )
);


-- SOURCE: supabase/migrations/20261215212858_enforce_incognito_on_profile_maintenance_policy.sql
-- SHA: d2330c2018dfb0acbbc6de7c43769a31443d926f
drop policy if exists "amora_maintenance_gate" on public.profiles;
create policy "amora_maintenance_gate"
on public.profiles for all to authenticated
using (
  public.is_amora_app_available()
  and (
    id = (select auth.uid())
    or public.is_amora_admin()
    or (
      is_discoverable = true
      and visibility = any (array['public'::text, 'members'::text])
      and (
        coalesce(incognito_enabled, false) = false
        or exists (
          select 1 from public.matches m
          where (m.user_a = profiles.id and m.user_b = (select auth.uid()))
             or (m.user_b = profiles.id and m.user_a = (select auth.uid()))
        )
      )
    )
  )
)
with check (
  public.is_amora_app_available()
  and (id = (select auth.uid()) or public.is_amora_admin())
);


-- SOURCE: supabase/migrations/20261215213029_tighten_media_storage_policies.sql
-- SHA: 023f7e0c3dc5764a2706152466a7a6e4f02429ca
drop policy if exists "amora_feature_moments_storage" on storage.objects;
drop policy if exists "amora_maintenance_gate_storage" on storage.objects;


-- SOURCE: supabase/migrations/20261215213202_secure_membership_payment_records.sql
-- SHA: f7f12c1b466b59bb1243f7c269c28d7203303bb9
drop policy if exists "amora_feature_premium_memberships_enabled" on public.membership_payments;
drop policy if exists "amora_maintenance_gate" on public.membership_payments;
drop policy if exists "amora_feature_premium_memberships_enabled" on public.membership_subscriptions;
drop policy if exists "amora_maintenance_gate" on public.membership_subscriptions;
drop policy if exists "amora_feature_premium_memberships_enabled" on public.profile_skin_purchases;
drop policy if exists "amora_maintenance_gate" on public.profile_skin_purchases;
drop policy if exists "amora_maintenance_gate" on public.profile_skin_selections;
drop policy if exists "amora_maintenance_gate" on public.member_entitlement_usage;

create policy "Amora admins can read all membership payments"
on public.membership_payments for select
to authenticated using (is_amora_admin());

create policy "Amora admins can read all membership subscriptions"
on public.membership_subscriptions for select
to authenticated using (is_amora_admin());

create policy "Amora admins can read all skin purchases"
on public.profile_skin_purchases for select
to authenticated using (is_amora_admin());


-- SOURCE: supabase/migrations/20261215213356_enforce_incognito_across_discovery_endpoints.sql
-- SHA: 0fd27424448f4a75117f71c1f797dca7d95f50ae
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
    return false;
  end if;
  if exists (select 1 from public.profile_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    raise exception 'You have already liked this member.';
  end if;
  if not exists (
    select 1 from public.profiles p where p.id = p_to_user_id
      and p.is_discoverable = true
      and p.visibility in ('public','members')
  ) then raise exception 'This profile is not available.'; end if;
  if exists (select 1 from public.user_blocks b where (b.blocker_id = v_user and b.blocked_user_id = p_to_user_id) or (b.blocker_id = p_to_user_id and b.blocked_user_id = v_user)) then
    raise exception 'This profile is not available.';
  end if;
  if not exists (select 1 from public.get_amora_recommendations() r where r.id = p_to_user_id) then
    raise exception 'This profile is not available for matching.';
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


-- SOURCE: supabase/migrations/20261215213416_remove_broad_feature_and_maintenance_rls_policies.sql
-- SHA: 443f986c7c380c0ef96613f2d945e7944ee1a06b
do $$
declare r record;
begin
  for r in
    select n.nspname as schema_name,c.relname as table_name,p.polname as policy_name
    from pg_policy p
    join pg_class c on c.oid=p.polrelid
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public'
      and (
        (p.polname='amora_maintenance_gate' and c.relname <> 'profiles')
        or p.polname in (
          'amora_feature_communities_enabled',
          'amora_feature_events_enabled',
          'amora_feature_group_dates_enabled',
          'amora_feature_music_enabled',
          'amora_feature_discover_enabled',
          'amora_feature_moments_enabled',
          'amora_feature_premium_memberships_enabled'
        )
      )
  loop
    execute format('drop policy %I on %I.%I',r.policy_name,r.schema_name,r.table_name);
  end loop;
end $$;


-- SOURCE: supabase/migrations/20261215213452_complete_incognito_rls_visibility_rules.sql
-- SHA: 2cfe4b1c6d3ff7c6cdd002fb80e0ac21227a0f0f
drop policy if exists "Members view visible profile galleries" on public.member_profile_gallery;
create policy "Members view visible profile galleries"
on public.member_profile_gallery for select to authenticated
using (
  user_id = (select auth.uid())
  or public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
    and exists (
      select 1 from public.profiles p
      where p.id = member_profile_gallery.user_id
        and p.is_discoverable = true
        and p.visibility in ('public','members')
        and (
          coalesce(p.incognito_enabled,false) = false
          or exists (
            select 1 from public.profile_likes l
            where l.from_user_id = p.id and l.to_user_id = (select auth.uid())
          )
          or exists (
            select 1 from public.matches m
            where (m.user_a = p.id and m.user_b = (select auth.uid()))
               or (m.user_b = p.id and m.user_a = (select auth.uid()))
          )
        )
        and not exists (
          select 1 from public.user_blocks b
          where (b.blocker_id = p.id and b.blocked_user_id = (select auth.uid()))
             or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = p.id)
        )
    )
  )
);

drop policy if exists "Members view visible public profile details" on public.member_profile_public_details;
create policy "Members view visible public profile details"
on public.member_profile_public_details for select to authenticated
using (
  user_id = (select auth.uid())
  or public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
    and exists (
      select 1 from public.profiles p
      where p.id = member_profile_public_details.user_id
        and p.is_discoverable = true
        and p.visibility in ('public','members')
        and (
          coalesce(p.incognito_enabled,false) = false
          or exists (
            select 1 from public.profile_likes l
            where l.from_user_id = p.id and l.to_user_id = (select auth.uid())
          )
          or exists (
            select 1 from public.matches m
            where (m.user_a = p.id and m.user_b = (select auth.uid()))
               or (m.user_b = p.id and m.user_a = (select auth.uid()))
          )
        )
        and not exists (
          select 1 from public.user_blocks b
          where (b.blocker_id = p.id and b.blocked_user_id = (select auth.uid()))
             or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = p.id)
        )
    )
  )
);

drop policy if exists "Members can like another profile once" on public.profile_likes;
create policy "Members can like another profile once"
on public.profile_likes for insert to authenticated
with check (
  (select auth.uid()) = from_user_id
  and from_user_id <> to_user_id
  and exists (
    select 1 from public.profiles p
    where p.id = profile_likes.to_user_id
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled,false) = false
      and p.visibility in ('public','members')
  )
);

drop policy if exists "Members can send super likes" on public.profile_super_likes;
create policy "Members can send super likes"
on public.profile_super_likes for insert to authenticated
with check (
  (select auth.uid()) = from_user_id
  and from_user_id <> to_user_id
  and exists (
    select 1 from public.profiles p
    where p.id = profile_super_likes.to_user_id
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled,false) = false
      and p.visibility in ('public','members')
  )
);

create or replace function private.get_amora_visible_profile_memberships(p_user_ids uuid[])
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
  where cardinality(coalesce(p_user_ids,array[]::uuid[])) between 1 and 100
    and public.is_amora_app_available()
    and ap.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
    and (
      ap.user_id=(select auth.uid())
      or public.is_amora_admin()
      or (
        public.is_amora_feature_enabled('discover_enabled')
        and p.is_discoverable=true
        and p.visibility in ('public','members')
        and (
          coalesce(p.incognito_enabled,false)=false
          or exists (
            select 1 from public.profile_likes l
            where l.from_user_id=ap.user_id and l.to_user_id=(select auth.uid())
          )
          or exists (
            select 1 from public.matches m
            where (m.user_a=ap.user_id and m.user_b=(select auth.uid()))
               or (m.user_b=ap.user_id and m.user_a=(select auth.uid()))
          )
        )
        and not exists (
          select 1 from public.user_blocks b
          where (b.blocker_id=ap.user_id and b.blocked_user_id=(select auth.uid()))
             or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=ap.user_id)
        )
      )
    );
$function$;

revoke all on function private.get_amora_visible_profile_memberships(uuid[]) from public, anon, service_role;
grant usage on schema private to authenticated;
grant execute on function private.get_amora_visible_profile_memberships(uuid[]) to authenticated;

create or replace function public.get_amora_visible_profile_memberships(p_user_ids uuid[])
returns table(user_id uuid, plan text)
language sql
stable
security invoker
set search_path = ''
as $function$
  select * from private.get_amora_visible_profile_memberships(p_user_ids);
$function$;
revoke all on function public.get_amora_visible_profile_memberships(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_memberships(uuid[]) to authenticated;

create or replace function private.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
returns table(user_id uuid, skin_id text)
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
 select sel.user_id,sel.skin_id
 from public.profile_skin_selections sel
 join public.profiles p on p.id=sel.user_id
 left join active_plans ap on ap.user_id=sel.user_id
 where cardinality(coalesce(p_user_ids,array[]::uuid[])) between 1 and 100
    and public.is_amora_app_available()
   and sel.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
   and (
     sel.user_id=(select auth.uid())
     or public.is_amora_admin()
     or (
       public.is_amora_feature_enabled('discover_enabled')
       and p.is_discoverable=true
       and p.visibility in ('public','members')
       and (
         coalesce(p.incognito_enabled,false)=false
         or exists (
           select 1 from public.profile_likes l
           where l.from_user_id=sel.user_id and l.to_user_id=(select auth.uid())
         )
         or exists (
           select 1 from public.matches m
           where (m.user_a=sel.user_id and m.user_b=(select auth.uid()))
              or (m.user_b=sel.user_id and m.user_a=(select auth.uid()))
         )
       )
       and not exists (
         select 1 from public.user_blocks b
         where (b.blocker_id=sel.user_id and b.blocked_user_id=(select auth.uid()))
            or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=sel.user_id)
       )
     )
   )
   and (
    sel.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal')
    or (sel.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') and coalesce(ap.plan,'free') in ('plus','vip','premium'))
    or (sel.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') and coalesce(ap.plan,'free') in ('vip','premium'))
    or (sel.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') and ap.plan='premium')
    or (sel.skin_id='obsidian-diamond' and (public.is_amora_admin() or exists (
      select 1 from public.profile_skin_purchases psp
      where psp.user_id=sel.user_id and psp.skin_id='obsidian-diamond' and psp.status='successful'
    )))
   );
$function$;

revoke all on function private.get_amora_visible_profile_skin_selections(uuid[]) from public, anon, service_role;
grant usage on schema private to authenticated;
grant execute on function private.get_amora_visible_profile_skin_selections(uuid[]) to authenticated;

create or replace function public.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
returns table(user_id uuid, skin_id text)
language sql
stable
security invoker
set search_path = ''
as $function$
  select * from private.get_amora_visible_profile_skin_selections(p_user_ids);
$function$;
revoke all on function public.get_amora_visible_profile_skin_selections(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_skin_selections(uuid[]) to authenticated;


-- SOURCE: supabase/migrations/20261215213501_allow_incognito_profiles_to_liked_members.sql
-- SHA: 6d8f63e8d349455d9a5bd853d734d587dd42f544
drop policy if exists "Users can view discoverable member profiles" on public.profiles;

drop policy if exists "amora_feature_discover_profiles" on public.profiles;
create policy "amora_feature_discover_profiles"
on public.profiles for select to authenticated
using (
  id=(select auth.uid())
  or public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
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
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=profiles.id and b.blocked_user_id=(select auth.uid()))
         or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=profiles.id)
    )
  )
);


drop policy if exists "amora_maintenance_gate" on public.profiles;
create policy "amora_maintenance_gate"
on public.profiles for all to authenticated
using (
  public.is_amora_app_available()
  and (
    id=(select auth.uid())
    or public.is_amora_admin()
    or (
      public.is_amora_feature_enabled('discover_enabled')
      and is_discoverable=true
      and visibility in ('public','members')
      and (
        coalesce(incognito_enabled,false)=false
        or exists(select 1 from public.profile_likes l where l.from_user_id=profiles.id and l.to_user_id=(select auth.uid()))
        or exists(select 1 from public.matches m where (m.user_a=profiles.id and m.user_b=(select auth.uid())) or (m.user_b=profiles.id and m.user_a=(select auth.uid())))
      )
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id=profiles.id and b.blocked_user_id=(select auth.uid()))
           or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=profiles.id)
      )
    )
  )
)
with check (
  public.is_amora_app_available()
  and (id=(select auth.uid()) or public.is_amora_admin())
);


-- SOURCE: supabase/migrations/20261215213506_keep_initiated_incognito_likes_visible.sql
-- SHA: 575f51cb5e319228ff1cd2cc475c3225e23ba550
create or replace function public.get_amora_likes_received()
returns table(id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamptz)
language sql stable security definer set search_path to ''
as $function$
  select p.id,p.display_name,p.username,p.avatar_url,p.country,
         (s.id is not null) as is_super_like,l.created_at
  from public.profile_likes l
  join public.profiles p on p.id=l.from_user_id
  left join public.profile_super_likes s on s.from_user_id=l.from_user_id and s.to_user_id=l.to_user_id
  where public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and l.to_user_id=(select auth.uid())
    and p.is_discoverable=true
    and p.visibility in ('public','members')
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=l.from_user_id and b.blocked_user_id=(select auth.uid()))
         or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=l.from_user_id)
    )
  order by l.created_at desc limit 50;
$function$;


-- Passes use the same server-side eligibility contract as likes so a client
-- cannot hide arbitrary profile IDs or pass a member it was not allowed to see.
create or replace function public.send_amora_pass(p_to_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
begin
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if v_user is null then raise exception 'Please log in first.'; end if;
  if p_to_user_id is null or p_to_user_id = v_user then
    raise exception 'You cannot pass this profile.';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));

  if exists (
    select 1 from public.profile_passes p
    where p.from_user_id = v_user and p.to_user_id = p_to_user_id
  ) then
    return false;
  end if;
  if exists (
    select 1 from public.profile_likes l
    where l.from_user_id = v_user and l.to_user_id = p_to_user_id
  ) then
    raise exception 'You have already liked this member.';
  end if;
  if not exists (
    select 1 from public.get_amora_recommendations() r
    where r.id = p_to_user_id
  ) then
    raise exception 'This profile is not available for passing.';
  end if;

  insert into public.profile_passes(from_user_id,to_user_id)
  values (v_user,p_to_user_id)
  on conflict (from_user_id,to_user_id) do nothing;
  return found;
end;
$function$;
revoke all on function public.send_amora_pass(uuid) from public, anon, service_role;
grant execute on function public.send_amora_pass(uuid) to authenticated;
