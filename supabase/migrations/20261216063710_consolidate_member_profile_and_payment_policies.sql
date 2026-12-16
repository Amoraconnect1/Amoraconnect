-- Consolidate duplicate SELECT policies so admin/member access is explicit.
drop policy if exists "Amora admins can read all membership payments" on public.membership_payments;
drop policy if exists "Members can read their own payments" on public.membership_payments;
create policy "Members and admins can read membership payments"
on public.membership_payments for select to authenticated
using (public.is_amora_admin() or user_id = (select auth.uid()));

drop policy if exists "Amora admins can read all membership subscriptions" on public.membership_subscriptions;
drop policy if exists "Members can read their own subscriptions" on public.membership_subscriptions;
create policy "Members and admins can read membership subscriptions"
on public.membership_subscriptions for select to authenticated
using (public.is_amora_admin() or user_id = (select auth.uid()));

drop policy if exists "Amora admins can read all skin purchases" on public.profile_skin_purchases;
drop policy if exists "Users can view their own skin purchases" on public.profile_skin_purchases;
create policy "Members and admins can read skin purchases"
on public.profile_skin_purchases for select to authenticated
using (public.is_amora_admin() or user_id = (select auth.uid()));

-- Keep profile visibility in one SELECT policy so maintenance and Discover
-- feature flags cannot be bypassed by another permissive policy.
drop policy if exists "amora_maintenance_gate" on public.profiles;
drop policy if exists "Users can view discoverable member profiles" on public.profiles;
drop policy if exists "amora_feature_discover_profiles" on public.profiles;
drop policy if exists "Users can update their own profile" on public.profiles;

create policy "Members can read permitted profiles"
on public.profiles for select to authenticated
using (
  id = (select auth.uid())
  or public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
    and is_discoverable = true
    and visibility = any (array['public','members']::text[])
    and (
      coalesce(incognito_enabled,false) = false
      or exists (
        select 1 from public.profile_likes l
        where l.from_user_id = profiles.id
          and l.to_user_id = (select auth.uid())
      )
      or exists (
        select 1 from public.matches m
        where (m.user_a = profiles.id and m.user_b = (select auth.uid()))
           or (m.user_b = profiles.id and m.user_a = (select auth.uid()))
      )
    )
  )
);

create policy "Members can update own profile and admins can update profiles"
on public.profiles for update to authenticated
using (
  public.is_amora_app_available()
  and (id = (select auth.uid()) or public.is_amora_admin())
)
with check (
  public.is_amora_app_available()
  and (id = (select auth.uid()) or public.is_amora_admin())
);
