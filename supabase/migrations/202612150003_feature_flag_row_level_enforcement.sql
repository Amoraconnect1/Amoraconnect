-- Enforce feature switches in Postgres RLS, not only in client-side navigation.
-- Owner accounts retain access for administration; service_role Edge Functions bypass RLS.
begin;

create or replace function public.is_amora_feature_enabled(p_feature text)
returns boolean
language sql stable security definer set search_path=''
as $$
 select case
  when p_feature not in (
   'discover_enabled','moments_enabled','communities_enabled',
   'group_dates_enabled','events_enabled','music_enabled',
   'premium_memberships_enabled'
  ) then false
  else coalesce((
   select s.setting_value from public.amora_global_settings s
   where s.setting_key=p_feature
  ),true)
 end;
$$;
revoke all on function public.is_amora_feature_enabled(text) from public,anon;
grant execute on function public.is_amora_feature_enabled(text) to authenticated,service_role;

-- Discover: member profile rows remain visible to their owner, but other profiles
-- and all discover/matching actions are disabled when Discover is switched off.
drop policy if exists amora_feature_discover_profiles on public.profiles;
create policy amora_feature_discover_profiles on public.profiles
 as restrictive for select to authenticated
 using (
  id=(select auth.uid())
  or public.is_amora_admin()
  or public.is_amora_feature_enabled('discover_enabled')
 );

do $$
declare item record;
begin
 for item in
  select * from (values
   ('profile_likes','discover_enabled'),
   ('profile_passes','discover_enabled'),
   ('profile_super_likes','discover_enabled'),
   ('matches','discover_enabled'),
   ('moments','moments_enabled'),
   ('moment_comments','moments_enabled'),
   ('moment_likes','moments_enabled'),
   ('amora_communities','communities_enabled'),
   ('amora_community_members','communities_enabled'),
   ('amora_community_posts','communities_enabled'),
   ('amora_group_dates','group_dates_enabled'),
   ('amora_group_date_members','group_dates_enabled'),
   ('amora_events','events_enabled'),
   ('amora_event_rsvps','events_enabled'),
   ('amora_music_shares','music_enabled'),
   ('membership_payments','premium_memberships_enabled'),
   ('membership_subscriptions','premium_memberships_enabled'),
   ('profile_skin_purchases','premium_memberships_enabled')
  ) as flags(table_name,feature_key)
 loop
  execute format('drop policy if exists %I on public.%I',
    'amora_feature_'||item.feature_key, item.table_name);
  execute format(
   'create policy %I on public.%I as restrictive for all to authenticated using (public.is_amora_admin() or public.is_amora_feature_enabled(%L)) with check (public.is_amora_admin() or public.is_amora_feature_enabled(%L))',
   'amora_feature_'||item.feature_key,item.table_name,item.feature_key,item.feature_key
  );
 end loop;
end;
$$;

commit;
