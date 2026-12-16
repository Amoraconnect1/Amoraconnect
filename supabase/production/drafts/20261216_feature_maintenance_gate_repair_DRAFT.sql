-- AMORA GROUP 1 — FEATURE / MAINTENANCE GATE REPAIR
-- DRAFT ONLY. DO NOT RUN AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Source defect:
--   20261215213029_tighten_media_storage_policies.sql drops both storage gates.
--   20261215213416_remove_broad_feature_and_maintenance_rls_policies.sql drops
--   most public-table maintenance and feature restrictive policies.
-- Direct client table operations remain in use, so RPC-only guards are not enough.
--
-- Design:
--   * Apply restrictive policies only to feature-owned tables, not every public table.
--   * Admins retain feature/maintenance bypass as in the source contract.
--   * Members retain owner-profile and essential account access; profiles are not
--     included in this table loop because the source retains a separate profile policy.
--   * service_role bypass behavior is unchanged.
--   * Storage maintenance is scoped to Moments and chat-media buckets; profile/avatar
--     and verification-selfie workflows remain available during maintenance.
--   * Moments also receives its own feature-off gate.
--   * Missing tables are skipped so this can be reconciled to production's older
--     baseline; skipping is NOT proof that a feature is ready for production.
--
-- Preconditions before any execution:
--   1. Reconcile every table name and policy against production's actual catalog.
--   2. Confirm every listed table has RLS enabled and the expected member/admin
--      permissive policies already exist.
--   3. Confirm public.is_amora_app_available(), public.is_amora_admin(), and
--      public.is_amora_feature_enabled(text) have the reviewed definitions.
--   4. Confirm bucket IDs and storage access policies; keep moments private.
--   5. Test each direct client read/write path with feature enabled/disabled,
--      maintenance on/off, member owner/non-owner, admin, anon and service role.
--
-- This draft intentionally does not recreate blanket policies on all public tables.

begin;

do $$
declare
  item record;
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
    ) as flags(table_name, feature_key)
  loop
    if exists (
      select 1
      from pg_class c
      join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='public'
        and c.relname=item.table_name
        and c.relkind='r'
        and c.relrowsecurity
    ) then
      execute format(
        'drop policy if exists amora_release_gate_%I on public.%I',
        item.table_name, item.table_name
      );
      execute format(
        'create policy %I on public.%I as restrictive for all to authenticated using (public.is_amora_admin() or (public.is_amora_app_available() and public.is_amora_feature_enabled(%L))) with check (public.is_amora_admin() or (public.is_amora_app_available() and public.is_amora_feature_enabled(%L)))',
        'amora_release_gate_'||item.table_name,
        item.table_name,
        item.feature_key,
        item.feature_key
      );
    end if;
  end loop;
end;
$$;

-- Apply only to authenticated access through the Moments bucket. Existing
-- per-object owner/folder policies remain responsible for object ownership.
drop policy if exists amora_release_maintenance_gate_storage on storage.objects;
create policy amora_release_maintenance_gate_storage on storage.objects
  as restrictive for all to authenticated
  using (
    bucket_id not in ('moments','chat-media')
    or public.is_amora_app_available()
  )
  with check (
    bucket_id not in ('moments','chat-media')
    or public.is_amora_app_available()
  );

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

-- REQUIRED VALIDATION MATRIX (run only in isolated test database):
-- 1. For each feature table above: enabled allows the intended existing owner/member
--    operations; disabled denies them; admin bypass works.
-- 2. Maintenance blocks feature table operations for members, but does not break
--    auth/session refresh or owner profile access.
-- 3. Moments and chat-media bucket operations are blocked during maintenance;
--    avatars, profile-media and verification-selfies remain available.
-- 4. Moments bucket operations are also blocked when moments_enabled is false.
-- 5. Confirm moments and verification-selfies buckets remain private and no policy
--    grants public access.
-- 6. Confirm no duplicate permissive policies widen access around these restrictive
--    policies; inspect pg_policies and effective grants.
-- 7. Test all current direct client call sites, not just RPC calls.
