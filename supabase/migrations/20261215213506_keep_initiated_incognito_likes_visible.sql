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
