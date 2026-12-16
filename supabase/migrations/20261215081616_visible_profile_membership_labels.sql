create or replace function public.get_amora_visible_profile_memberships(p_user_ids uuid[])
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
  where public.is_amora_app_available()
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
revoke all on function public.get_amora_visible_profile_memberships(uuid[]) from public;
grant execute on function public.get_amora_visible_profile_memberships(uuid[]) to authenticated;
