# AmoraConnect Group 2 — Auxiliary Draft Dependency and Ordering Map

**Prepared:** 2026-12-17  
**Purpose:** Reconcile auxiliary production-specific SQL drafts with the seven ordered candidate bundles.  
**Status:** Static dependency review only. No SQL was executed.

## 1. Non-negotiable order

1. Capture and review a fresh schema-only production catalog snapshot. Never replay development migration history or edit Supabase's migration ledger.
2. Apply the postgres-owned default-privilege hardening before creating any new public objects.
3. Apply candidate bundles 01–07 in their reviewed order, with the account-retention and payment safeguards prerequisites below reconciled into a single deterministic migration sequence.
4. Apply feature/security/Storage/Realtime/Edge-function support drafts only after their exact prerequisites exist.
5. Run the complete ordered sequence only in the disposable PostgreSQL rehearsal during Group 12. Managed Auth, Storage lifecycle, Realtime, Edge Functions and Paystack require separate final-phase checks.
6. Production remains unchanged until explicit owner approval.

## 2. Core candidate bundles

| Order | Draft | Key prerequisites / dependencies | Reconciliation note |
|---:|---|---|---|
| 1 | candidate_bundle_01 | Existing production profiles, messages, member_reports, Auth and existing admin baseline | Creates profile/messaging/safety foundations and admin predicate; adds member report review fields. |
| 2 | candidate_bundle_02 | Bundle 01; payment retention preflight must be reconciled first | Creates Moments/social features and notification event schema/producers; adds the captured_unapplied membership-payment status and null-owner processor guard. The account-retention draft owns the user_id FK change. |
| 3 | candidate_bundle_03 | Bundles 01–02 | Push preferences/subscriptions, support/admin tables and global settings compatibility. |
| 4 | candidate_bundle_04 | Bundles 01–03 | App/feature helpers, staff scopes and core RPC dependencies. |
| 5 | candidate_bundle_05 | Bundles 01–04 | Discover, matching, skin metadata and member-facing RPCs. |
| 6 | candidate_bundle_06 | Bundles 01–05 | Priority actions, Speed Dating and entitlement extensions. |
| 7 | candidate_bundle_07 | Bundles 01–06 | Moderation metadata, social content moderation, audit indexes and final triggers. |

## 3. Required pre-bundle and shared-table reconciliation

| Draft | Required position | Why / warning |
|---|---|---|
| 20261216_public_table_acl_default_privilege_hardening_DRAFT.sql | First, as postgres, after catalog capture and before new public objects | Hardens current and postgres-owned future-table API privileges. Supabase-reserved supabase_admin defaults cannot be altered by postgres. |
| 20261216_group_5_payment_attempt_safeguards_DRAFT.sql | After the existing production payment tables are confirmed; before account deletion retention and before deploying matching payment Edge Functions | Adds captured_unapplied allowlists, one-pending membership index and immutable skin-payment attempts. It does not change existing user_id FK delete actions. |
| 20261216_shared_profile_messaging_safety_foundation_DRAFT.sql | Reconcile into bundles 01, 02 and 07; do not apply blindly as an extra copy | It overlaps shared profile/message/Moment/report/priority columns and constraints. Merge only production-specific differences that are not already represented by the ordered bundles. |
| 20261216_safety_moderation_blocking_DRAFT.sql | After bundle 01 admin/report foundations and the required user_blocks/match objects; before account deletion retention if its report review contract is used | Adds report/block/unmatch workflow. Check function signatures against bundle 01 and staff-scope follow-ups before keeping both definitions. |
| 20261216_account_deletion_payment_retention_DRAFT.sql | After Group 5 payment safeguards and report moderation foundation; before bundle 02's membership payment FK/status reconciliation | Requires the production baseline CASCADE FKs, then makes membership_payments and profile_skin_purchases user_id nullable SET NULL and anonymizes member_reports before Auth deletion. Bundle 02 no longer repeats the membership_payments FK DDL; it retains the status allowlist and null-owner processor guard. The report-list override is temporarily owner-admin-only so the retention migration can run before bundle 02 without depending on the later staff-scope helper. The Group 11 staff-scope enforcement draft must reintroduce moderation-scoped access after bundle 04. |

## 4. Security, policy and client compatibility drafts

| Draft | Dependency / ordering |
|---|---|
| 20261216_existing_routine_reconciliation_DRAFT.sql | After bundle 01 trusted admin/user_blocks/global-settings foundations; before shared RLS reconciliation. Recheck exact routine signatures and effective grants. |
| 20261216_shared_rls_policy_reconciliation_DRAFT.sql | After bundle 04 app/feature helpers and routine reconciliation; after the final Moments/profile/message columns and moderation helpers exist. Remove old permissive policies deliberately because permissive policies OR together. |
| 20261217_api_role_privilege_hardening_DRAFT.sql | After the intended RPC-only write paths exist (bundles 04–07 and relevant safety RPCs); revoke direct writes only after client contracts no longer rely on them. |
| 20261216_message_rls_initplan_optimization_DRAFT.sql | After the final message table/RLS policy definition; merge its (select auth.uid()) optimizations into the canonical final policy rather than reapplying an older policy snapshot. |
| 20261216_feature_maintenance_gate_repair_DRAFT.sql | After all feature tables and app/feature helper RPCs exist; preferred command-scoped gate repair after review. |
| 20261216_direct_write_feature_maintenance_gates_DRAFT.sql | Older narrow INSERT-only patch. Do not apply alongside the broader feature_maintenance_gate_repair without a deliberate diff; it may be redundant or incomplete. |
| 20261216_speed_dating_feature_gate_drain_DRAFT.sql | After bundle 06 Speed Dating tables/functions and final feature helper definitions. It preserves existing sessions while draining new queue joins when Discover/maintenance is off. |
| 20261216_security_definer_search_path_hardening_DRAFT.sql | Do not apply wholesale after bundles 01–07 without signature-by-signature comparison; it can replace later function bodies. All final SECURITY DEFINER definitions must be reviewed for fixed search_path and explicit ACLs. |

## 5. Notifications, Realtime and Storage

| Draft | Dependency / ordering | Status note |
|---|---|---|
| 20261216_notifications_schema_compatibility_DRAFT.sql | Notification table before non-match producers | Its match_id nullability/type CHECK work is already included in bundle 02; treat as superseded unless a specific production delta is absent. |
| 20261216_notification_type_constraint_compatibility_DRAFT.sql | Would otherwise run before bundle 02 producers | Overlaps bundle 02 notification schema compatibility; do not apply both as independent migrations. |
| 20261216_realtime_notifications_publication_DRAFT.sql | After bundle 02 notification schema and final recipient RLS policy | Requires supabase_realtime publication; publication workflow must be separately verified. |
| 20261216_storage_buckets_and_owner_policies_DRAFT.sql | After bundles 01–07, block helper, profile gallery/public details, verification/admin and chat relationship objects | Creates/configures profile-media, chat-media and verification-selfies with different privacy requirements; never make chat or verification media public. |
| 20261216_storage_account_deletion_inventory_DRAFT.sql | After Storage object policies, upload-lock helpers and account-deletion Edge Function contract | Service-role-only inventory for safe, paginated object cleanup; requires disposable Storage lifecycle rehearsal. |
| 20261217_push_subscription_atomic_save_DRAFT.sql | After bundle 03 push subscription table and unique endpoint index | Service-role-only atomic endpoint ownership; deploy only with matching Edge Function source and secrets. |
| 20261217_turn_credential_authorization_DRAFT.sql | After conversations, matches, user_blocks and app-availability helpers | TURN credentials remain server-issued, participant-scoped and rate-limited. |

## 6. Feature and admin auxiliary drafts added or reconciled on this branch

| Draft | Required prerequisites |
|---|---|
| 20261216_auth_signup_trigger_correction_DRAFT.sql | After bundle 01 profiles/private_user_details, case-insensitive username index and Auth trigger foundation; run only after final trigger signature/ACL review. |
| 20261216_group_5_renewal_expiry_DRAFT.sql | After payment safeguards, membership payment/subscription schema and final membership RPC signature. Replaces the payment processor function body; do not apply before the payment safeguards/status allowlist. |
| 20261217_moment_comment_deletion_DRAFT.sql | After bundle 02/07 moment_comments table, owner identity and moderation status schema. |
| 20261217_community_post_owner_delete_DRAFT.sql | After bundle 02/07 community post schema and moderation policies. |
| 20261217_event_waitlist_DRAFT.sql | After bundle 02 events, RSVP schema, notification event_id and event_rsvp trigger. Replaces RSVP/leave RPCs and adds waitlist state/index; review trigger interactions. |
| 20261217_admin_staff_scope_enforcement_DRAFT.sql | After bundle 04 staff permission helpers/tables and bundle 07 moderation/verification objects. |
| 20261217_social_content_reporting_DRAFT.sql | After communities/events/music schema and admin/staff scope authorization. |
| 20261217_admin_member_lookup_DRAFT.sql | After admin/staff scope foundation and profile table; must remain least-privilege and audit every lookup. |
| 20261217_admin_member_report_pagination_DRAFT.sql | After member_reports, support tickets, admin activity log and staff-scope helpers. Adds moderation/support/activity page RPCs; report and support functions are scope-specific. |
| 20261217_admin_payment_history_pagination_DRAFT.sql | After membership_payments, profile_skin_purchases and owner-admin helper. Replaces admin payment overview and adds paginated membership-payment reporting. |
| 20261217_push_subscription_atomic_save_DRAFT.sql | After bundle 03 push subscriptions; do not deploy Edge Function before RPC exists. |

## 7. Superseded or overlapping drafts — do not stack blindly

- 20261216_shared_table_column_delta_DRAFT.sql explicitly says superseded by 20261216_shared_profile_messaging_safety_foundation_DRAFT.sql.
- 20261216_notifications_schema_compatibility_DRAFT.sql and 20261216_notification_type_constraint_compatibility_DRAFT.sql overlap the full notification compatibility already present in bundle 02.
- 20261216_direct_write_feature_maintenance_gates_DRAFT.sql is an older narrow gate patch; compare with 20261216_feature_maintenance_gate_repair_DRAFT.sql and keep one canonical policy definition.
- 20261216_security_definer_search_path_hardening_DRAFT.sql and 20261216_message_rls_initplan_optimization_DRAFT.sql must be merged selectively; do not run them after newer bundle functions/policies without checking whether they replace newer bodies.
- The account-deletion retention draft owns membership_payments/profile_skin_purchases user_id FK changes; bundle 02 owns membership_payments captured_unapplied status and null-owner processor logic; Group 5 owns skin payment attempts/status. Preserve this deterministic order. The retention draft temporarily leaves the report list owner-only; Group 11 staff-scope enforcement must restore moderation scope after bundle 04.
- New Group 9/11 owner-scoped RPC drafts are auxiliary feature additions, not part of the original 80-source migration manifest.

## 8. Unresolved packaging tasks for Group 2

Shared-table constraint deltas are summarized in `AMORA_GROUP_2_SHARED_TABLE_CONSTRAINT_DIFF.md`; the remaining work is exact catalog confirmation, duplicate DDL consolidation and final rehearsal.

The baseline inventory of all 18 public tables is in `AMORA_GROUP_2_PRODUCTION_CONSTRAINT_INDEX_INVENTORY.md`; it is source evidence, not a completed candidate-vs-production semantic diff.


- [x] Structural FK-supporting index coverage scanned across 77 captured/source FK definitions; no missing non-partial leading-column index after two bundle 07 additions.
- [x] Exact candidate index signature count updated to 59; no duplicate candidate signatures; one exact production overlap retained as idempotent.
- [ ] Complete per-object production FK/unique/check comparison for all 18 public tables, including exact constraint names and nullability.
- [ ] Review all partial/expression index semantics and the profile_likes prefix overlap with actual query-plan evidence.
- [x] Remove duplicate membership_payments FK DDL from bundle 02; account-retention is the sole owner of payment/skin/report deletion retention.
- [ ] Confirm the account-retention -> bundle 02 -> Edge Function deployment order in the final disposable rehearsal.
- [ ] Produce one timestamped production migration manifest that includes the seven bundles plus only non-superseded auxiliary drafts.
- [ ] Prove the final order in the disposable PostgreSQL 17.12 baseline rehearsal during Group 12; no rehearsal is claimed here.

## 9. Safety

All files referenced above remain candidate drafts. No production SQL, Auth settings, Storage policies, Realtime publication, Edge Function or Paystack configuration was changed. This document is a dependency map, not authorization to execute migrations.
