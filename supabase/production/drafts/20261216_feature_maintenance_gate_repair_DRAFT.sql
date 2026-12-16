-- AMORA GROUP 1 — FEATURE / MAINTENANCE GATE REPAIR
-- DRAFT ONLY. DO NOT RUN AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Source defect:
--   20261215213029_tighten_media_storage_policies.sql drops the storage gates.
--   20261215213416_remove_broad_feature_and_maintenance_rls_policies.sql drops
--   most public-table maintenance and feature restrictive policies.
-- Direct client operations remain, so RPC-only guards are not sufficient.
--
-- This revision is command-scoped. It intentionally does NOT block reads of
-- existing matches, Likes You / Super Likes, payment history, subscriptions,
-- or purchased skins merely because Discover/Premium is switched off.
--
-- Feature-owned data is gated for all commands:
--   Moments, communities, group dates, events and music shares.
-- Discover-related interaction writes are gated, but existing inbox reads remain:
--   profile_likes, profile_passes and profile_super_likes mutations only.
-- Matches are deliberately excluded: existing matches and conversations must
-- remain available when Discover is disabled.
-- Membership payment/subscription/skin purchase writes are gated, but SELECT
-- remains available to members under the existing owner/admin policies.
--
-- Storage:
--   Maintenance blocks mutations (not reads) in moments and chat-media buckets.
--   The Moments feature switch blocks all authenticated access to the Moments
--   bucket. Existing private bucket status and owner/folder policies are retained.
--   Avatar/profile-media and verification-selfie workflows are not gated here.
--
-- Preconditions before any execution:
--   1. Reconcile every table and policy against target catalog.
--   2. Confirm listed tables have RLS enabled and their expected permissive
--      member/admin policies exist. A restrictive policy only narrows access.
--   3. Confirm is_amora_app_available(), is_amora_admin(), and
--      is_amora_feature_enabled(text) are installed with reviewed definitions.
--   4. Confirm exact feature keys against amora_global_settings.
--   5. Confirm bucket IDs and existing object policies; moments and
--      verification-selfies must remain private.
--   6. Test all current direct client call sites and admin/service-role behavior
--      in an isolated database before any deployment.
--
-- Production currently lacks many feature tables and helper routines. This draft
-- skips absent tables but MUST be applied only after the required migration
-- dependencies are installed. A skipped table is not a validated feature.

begin;

do $$
declare
  item record;
  v_policy text;
  v_predicate text;
  v_sql text;
begin
  for item in
    select * from (values
      -- Discover interaction mutations only; retain inbox and match reads.
      ('profile_likes','discover_enabled','INSERT'),
      ('profile_likes','discover_enabled','UPDATE'),
      ('profile_likes','discover_enabled','DELETE'),
      ('profile_passes','discover_enabled','INSERT'),
      ('profile_passes','discover_enabled','UPDATE'),
      ('profile_passes','discover_enabled','DELETE'),
      ('profile_super_likes','discover_enabled','INSERT'),
      ('profile_super_likes','discover_enabled','UPDATE'),
      ('profile_super_likes','discover_enabled','DELETE'),

      -- Moments feature: all authenticated operations are gated.
      ('moments','moments_enabled','SELECT'),
      ('moments','moments_enabled','INSERT'),
      ('moments','moments_enabled','UPDATE'),
      ('moments','moments_enabled','DELETE'),
      ('moment_comments','moments_enabled','SELECT'),
      ('moment_comments','moments_enabled','INSERT'),
      ('moment_comments','moments_enabled','UPDATE'),
      ('moment_comments','moments_enabled','DELETE'),
      ('moment_likes','moments_enabled','SELECT'),
      ('moment_likes','moments_enabled','INSERT'),
      ('moment_likes','moments_enabled','UPDATE'),
      ('moment_likes','moments_enabled','DELETE'),

      -- Community feature: all operations.
      ('amora_communities','communities_enabled','SELECT'),
      ('amora_communities','communities_enabled','INSERT'),
      ('amora_communities','communities_enabled','UPDATE'),
      ('amora_communities','communities_enabled','DELETE'),
      ('amora_community_members','communities_enabled','SELECT'),
      ('amora_community_members','communities_enabled','INSERT'),
      ('amora_community_members','communities_enabled','UPDATE'),
      ('amora_community_members','communities_enabled','DELETE'),
      ('amora_community_posts','communities_enabled','SELECT'),
      ('amora_community_posts','communities_enabled','INSERT'),
      ('amora_community_posts','communities_enabled','UPDATE'),
      ('amora_community_posts','communities_enabled','DELETE'),

      -- Group dates and events: all operations.
      ('amora_group_dates','group_dates_enabled','SELECT'),
      ('amora_group_dates','group_dates_enabled','INSERT'),
      ('amora_group_dates','group_dates_enabled','UPDATE'),
      ('amora_group_dates','group_dates_enabled','DELETE'),
      ('amora_group_date_members','group_dates_enabled','SELECT'),
      ('amora_group_date_members','group_dates_enabled','INSERT'),
      ('amora_group_date_members','group_dates_enabled','UPDATE'),
      ('amora_group_date_members','group_dates_enabled','DELETE'),
      ('amora_events','events_enabled','SELECT'),
      ('amora_events','events_enabled','INSERT'),
      ('amora_events','events_enabled','UPDATE'),
      ('amora_events','events_enabled','DELETE'),
      ('amora_event_rsvps','events_enabled','SELECT'),
      ('amora_event_rsvps','events_enabled','INSERT'),
      ('amora_event_rsvps','events_enabled','UPDATE'),
      ('amora_event_rsvps','events_enabled','DELETE'),

      -- Music discovery: all operations.
      ('amora_music_shares','music_enabled','SELECT'),
      ('amora_music_shares','music_enabled','INSERT'),
      ('amora_music_shares','music_enabled','UPDATE'),
      ('amora_music_shares','music_enabled','DELETE'),

      -- Premium ledger/history remains readable; only mutations are gated.
      ('membership_payments','premium_memberships_enabled','INSERT'),
      ('membership_payments','premium_memberships_enabled','UPDATE'),
      ('membership_payments','premium_memberships_enabled','DELETE'),
      ('membership_subscriptions','premium_memberships_enabled','INSERT'),
      ('membership_subscriptions','premium_memberships_enabled','UPDATE'),
      ('membership_subscriptions','premium_memberships_enabled','DELETE'),
      ('profile_skin_purchases','premium_memberships_enabled','INSERT'),
      ('profile_skin_purchases','premium_memberships_enabled','UPDATE'),
      ('profile_skin_purchases','premium_memberships_enabled','DELETE')
    ) as flags(table_name, feature_key, command_name)
  loop
    if exists (
      select 1
      from pg_class c
      join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='public'
        and c.relname=item.table_name
        and c.relkind in ('r','p')
        and c.relrowsecurity
    ) then
      v_policy := 'amora_release_gate_'||item.table_name||'_'||lower(item.command_name);
      v_predicate := format(
        '(public.is_amora_admin() or (public.is_amora_app_available() and public.is_amora_feature_enabled(%L)))',
        item.feature_key
      );

      execute format('drop policy if exists %I on public.%I',v_policy,item.table_name);

      if item.command_name='SELECT' then
        v_sql := format(
          'create policy %I on public.%I as restrictive for select to authenticated using (%s)',
          v_policy,item.table_name,v_predicate
        );
      elsif item.command_name='INSERT' then
        v_sql := format(
          'create policy %I on public.%I as restrictive for insert to authenticated with check (%s)',
          v_policy,item.table_name,v_predicate
        );
      elsif item.command_name='UPDATE' then
        v_sql := format(
          'create policy %I on public.%I as restrictive for update to authenticated using (%s) with check (%s)',
          v_policy,item.table_name,v_predicate,v_predicate
        );
      elsif item.command_name='DELETE' then
        v_sql := format(
          'create policy %I on public.%I as restrictive for delete to authenticated using (%s)',
          v_policy,item.table_name,v_predicate
        );
      end if;

      execute v_sql;
    end if;
  end loop;
end;
$$;

-- During maintenance, stop writes/deletes to Moments and chat media, but retain
-- reads of existing content so a maintenance window does not erase access to
-- existing conversations or already-uploaded Moments. These are restrictive
-- policies and do not grant object access by themselves.
drop policy if exists amora_release_maintenance_insert_storage on storage.objects;
create policy amora_release_maintenance_insert_storage on storage.objects
  as restrictive for insert to authenticated
  with check (
    bucket_id not in ('moments','chat-media')
    or public.is_amora_app_available()
  );

drop policy if exists amora_release_maintenance_update_storage on storage.objects;
create policy amora_release_maintenance_update_storage on storage.objects
  as restrictive for update to authenticated
  using (
    bucket_id not in ('moments','chat-media')
    or public.is_amora_app_available()
  )
  with check (
    bucket_id not in ('moments','chat-media')
    or public.is_amora_app_available()
  );

drop policy if exists amora_release_maintenance_delete_storage on storage.objects;
create policy amora_release_maintenance_delete_storage on storage.objects
  as restrictive for delete to authenticated
  using (
    bucket_id not in ('moments','chat-media')
    or public.is_amora_app_available()
  );

-- The Moments feature switch blocks authenticated access to that bucket, while
-- leaving all other buckets' policies untouched.
drop policy if exists amora_release_moments_feature_gate_storage on storage.objects;
create policy amora_release_moments_feature_gate_storage on storage.objects
  as restrictive for all to authenticated
  using (
    bucket_id <> 'moments'
    or public.is_amora_admin()
    or (public.is_amora_app_available()
        and public.is_amora_feature_enabled('moments_enabled'))
  )
  with check (
    bucket_id <> 'moments'
    or public.is_amora_admin()
    or (public.is_amora_app_available()
        and public.is_amora_feature_enabled('moments_enabled'))
  );

commit;

-- REQUIRED VALIDATION MATRIX (isolated test DB only):
-- 1. Discover disabled: existing match and Likes You/Super Likes SELECT still work;
--    new like/pass/super-like mutations fail.
-- 2. Moments disabled: authenticated Moments bucket/table reads and writes fail.
-- 3. Communities, group dates, events and music disabled: matching table operations
--    fail; when enabled, existing owner/member policies still determine row access.
-- 4. Premium disabled: member payment/subscription/skin purchase history remains
--    readable, while direct writes remain denied by the combined policies/grants.
-- 5. Maintenance on: Moments/chat-media mutations fail, existing media reads remain;
--    avatar/profile-media/verification-selfie workflows remain unchanged.
-- 6. Confirm moments and verification-selfies remain private and no policy grants
--    public access.
-- 7. Confirm no duplicate permissive policies widen access around restrictive
--    policies; inspect pg_policies and effective grants.
-- 8. Test every direct client call site, plus admin and service_role behavior.
