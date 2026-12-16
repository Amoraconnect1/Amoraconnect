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
