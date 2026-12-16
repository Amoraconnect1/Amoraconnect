drop policy if exists "Members view visible profile galleries" on public.member_profile_gallery;
create policy "Members view visible profile galleries"
on public.member_profile_gallery for select to authenticated
using (
  user_id = (select auth.uid())
  or exists (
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
  )
);

drop policy if exists "Members view visible public profile details" on public.member_profile_public_details;
create policy "Members view visible public profile details"
on public.member_profile_public_details for select to authenticated
using (
  user_id = (select auth.uid())
  or exists (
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

create or replace function public.get_amora_visible_profile_memberships(p_user_ids uuid[])
returns table(user_id uuid, plan text)
language sql stable security definer set search_path to ''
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
        p.is_discoverable=true and p.visibility in ('public','members')
        and (
          coalesce(p.incognito_enabled,false)=false
          or exists(select 1 from public.profile_likes l where l.from_user_id=ap.user_id and l.to_user_id=(select auth.uid()))
          or exists(select 1 from public.matches m where (m.user_a=ap.user_id and m.user_b=(select auth.uid())) or (m.user_b=ap.user_id and m.user_a=(select auth.uid())))
        )
      )
    );
$function$;

create or replace function public.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
returns table(user_id uuid, skin_id text)
language sql stable security definer set search_path to ''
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
       p.is_discoverable=true and p.visibility in ('public','members')
       and (
         coalesce(p.incognito_enabled,false)=false
         or exists(select 1 from public.profile_likes l where l.from_user_id=sel.user_id and l.to_user_id=(select auth.uid()))
         or exists(select 1 from public.matches m where (m.user_a=sel.user_id and m.user_b=(select auth.uid())) or (m.user_b=sel.user_id and m.user_a=(select auth.uid())))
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
