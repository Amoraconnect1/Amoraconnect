-- AMORA GROUP 1 / GROUP 8 — RESTORE ORIGINAL TIER-BASED SKIN ENTITLEMENTS
-- DRAFT ONLY. DO NOT EXECUTE AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Product rule: profile skins are included with Free/Plus/VIP/Premium tiers.
-- Obsidian Diamond is a Premium-included skin, NOT a separate KSh 70 add-on.
-- Keep profile_skin_purchases rows only as historical payment audit data.
--
-- Preconditions:
--   1. P00 admin/feature helper foundation is installed on isolated staging.
--   2. public.amora_current_membership_plan() exists and is tested.
--   3. membership_subscriptions and profile_skin_selections are present.
--   4. Update client/UI and payment initializer to the tier-based model.
--
-- This draft changes entitlement checks only; it does not delete historic
-- purchase rows or change payment webhook reconciliation.

begin;

create or replace function public.enforce_profile_skin_membership()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
  v_plan text := 'free';
  v_allowed boolean := false;
begin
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
    when new.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial','obsidian-diamond') then v_plan = 'premium'
    else false
  end;

  if not v_allowed then
    raise exception 'This profile skin is not included with your active membership.';
  end if;
  new.updated_at := now();
  return new;
end;
$function$;

create or replace function public.select_amora_profile_skin(p_skin_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_plan text;
  v_allowed boolean := false;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if (select auth.uid()) is null then
    raise exception 'Please log in first.';
  end if;

  v_plan := public.amora_current_membership_plan();
  v_allowed := case
    when p_skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal') then true
    when p_skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') then v_plan in ('plus','vip','premium')
    when p_skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') then v_plan in ('vip','premium')
    when p_skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial','obsidian-diamond') then v_plan = 'premium'
    else false
  end;

  if not v_allowed then
    raise exception 'This profile skin is not included with your active membership.';
  end if;

  insert into public.profile_skin_selections(user_id,skin_id,updated_at)
  values ((select auth.uid()),p_skin_id,now())
  on conflict (user_id) do update
    set skin_id = excluded.skin_id, updated_at = now();
end;
$function$;

create or replace function public.amora_is_active_speed_date_peer(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select p_user_id is not null
    and p_user_id <> (select auth.uid())
    and exists (
      select 1
      from public.amora_speed_date_sessions s
      where s.status='active'
        and s.starts_at<=now()
        and s.ends_at>now()
        and (
          (s.participant_a=(select auth.uid()) and s.participant_b=p_user_id)
          or (s.participant_b=(select auth.uid()) and s.participant_a=p_user_id)
        )
    );
$function$;
revoke all on function public.amora_is_active_speed_date_peer(uuid) from public, anon;
grant execute on function public.amora_is_active_speed_date_peer(uuid) to authenticated;

create or replace function public.amora_is_shared_community_member(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select p_user_id is not null
    and p_user_id <> (select auth.uid())
    and public.is_amora_feature_enabled('communities_enabled')
    and exists (
      select 1
      from public.amora_community_members mine
      join public.amora_community_members theirs on theirs.community_id=mine.community_id
      where mine.user_id=(select auth.uid())
        and theirs.user_id=p_user_id
    );
$function$;
revoke all on function public.amora_is_shared_community_member(uuid) from public, anon;
grant execute on function public.amora_is_shared_community_member(uuid) to authenticated;

create or replace function public.amora_is_shared_group_date_member(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select p_user_id is not null
    and p_user_id <> (select auth.uid())
    and public.is_amora_feature_enabled('group_dates_enabled')
    and exists (
      select 1
      from public.amora_group_date_members mine
      join public.amora_group_date_members theirs on theirs.group_date_id=mine.group_date_id
      where mine.user_id=(select auth.uid()) and mine.status='accepted'
        and theirs.user_id=p_user_id and theirs.status='accepted'
    );
$function$;
revoke all on function public.amora_is_shared_group_date_member(uuid) from public, anon;
grant execute on function public.amora_is_shared_group_date_member(uuid) to authenticated;

create or replace function public.amora_is_shared_event_attendee(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select p_user_id is not null
    and p_user_id <> (select auth.uid())
    and public.is_amora_feature_enabled('events_enabled')
    and exists (
      select 1
      from public.amora_event_rsvps mine
      join public.amora_event_rsvps theirs on theirs.event_id=mine.event_id
      where mine.user_id=(select auth.uid()) and mine.status in ('going','interested')
        and theirs.user_id=p_user_id and theirs.status in ('going','interested')
    );
$function$;
revoke all on function public.amora_is_shared_event_attendee(uuid) from public, anon;
grant execute on function public.amora_is_shared_event_attendee(uuid) to authenticated;

create or replace function public.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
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
  where public.is_amora_app_available()
    and sel.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
    and (
      sel.user_id=(select auth.uid())
      or public.is_amora_admin()
      or (
        not public.are_users_blocked(sel.user_id,(select auth.uid()))
        and (
          (
            public.is_amora_feature_enabled('discover_enabled')
            and p.is_discoverable=true and p.visibility in ('public','members')
            and (
              coalesce(p.incognito_enabled,false)=false
              or exists(select 1 from public.profile_likes l where l.from_user_id=sel.user_id and l.to_user_id=(select auth.uid()))
              or exists(select 1 from public.matches m where (m.user_a=sel.user_id and m.user_b=(select auth.uid())) or (m.user_b=sel.user_id and m.user_a=(select auth.uid())))
            )
          )
          or exists(select 1 from public.profile_likes l where l.from_user_id=sel.user_id and l.to_user_id=(select auth.uid()))
          or exists(select 1 from public.matches m where (m.user_a=sel.user_id and m.user_b=(select auth.uid())) or (m.user_b=sel.user_id and m.user_a=(select auth.uid())))
          or public.amora_is_active_speed_date_peer(sel.user_id)
          or public.amora_is_shared_community_member(sel.user_id)
          or public.amora_is_shared_group_date_member(sel.user_id)
          or public.amora_is_shared_event_attendee(sel.user_id)
        )
      )
    )
    and (
      sel.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal')
      or (sel.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') and coalesce(ap.plan,'free') in ('plus','vip','premium'))
      or (sel.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') and coalesce(ap.plan,'free') in ('vip','premium'))
      or (sel.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial','obsidian-diamond') and ap.plan='premium')
    );
$function$;

revoke all on function public.enforce_profile_skin_membership() from public, anon, authenticated;
revoke all on function public.select_amora_profile_skin(text) from public, anon;
grant execute on function public.select_amora_profile_skin(text) to authenticated;
revoke all on function public.get_amora_visible_profile_skin_selections(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_skin_selections(uuid[]) to authenticated;

commit;

-- REQUIRED STAGING TESTS:
-- 1. Free can select only the six free skins.
-- 2. Plus can select Plus skins; VIP can select Plus and VIP skins.
-- 3. Premium can select all tiers, including Obsidian Diamond.
-- 4. Obsidian Diamond cannot be selected by a Free/Plus/VIP user without Premium.
-- 5. The trigger independently rejects direct table upserts outside the plan tier.
-- 6. Visible skin lookup shows Obsidian only for active Premium users; admin visibility does not bypass the skin-tier entitlement.
-- 7. Expired Premium period removes access and falls back to Classic Crown.
-- 8. Existing profile_skin_purchases rows remain unchanged as historical records.
-- 9. Direct member INSERT/UPDATE to profile_skin_selections remains revoked;
--    only the guarded selection RPC is executable by authenticated users.
