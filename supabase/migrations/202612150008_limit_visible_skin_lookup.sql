-- Prevent the public profile-skin RPC from revealing private/non-discoverable users.
-- Members can always retrieve their own selected skin; other users require Discover visibility.
create or replace function public.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
returns table(user_id uuid,skin_id text)
language sql stable security definer set search_path=''
as $$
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
 where sel.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
   and (
     sel.user_id=(select auth.uid())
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
    or (sel.skin_id='obsidian-diamond' and exists (
      select 1 from public.profile_skin_purchases p
      where p.user_id=sel.user_id and p.skin_id='obsidian-diamond' and p.status='successful'
    ))
   );
$$;
revoke all on function public.get_amora_visible_profile_skin_selections(uuid[]) from public,anon;
grant execute on function public.get_amora_visible_profile_skin_selections(uuid[]) to authenticated;
