-- Give verified owner administrators Premium entitlements without payment,
-- and preserve owner preview access when a public feature is disabled.
begin;
CREATE OR REPLACE FUNCTION public.amora_current_membership_plan()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when public.is_amora_admin() then 'premium' else coalesce((
    select s.plan
    from public.membership_subscriptions s
    where s.user_id = (select auth.uid())
      and s.status = 'active'
      and (s.current_period_start is null or s.current_period_start <= now())
      and (s.current_period_end is null or s.current_period_end > now())
    order by s.current_period_end desc nulls first, s.created_at desc
    limit 1
  ), 'free') end;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_boosted_profile_ids()
 RETURNS TABLE(user_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct b.user_id
  from public.amora_profile_boosts b
  join public.profiles p on p.id = b.user_id
  where public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled')) and b.starts_at <= now() and b.ends_at > now()
    and p.is_discoverable = true and p.visibility in ('public','members')
    and b.user_id <> (select auth.uid())
    and not exists (
      select 1 from public.user_blocks x
      where (x.blocker_id = b.user_id and x.blocked_user_id = (select auth.uid()))
         or (x.blocker_id = (select auth.uid()) and x.blocked_user_id = b.user_id)
    )
    and not exists (select 1 from public.profile_likes l where l.from_user_id = (select auth.uid()) and l.to_user_id = b.user_id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = b.user_id);
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_community_member_counts(p_community_ids uuid[])
 RETURNS TABLE(community_id uuid, member_count bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select m.community_id,count(*) from public.amora_community_members m
  join public.amora_communities c on c.id=m.community_id and c.is_active
  where auth.uid() is not null and public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('communities_enabled')) and m.community_id=any(coalesce(p_community_ids,'{}'::uuid[]))
  group by m.community_id;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_event_rsvp_counts(p_event_ids uuid[])
 RETURNS TABLE(event_id uuid, going_count bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select r.event_id,count(*)::bigint
  from public.amora_event_rsvps r
  join public.amora_events e on e.id=r.event_id
  where auth.uid() is not null
    and public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('events_enabled'))
    and r.status='going'
    and e.status='planned'
    and e.starts_at>now()
    and r.event_id = any(coalesce(p_event_ids,'{}'::uuid[]))
  group by r.event_id;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_likes_received()
 RETURNS TABLE(id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.id, p.display_name, p.username, p.avatar_url, p.country,
         (s.id is not null) as is_super_like, l.created_at
  from public.profile_likes l
  join public.profiles p on p.id = l.from_user_id
  left join public.profile_super_likes s on s.from_user_id = l.from_user_id and s.to_user_id = l.to_user_id
  where public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and l.to_user_id = (select auth.uid())
    and p.is_discoverable = true and p.visibility in ('public','members')
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = l.from_user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.from_user_id))
  order by l.created_at desc limit 50;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_nearby(p_radius_km integer DEFAULT 50)
 RETURNS TABLE(id uuid, display_name text, username text, avatar_url text, country text, distance_km integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with mine as (
    select latitude, longitude from public.member_discovery_locations where user_id = (select auth.uid()) and public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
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
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_recommendations()
 RETURNS TABLE(id uuid, username text, display_name text, bio text, avatar_url text, country text, is_verified boolean, compatibility_score integer, shared_interests text[], match_reasons text[], is_daily_pick boolean, gender text, age integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
with me as (
  select * from public.member_match_profiles where user_id = (select auth.uid()) and public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
), candidates as (
  select p.id, p.username, p.display_name, p.bio, p.avatar_url, p.country, p.is_verified,
         coalesce(m.interests, '{}'::text[]) as interests,
         coalesce(m.lifestyle_tags, '{}'::text[]) as lifestyle_tags,
         coalesce(m.personality_answers, '{}'::jsonb) as personality_answers,
         m.gender,
         case when m.birth_date is null then null else extract(year from age(current_date, m.birth_date))::integer end as age,
         m.relationship_intention,
         m.preferred_intentions
  from public.profiles p
  left join public.member_match_profiles m on m.user_id = p.id
  cross join me
  where p.id <> (select auth.uid())
    and p.is_discoverable = true
    and p.visibility in ('public','members')
    and (m.gender is null or m.gender = any(me.preferred_genders))
    and (me.gender is null or m.preferred_genders is null or me.gender = any(m.preferred_genders))
    and not exists (select 1 from public.profile_likes l where l.from_user_id = (select auth.uid()) and l.to_user_id = p.id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = p.id)
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = (select auth.uid()) and b.blocked_user_id = p.id) or (b.blocker_id = p.id and b.blocked_user_id = (select auth.uid())))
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
  select s.*, row_number() over(order by coalesce(s.score,0) desc, md5(s.id::text || current_date::text || (select auth.uid())::text)) as recommendation_rank
  from scored s
)
select r.id, r.username, r.display_name, r.bio, r.avatar_url, r.country, r.is_verified,
       coalesce(r.score,0), coalesce(r.common_interests,'{}'::text[]), coalesce(r.reasons,'{}'::text[]), r.recommendation_rank <= 5, r.gender, r.age
from ranked r
order by coalesce(r.score,0) desc, r.recommendation_rank;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
 RETURNS TABLE(user_id uuid, skin_id text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 left join active_plans ap on ap.user_id=sel.user_id
 where public.is_amora_app_available()
   and sel.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
   and (
     sel.user_id=(select auth.uid())
     or public.is_amora_admin()
     or (
       public.is_amora_feature_enabled('discover_enabled')
       and exists (
        select 1 from public.profiles p
        where p.id=sel.user_id
          and p.is_discoverable=true
          and p.visibility=any(array['public','members']::text[])
       )
     )
   )
   and (
    sel.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal')
    or (sel.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') and coalesce(ap.plan,'free') in ('plus','vip','premium'))
    or (sel.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') and coalesce(ap.plan,'free') in ('vip','premium'))
    or (sel.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') and ap.plan='premium')
    or (sel.skin_id='obsidian-diamond' and (public.is_amora_admin() or exists (
      select 1 from public.profile_skin_purchases p
      where p.user_id=sel.user_id and p.skin_id='obsidian-diamond' and p.status='successful'
    )))
   );
$function$;

CREATE OR REPLACE FUNCTION public.select_amora_profile_skin(p_skin_id text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_plan text;
  v_allowed boolean := false;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if (select auth.uid()) is null then raise exception 'Please log in first.'; end if;
  if p_skin_id = 'obsidian-diamond' then
    select public.is_amora_admin() or exists (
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
$function$;
commit;
