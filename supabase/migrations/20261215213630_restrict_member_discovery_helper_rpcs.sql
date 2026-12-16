create or replace function public.get_amora_boosted_profile_ids()
returns table(user_id uuid)
language sql stable security definer set search_path to ''
as $function$
  select distinct b.user_id
  from public.amora_profile_boosts b
  join public.profiles p on p.id=b.user_id
  where (select auth.uid()) is not null
    and public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and b.starts_at<=now() and b.ends_at>now()
    and p.is_discoverable=true
    and coalesce(p.incognito_enabled,false)=false
    and p.visibility in ('public','members')
    and b.user_id<>(select auth.uid())
    and not exists (
      select 1 from public.user_blocks x
      where (x.blocker_id=b.user_id and x.blocked_user_id=(select auth.uid()))
         or (x.blocker_id=(select auth.uid()) and x.blocked_user_id=b.user_id)
    )
    and not exists(select 1 from public.profile_likes l where l.from_user_id=(select auth.uid()) and l.to_user_id=b.user_id)
    and not exists(select 1 from public.profile_passes x where x.from_user_id=(select auth.uid()) and x.to_user_id=b.user_id);
$function$;

revoke execute on function public.get_amora_boosted_profile_ids() from public, anon;
grant execute on function public.get_amora_boosted_profile_ids() to authenticated;

revoke execute on function public.get_amora_visible_profile_memberships(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_memberships(uuid[]) to authenticated;

revoke execute on function public.get_amora_visible_profile_skin_selections(uuid[]) from public, anon;
grant execute on function public.get_amora_visible_profile_skin_selections(uuid[]) to authenticated;
