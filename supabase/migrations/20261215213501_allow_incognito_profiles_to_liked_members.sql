drop policy if exists "Users can view discoverable member profiles" on public.profiles;
create policy "Users can view discoverable member profiles"
on public.profiles for select to authenticated
using (
  id=(select auth.uid())
  or (
    is_discoverable=true
    and visibility in ('public','members')
    and (
      coalesce(incognito_enabled,false)=false
      or exists(select 1 from public.profile_likes l where l.from_user_id=profiles.id and l.to_user_id=(select auth.uid()))
      or exists(select 1 from public.matches m where (m.user_a=profiles.id and m.user_b=(select auth.uid())) or (m.user_b=profiles.id and m.user_a=(select auth.uid())))
    )
  )
);

drop policy if exists "amora_feature_discover_profiles" on public.profiles;
create policy "amora_feature_discover_profiles"
on public.profiles for select to authenticated
using (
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
      is_discoverable=true
      and visibility in ('public','members')
      and (
        coalesce(incognito_enabled,false)=false
        or exists(select 1 from public.profile_likes l where l.from_user_id=profiles.id and l.to_user_id=(select auth.uid()))
        or exists(select 1 from public.matches m where (m.user_a=profiles.id and m.user_b=(select auth.uid())) or (m.user_b=profiles.id and m.user_a=(select auth.uid())))
      )
    )
  )
)
with check (
  public.is_amora_app_available()
  and (id=(select auth.uid()) or public.is_amora_admin())
);
