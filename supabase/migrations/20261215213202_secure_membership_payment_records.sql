drop policy if exists "amora_feature_premium_memberships_enabled" on public.membership_payments;
drop policy if exists "amora_maintenance_gate" on public.membership_payments;
drop policy if exists "amora_feature_premium_memberships_enabled" on public.membership_subscriptions;
drop policy if exists "amora_maintenance_gate" on public.membership_subscriptions;
drop policy if exists "amora_feature_premium_memberships_enabled" on public.profile_skin_purchases;
drop policy if exists "amora_maintenance_gate" on public.profile_skin_purchases;
drop policy if exists "amora_maintenance_gate" on public.profile_skin_selections;
drop policy if exists "amora_maintenance_gate" on public.member_entitlement_usage;

create policy "Amora admins can read all membership payments"
on public.membership_payments for select
to authenticated using (is_amora_admin());

create policy "Amora admins can read all membership subscriptions"
on public.membership_subscriptions for select
to authenticated using (is_amora_admin());

create policy "Amora admins can read all skin purchases"
on public.profile_skin_purchases for select
to authenticated using (is_amora_admin());
