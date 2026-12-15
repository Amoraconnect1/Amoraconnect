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
         m.relationship_intention,
         m.preferred_intentions,
         m.preferred_min_age,
         m.preferred_max_age,
         l.latitude as candidate_latitude,
         l.longitude as candidate_longitude,
         coalesce(l.share_approximate, false) as candidate_shares_location
  from public.profiles p
  left join public.member_match_profiles m on m.user_id = p.id
  left join public.member_discovery_locations l on l.user_id = p.id
  cross join me
  where p.id <> (select auth.uid())
    and p.is_discoverable = true
    and p.visibility in ('public','members')
    and (m.gender is null or m.gender = any(me.preferred_genders))
    and (me.gender is null or m.preferred_genders is null or me.gender = any(m.preferred_genders))
    and (m.birth_date is null or (extract(year from age(current_date, m.birth_date))::integer
         between me.preferred_min_age and me.preferred_max_age))
    and (me.my_age is null or m.birth_date is null or
         me.my_age between coalesce(m.preferred_min_age, 18) and coalesce(m.preferred_max_age, 99))
    and (
      me.preferred_max_distance_km is null
      or l.latitude is null or l.longitude is null
      or me.my_latitude is null or me.my_longitude is null
      or not me.my_shares_location or not coalesce(l.share_approximate, false)
      or (
        6371.0 * acos(least(1.0, greatest(-1.0,
          sin(radians(me.my_latitude)) * sin(radians(l.latitude)) +
          cos(radians(me.my_latitude)) * cos(radians(l.latitude)) *
          cos(radians(l.longitude - me.my_longitude))
        ))) <= me.preferred_max_distance_km
      )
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
    md5(s.id::text || current_date::text || (select auth.uid())::text)) as recommendation_rank
  from scored s
)
select r.id, r.username, r.display_name, r.bio, r.avatar_url, r.country, r.is_verified,
       coalesce(r.score,0), coalesce(r.common_interests,'{}'::text[]),
       coalesce(r.reasons,'{}'::text[]), r.recommendation_rank <= 5, r.gender, r.age
from ranked r
order by coalesce(r.score,0) desc, r.recommendation_rank;
$function$;

revoke all on function public.get_amora_recommendations() from public, anon;
grant execute on function public.get_amora_recommendations() to authenticated;