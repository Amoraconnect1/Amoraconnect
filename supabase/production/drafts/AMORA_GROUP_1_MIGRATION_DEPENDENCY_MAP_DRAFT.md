# AmoraConnect Group 1 — Preliminary Migration Dependency Map (DRAFT)

**Status:** Planning artifact only. Not executable SQL.  
**Source:** Development branch `amora-prelaunch`; production baseline is the live project `jxhisqoyacqxpgcadsom`.  
**Important:** Several source migration headers explicitly say they are for a separate development database and must not be applied to production. This map is for dependency analysis, not permission to replay those migrations.

## Phase 0 — Production baseline and shared-table compatibility

Start from the existing production schema, not the development core snapshot.

- Existing production foundation: profiles, private user details, likes/passes, matches, conversations/messages, membership payments/subscriptions, skin purchases/selections, Moments/comments/likes, notifications, reports, blocks, and global settings.
- Review shared-table deltas before feature work:
  - profile verification/incognito columns;
  - message type/media/read metadata;
  - Moment expiry;
  - notification event foreign keys;
  - moderation review metadata;
  - all associated checks, indexes, triggers, grants and policies.

Source candidates to inspect (do not blindly replay):
- `20261214204311_identity_verification.sql`
- `20261214204422_advanced_messaging.sql`
- `20261214204455_moments_24_hour_stories.sql`
- `20261214204449_member_report_moderation.sql`
- later incognito and policy-hardening migrations.

## Phase 1 — Shared member profile and preference foundations

Likely prerequisites for multiple later features:
- `member_match_profiles`
- `member_profile_public_details`
- `member_discovery_locations`
- `member_safety_settings`
- `member_message_preferences`
- `member_notification_preferences`
- `member_date_plans`
- `member_profile_gallery`
- membership usage/entitlement accounting

Source migrations to inspect:
- `20261214204333_compatibility_matching.sql`
- `20261214204415_advanced_discover.sql`
- `20261214204434_better_profiles.sql`
- `20261214204439_safety_tools.sql`
- `20261214204600_membership_entitlements.sql`
- `20261214204615_notification_preferences.sql`
- `20261215061648_discover_age_distance_preferences.sql`
- `20261215212822_add_incognito_profile_privacy.sql`

## Phase 2 — Messaging and Moments

Messaging:
- extend `messages` with the required message type, media metadata, duration and read receipt fields;
- add `message_reactions`;
- provision private `chat-media` storage and matched-member policies;
- verify conversation/match membership and block checks on every path.

Source migrations:
- `20261214204422_advanced_messaging.sql`
- `20261214204828_security_and_policy_hardening.sql`
- `20261215213029_tighten_media_storage_policies.sql`

Moments:
- add expiry semantics and active-only read visibility;
- preserve existing moderation state and owner visibility;
- verify Moment media bucket and object policies separately.

Source migration:
- `20261214204455_moments_24_hour_stories.sql`

## Phase 3 — Safety and verification

Objects include:
- `verification_requests`
- `amora_risk_flags`
- moderation review metadata and admin review functions.

Source migrations:
- `20261214204311_identity_verification.sql`
- `20261214204316_identity_verification_admin_review.sql`
- `20261214204321_lock_verification_member_updates.sql`
- `20261214204326_phone_and_risk_signals.sql`
- `20261214204449_member_report_moderation.sql`

Security requirement: members must not be able to self-approve verification or change moderator review metadata. Admin review paths require a trusted server-side/admin authorization model.

## Phase 4 — Social discovery extensions

Feature-specific groups and their likely source migrations:

- Group dates: `amora_group_dates`, `amora_group_date_members`; `20261214204507_group_dating.sql`.
- Communities: `amora_communities`, `amora_community_members`, `amora_community_posts`; `20261214204514_interest_communities.sql`.
- Events: `amora_events`, `amora_event_rsvps`; `20261214204519_events_group_meetups.sql`.
- Music sharing: `amora_music_shares`; `20261214204526_music_discovery.sql`.
- Boosts: `amora_profile_boosts`; entitlement and boost-related migrations.
- Priority likes: extend `profile_likes`; `20261215214101_add_priority_likes.sql`.
- Speed dating: `amora_speed_date_queue`, `amora_speed_date_sessions`; `20261215214357_add_secure_speed_dating_sessions.sql` and subsequent hardening migrations.
- Astrology compatibility: `20261215214907_add_astrology_compatibility_lookup.sql` and `20261215215104_limit_astrology_to_visible_adult_profiles.sql`.

These should be separately feature-gated until their full tables, RPCs, privileges, RLS, Realtime/storage dependencies and Edge Function paths are ready.

## Phase 5 — Admin, staff, support and global controls

Objects include:
- `amora_admins`
- `amora_admin_staff_permissions`
- `amora_admin_staff_permission_audit`
- `amora_admin_activity_log`
- `amora_support_tickets`
- `amora_support_ticket_audit`
- `amora_global_settings`
- supporting risk and verification review paths.

Source migrations:
- `20261214204659_admin_payment_reporting.sql`
- `20261214204704_admin_support_centre.sql`
- `20261214204709_admin_activity_log.sql`
- `20261214204714_admin_staff_permissions.sql`
- `20261214204721_global_platform_settings.sql`
- `20261214204726_admin_staff_permission_audit.sql`
- `20261214204828_security_and_policy_hardening.sql`
- `20261215044517_public_feature_flags_and_maintenance.sql`
- subsequent feature-flag and maintenance enforcement migrations.

Admin and staff functions must be reviewed one by one for SECURITY DEFINER use, fixed search_path, auth checks, grants, and scope checks. Do not grant staff owner privileges.

## Phase 6 — Notifications, storage and cross-cutting hardening

- notification event relationships/triggers for Moments, communities, events and music;
- push subscription storage;
- private media buckets and least-privilege object policies;
- feature/maintenance gates;
- incognito visibility rules across discovery and interactions;
- foreign-key indexes and policy consolidation.

Relevant source migrations include:
- `20261214204621_notification_event_triggers.sql`
- `20261214204625_moment_notification_events.sql`
- `20261214204631_community_event_notification_events.sql`
- `20261214204637_music_discovery_notification_events.sql`
- `20261214204648_amora_push_subscriptions.sql`
- `20261215213029_tighten_media_storage_policies.sql`
- `20261215213356_enforce_incognito_across_discovery_endpoints.sql`
- `20261215213416_remove_broad_feature_and_maintenance_rls_policies.sql`
- `20261215213452_complete_incognito_rls_visibility_rules.sql`
- `20261216063554_add_missing_foreign_key_indexes.sql`
- `20261216063710_consolidate_member_profile_and_payment_policies.sql`

## Required work before this becomes a migration plan

- [x] Read every post-baseline source migration in full. All 80 source migrations have been accounted for across review tranches 2–4; see `AMORA_GROUP_1_SOURCE_REVIEW_TRANCHE_4.md`.
- [ ] Extract every created/altered table, column, index, trigger, policy, grant, bucket and function.
- [ ] Compare each operation with production and mark it as absent, already present, or conflicting.
- [ ] Resolve ordering and dependencies, including functions called by policies/triggers.
- [ ] Reconcile source migration history with the production baseline; do not insert the dev migration history as if it had run on production.
- [ ] Review every SECURITY DEFINER function and public EXECUTE grant.
- [ ] Review storage bucket/object policies and realtime policies.
- [ ] Validate the complete migration sequence on an isolated staging database.
- [ ] Generate a production-specific migration sequence and test it against a client with matching feature gates.

**No production SQL has been executed as part of this planning map.**


## Source migration review — first critical tranche (2026-12-16)

The following source files were opened and read in full from `amora-prelaunch`:

- `20261214204311_identity_verification.sql`
- `20261214204422_advanced_messaging.sql`
- `20261214204455_moments_24_hour_stories.sql`
- `20261214204449_member_report_moderation.sql`
- `20261214204621_notification_event_triggers.sql`
- `20261215213029_tighten_media_storage_policies.sql`
- `20261215212822_add_incognito_profile_privacy.sql`
- `20261216063554_add_missing_foreign_key_indexes.sql`
- `20261216063710_consolidate_member_profile_and_payment_policies.sql`

Important implementation notes from those sources:

1. **Identity verification:** the source creates `verification_requests`, adds `profiles.is_verified`, enforces member-owned selfie paths, and creates a private 5 MiB `verification-selfies` bucket. Its member update policy must not be copied without the later admin-review and member-update-lock migrations. The source file itself warns not to run on production.
2. **Advanced messaging:** the source adds message metadata, reactions, a private 20 MiB `chat-media` bucket and matched-member object policies. A later section adds `read_at`, member read-receipt preferences and a SECURITY DEFINER read RPC with an empty search_path. The complete source must be reconciled as a unit, including later hardening.
3. **Moments:** the source backfills expiry to creation + 24 hours, makes it non-null, constrains expiry and replaces read policies for active Moments/comments/likes. Production has no `expires_at` yet, so backfill semantics must be included in the production plan.
4. **Report moderation:** the source adds reviewer metadata and admin-only review RPCs. The RPCs use SECURITY DEFINER and an empty search_path, and explicitly revoke public/anon execution. These access controls are required, not optional.
5. **Notification triggers:** the source creates private SECURITY DEFINER helpers with an empty search_path, creates match/message notification triggers and respects member preferences. Its event-type handling must be reconciled with the later event-specific notification migrations and the actual production notification constraints.
6. **Incognito:** the source rewrites discovery/like visibility and profile SELECT policies. It depends on the incognito column and matching visibility predicates. Policy consolidation later changes the final policy shape, so only the final reviewed policy set should be migrated.
7. **Indexes:** the listed FK-index migration refers to numerous dev-only tables/columns. It cannot be run wholesale against production; only indexes for objects that exist after their prerequisites should be included.
8. **Policy consolidation:** this migration drops/replaces multiple profile and payment policies and depends on helper functions such as app availability, feature flags and admin checks. It must be applied only after those helpers and their own authorization rules have been validated.

The source-level review has since been completed for all 80 post-baseline migrations. This is not a completed security sign-off: final function definitions/policies still need reconciliation with the actual production catalog, and the identified maintenance/feature-gate and Speed Dating guard regressions must be corrected before staging.

## Newly confirmed blockers before a safe production migration

- Production's `notifications.type` constraint currently permits only `new_match`, while development's notification workflow also uses other event types. Event-type constraints must be explicitly widened in the correct dependency order, not bypassed.
- Production currently lacks the three development storage buckets listed above. Their privacy settings and per-object policies must be created from reviewed source definitions.
- Production's existing schema is a smaller pre-feature foundation; the development core snapshot is not a safe baseline.
- The final migration cannot be validated until an isolated staging database exists. No staging database has been created and no paid staging cost has been approved.

**Historical first-tranche note:** 9 high-priority migration files were initially read in full. Subsequent review tranches have now accounted for all 80 post-baseline source migrations; see tranche 2, tranche 3 and tranche 4 review documents.


## Additional migration/security review — 2026-12-16

Additional source migrations inspected after the first two tranches:

- Admin support centre, activity log, staff permissions, global settings and staff permission audit.
- Security/policy hardening and global table privilege hardening.
- Public feature flags, invoker-secure public settings view, maintenance and feature-flag enforcement.
- Support staff scope enforcement.
- Feature/maintenance guards for member RPCs, read RPCs, Discover mutations and storage.
- Owner Premium preview entitlements and group-date feature response guard.
- Discover age/distance preferences and visible membership labels.
- Payment-record RLS, incognito enforcement across discovery, policy cleanup, priority likes.
- Secure speed-date sessions and subsequent decision hardening, finish-before-choice, member-bound Realtime signals, deadline enforcement and cancellation after block.
- Astrology compatibility visibility restrictions.
- Duplicate match-notification trigger removal.
- Final foreign-key index migration, profile/payment policy consolidation, username signup race fix and DOB validation correction.

### Security design requirements identified from the source

1. **Admin separation:** owner/admin RPCs check `is_amora_admin()`; staff permission rows are not themselves admin status. Each staff endpoint must enforce its own scope. Do not promote staff to owner by joining the staff table into `is_amora_admin()`.
2. **Audit trail:** admin support and permission audit tables are service-role-only; trigger functions are private/non-callable by client roles. Preserve this separation.
3. **Feature and maintenance gates:** client navigation is insufficient. Member-callable SECURITY DEFINER RPCs, read RPCs, mutations and storage policies must enforce feature and maintenance state server-side. Public settings must expose only safe flags.
4. **Public settings:** the final public feature-flags view is intended to run as SECURITY INVOKER and expose only allowlisted keys. The table-level column grants and RLS policy are a sensitive dependency.
5. **Incognito:** the source progressively tightens profile SELECT, gallery/public details, likes, received-like inboxes, nearby, recommendations, boosted ranking, skin/membership labels and helper RPCs. The complete final policy set must be applied as a unit; an intermediate incognito migration is not sufficient.
6. **Speed dating:** queue/session tables deny direct client writes; members use authenticated RPCs. Realtime call signals must be bound to the two actual session participants, with block checks and decision deadline/finished-session guards.
7. **Astrology:** compatibility RPC must only return data for visible adult profiles; do not expose private birth dates or return arbitrary user IDs.
8. **Payment records:** payment/subscription/skin purchase visibility is limited to the member and administrator; webhook processing is service-role-only and idempotent.
9. **Username/DOB signup:** the final trigger validates normalized username, valid calendar DOB and adult age, and the availability RPC is intentionally callable before authentication. This is a separate auth dependency and should be checked against production Auth trigger state.

### Function security review caveat

Most reviewed SECURITY DEFINER routines set an empty `search_path`, and their EXECUTE grants are explicitly revoked from public/anon before granting authenticated or service_role as needed. A smaller subset uses `search_path = public, auth` or another non-empty path. Those routines require individual schema-qualification and object-shadowing review before promotion. The release migration must use final routine definitions, not merely grant equivalence.

### Dependency ordering (planning only)

1. Establish required extensions/schemas and trusted helper functions.
2. Create core feature tables and constraints (profile/match preferences, verification, safety, messaging, reactions, Moments, reports/risk flags, groups, communities, events, music, entitlements, support/admin, push, speed-date).
3. Add/backfill shared-table columns and only then add FKs/indexes.
4. Configure storage buckets and ownership/participant policies after the referenced tables and helper functions exist.
5. Apply final RLS policies and narrow table/sequence grants; remove broad legacy policies and unnecessary API role privileges.
6. Install final SECURITY DEFINER routines with explicit search_path, authorization, feature/maintenance checks, and exact EXECUTE grants.
7. Install triggers only after their private helper functions and target columns/tables exist; remove duplicate legacy notification triggers.
8. Verify Auth signup trigger and Realtime policies separately from public-schema migrations.
9. Run client contract tests against staging for all referenced tables, buckets and RPC signatures.

This ordering is provisional until every migration and actual catalog dependency has been reconciled. It is not executable SQL.


## Production baseline reconciliation — 2026-12-16

The live migration history comparison confirms 18 applied production migrations and 81 applied development migrations. The 80 post-baseline development migration files have been copied, in exact timestamp order, into seven staging-only candidate bundles under `supabase/production/drafts/`. The development core schema snapshot is excluded because production already has its own baseline and applying the snapshot would recreate existing base objects.

Candidate bundles:
- `20261216_candidate_bundle_01_DRAFT.sql` — source migrations 1–12
- `20261216_candidate_bundle_02_DRAFT.sql` — source migrations 13–24
- `20261216_candidate_bundle_03_DRAFT.sql` — source migrations 25–36
- `20261216_candidate_bundle_04_DRAFT.sql` — source migrations 37–48
- `20261216_candidate_bundle_05_DRAFT.sql` — source migrations 49–60
- `20261216_candidate_bundle_06_DRAFT.sql` — source migrations 61–72
- `20261216_candidate_bundle_07_DRAFT.sql` — source migrations 73–80

Static extraction maps 32 distinct table definitions and 83 distinct public/private function definitions to their source migration files. The development-only inventory has 31 missing public tables and 68 missing public routines; the extra definition counts include existing objects redefined by later hardening migrations and private trigger helpers.

The candidate bundle sequence is not yet an approved production migration set. Before staging execution, review all source operations against the production baseline, especially the two changed FK delete behaviors, notification type/FK ordering, trigger replacement, and API-role ACL hardening. The candidate bundle source copies preserve development migration order but do not by themselves reconcile production-specific baseline differences.

**Staging blocker:** Supabase quoted a branch cost of **US$0.01344 per hour** for the production organization. No branch was created. Explicit user approval is required before creating it.


## Final source review update — 2026-12-16

All 80 post-baseline migration files in `amora-prelaunch` have now been reviewed at source level. The review confirmed two critical issues that must be fixed before the source sequence can be considered production-safe:

1. `20261215213029_tighten_media_storage_policies.sql` removes the explicit storage maintenance/Moments feature gates, and `20261215213416_remove_broad_feature_and_maintenance_rls_policies.sql` removes the restrictive public-table gates. The client still performs direct writes to Moments, Moment likes/comments and profile passes, so guarded RPCs alone do not replace these protections.
2. Final Speed Dating status, finish and respond RPCs and the Realtime signaling policies do not consistently check maintenance/Discover availability.

The current SQL notification producer inventory is complete and confirms eight emitted notification types. The draft allowlist is correct for the current migration source set, but the live schema mismatch still requires a tested correction. No production or development database changes were made during the source review.


## Correction draft dependency and policy refinements — 2026-12-16

The feature/maintenance correction draft is a post-feature-migration repair, not a standalone first migration. It depends on the public settings table, all eight feature setting keys, `is_amora_admin()`, `is_amora_app_available()`, `is_amora_feature_enabled(text)`, the feature tables, and the relevant storage buckets. Production currently has the settings table/keys and Moments bucket but does not yet have the new helper routines or the development-only feature tables/buckets. Apply only after the reviewed candidate sequence has installed those dependencies.

The revised policy draft is command-scoped: it does not disable existing match/conversation reads or Likes You/Super Likes/payment-history reads. It gates Discover interaction writes, feature-owned data according to its switch, and storage mutations during maintenance while preserving existing media reads. Restrictive policies narrow access; they never grant privileges or replace the required permissive owner/member/admin policies.

The Speed Dating drain draft depends on the complete Speed Dating schema and the existing helper functions. It blocks new joins through the already guarded join RPC, removes queued users after feature-off/maintenance, and preserves already active sessions through the decision window. It must be tested for concurrent polling and block transitions.

For `membership_payments.user_id`, the source migration's nullable + ON DELETE SET NULL behavior is recommended and should be included to retain payment audit rows. For `amora_global_settings.updated_by`, preserve the production baseline's nullable + ON DELETE SET NULL behavior unless a deliberate product decision is made to prevent deletion of the last admin who changed a setting; do not silently adopt the development-only RESTRICT behavior.


## Proposed dependency tranche: shared profile / messaging / safety

1. **Additive shared columns (draft only):** add verification/incognito profile flags, message media/type/read fields, Moment expiry, priority-like flag and report moderation fields. Backfills are conservative: unverified, non-incognito, text-only, ordinary likes; Moment expiry uses creation time plus 24 hours.
2. **Identity verification:** only after shared profile columns exist; then create private verification request table/bucket, admin-review RPC and a server-only bootstrap path for the first administrator. The development migration grants UPDATE to members before a later migration revokes it, so production assembly must use only the final locked behavior.
3. **Safety moderation:** add report review RPCs after the admin identity/authorization foundation; keep member report submission and reporter-only visibility.
4. **Messaging media and read receipts:** create private chat-media bucket/policies and reactions/preferences only after messages metadata and block/match foundations are present. Preserve existing matched-conversation read/send rules.
5. **Incognito policy replacement:** only after the `incognito_enabled` column and required helpers exist. Replace exact old profile policies rather than adding overlapping permissive policies.

This is a provisional sequence. Dependency checks still required for admin helper ownership, storage policy dependencies, existing function signatures and current production data.


## Identity verification dependency and security review

**Dependency:** shared profile foundation must add `profiles.is_verified NOT NULL DEFAULT false` first. Then create the no-client-access `amora_admins` registry and `is_amora_admin()`; then `verification_requests`, private bucket and owner/admin storage policies; then admin queue/review RPCs and verified-flag trigger. Provision the first production admin only through a separately verified auth UUID and trusted SQL-editor action; never embed a member ID in a migration or expose admin registry writes to API roles.

Live dev comparison confirms member UPDATE is revoked on verification_requests, while rejected requests can be deleted and resubmitted. Preserve this final locked behavior; do not replay the earlier temporary UPDATE grant from the initial feature migration. Add owner-only storage DELETE because the client needs to clean failed uploads. Fix rejected-resubmission flow to delete the prior selfie object (the current client leaves it orphaned). Add an explicit account-deletion/orphan retention cleanup process.

The current client uses signed URLs valid for 90 seconds for admin previews. The private bucket and admin-only read path are appropriate. Test all roles and object paths before production.


## Safety moderation / block dependency tranche

After the shared profile foundation adds `member_reports.reviewed_by` and `review_note`, and after the identity foundation creates `is_amora_admin()`, apply the safety moderation/blocking migration. Keep existing reporter-only report RLS and owner-only block RLS; production already has those policies. Add authenticated report SELECT/INSERT grants (currently missing), narrow dangerous residual grants, add admin list/review SECURITY DEFINER RPCs, install the after-insert block trigger that removes both directional likes and matches, and add caller-owned unmatch RPC.

Do not add duplicate policies. Keep admin access through checked RPCs, not direct broad table access. Test member/non-member/admin/anon. Account deletion currently cascades report rows; retention policy needs explicit owner decision.


## Final dependency order checkpoint — 2026-12-16

The production build order is consolidated into the following release sequence. These are production-specific migration waves, not development migration files to replay:

1. P00 production baseline freeze, backup, catalog snapshot and restore plan.
2. P05 shared-table compatibility columns/backfills/checks; widen notification type CHECK before any event producer; add event FKs only after referenced tables exist.
3. P10 authorization root: empty admin registry, admin helper and staff authorization primitives; provision owner admin separately after out-of-band identity verification.
4. P15 shared member foundations: match/public profile details, discovery locations, safety settings, message/notification preferences, date plans, gallery and entitlement usage.
5. P20 core communication and verification: reactions/private chat media after match/block helpers; verification requests/private selfie storage after verification column and admin authorization exist.
6. P25 separate social feature slices: communities, group dates, events, music, boosts, priority/super likes, Speed Dating and astrology. Tables/constraints/indexes precede RPCs, storage/Realtime policies and feature enablement.
7. P30 safety/moderation: risk flags, report moderation, block cleanup and unmatch after admin root and report foundation. Apply approved report anonymization only after disposable-account tests.
8. P35 notification event FKs/triggers and push subscription data after target tables, notification constraint, preferences and helper functions exist.
9. P40 membership/entitlement/payment changes after production plan/subscription reconciliation and Paystack contract validation.
10. P45 admin/support/reporting/audit tables and RPCs after auth primitives and referenced tables.
11. P50 final feature/maintenance gates, incognito predicates and policy consolidation after all affected tables, RPCs, storage buckets and source policies exist.
12. P60 account deletion and external services after storage inventory, payment retention, report anonymization and failure-safe cleanup tests; push/TURN only after secrets/config validation.
13. P70 final grants/RLS/Storage/Realtime/ACL/index hardening, DB contract regeneration, full test matrix, matching client deployment and live smoke tests.

No migration wave is eligible for production until its exact preconditions and postconditions are validated against a production-shaped isolated database. Do not use blanket db push, replay development history, or insert development migration-history rows into production.

## Validation status

The ordering is explicit and dependency-aware. Live read-only catalog checks confirm the production baseline differs materially from development. Integration validation remains blocked because there is no isolated production-shaped test database; the development project is already ahead of production and is not an acceptable substitute. No paid staging branch was created and no production SQL was run.


## Object-level source mapping — 2026-12-16 (static extraction checkpoint)

The seven candidate bundles were scanned against their embedded `-- SOURCE:` boundaries. This produces an exact source-file map for the 31 missing public tables and identifies the source migration families for the missing routines. It is a name/source map, not yet a full semantic approval of every column, constraint, trigger, policy, ACL, function body or storage predicate.

### All 31 development-only public tables

| Table | Source migration |
|---|---|
| `amora_admin_activity_log` | `20261214204709_admin_activity_log.sql` |
| `amora_admin_staff_permission_audit` | `20261214204726_admin_staff_permission_audit.sql` |
| `amora_admin_staff_permissions` | `20261214204714_admin_staff_permissions.sql` |
| `amora_admins` | `20261214204316_identity_verification_admin_review.sql` |
| `amora_communities` | `20261214204514_interest_communities.sql` |
| `amora_community_members` | `20261214204514_interest_communities.sql` |
| `amora_community_posts` | `20261214204514_interest_communities.sql` |
| `amora_event_rsvps` | `20261214204519_events_group_meetups.sql` |
| `amora_events` | `20261214204519_events_group_meetups.sql` |
| `amora_group_date_members` | `20261214204507_group_dating.sql` |
| `amora_group_dates` | `20261214204507_group_dating.sql` |
| `amora_music_shares` | `20261214204526_music_discovery.sql` |
| `amora_profile_boosts` | `20261214204600_membership_entitlements.sql` |
| `amora_push_subscriptions` | `20261214204648_amora_push_subscriptions.sql` |
| `amora_risk_flags` | `20261214204326_phone_and_risk_signals.sql` |
| `amora_speed_date_queue` | `20261215214357_add_secure_speed_dating_sessions.sql` |
| `amora_speed_date_sessions` | `20261215214357_add_secure_speed_dating_sessions.sql` |
| `amora_support_ticket_audit` | `20261214204704_admin_support_centre.sql` |
| `amora_support_tickets` | `20261214204652_amora_support_tickets.sql` |
| `member_date_plans` | `20261214204439_safety_tools.sql` |
| `member_discovery_locations` | `20261214204415_advanced_discover.sql` |
| `member_entitlement_usage` | `20261214204600_membership_entitlements.sql` |
| `member_match_profiles` | `20261214204333_compatibility_matching.sql` |
| `member_message_preferences` | `20261214204422_advanced_messaging.sql` |
| `member_notification_preferences` | `20261214204615_notification_preferences.sql` (extended by `20261214204642_notification_quiet_hours_and_grouping.sql`) |
| `member_profile_gallery` | `20261214204434_better_profiles.sql` |
| `member_profile_public_details` | `20261214204434_better_profiles.sql` |
| `member_safety_settings` | `20261214204439_safety_tools.sql` |
| `message_reactions` | `20261214204422_advanced_messaging.sql` |
| `profile_super_likes` | `20261214204415_advanced_discover.sql` and `20261214204600_membership_entitlements.sql`; reconcile to one final definition |
| `verification_requests` | `20261214204311_identity_verification.sql` |

### Shared-table deltas and their source families

| Existing production table | Missing production fields / behavior | Source migration family |
|---|---|---|
| `profiles` | `is_verified`, `incognito_enabled`; verified-flag protection and final visibility policies | `20261214204311_identity_verification.sql`, `20261214204316_identity_verification_admin_review.sql`, `20261215212822_add_incognito_profile_privacy.sql`, later incognito policy migrations |
| `messages` | `message_type`, `media_path`, `media_mime_type`, `duration_seconds`, `read_at`; reactions, read RPC, preferences and private chat-media | `20261214204422_advanced_messaging.sql` plus final feature/maintenance guard migration |
| `moments` | `expires_at`, backfill from `created_at + 24 hours`, active-only policies | `20261214204455_moments_24_hour_stories.sql` |
| `notifications` | `moment_id`, `community_id`, `event_id`, `music_share_id`; nullable `match_id`; event type allowlist and partial unique indexes | `20261214204625_moment_notification_events.sql`, `20261214204631_community_event_notification_events.sql`, `20261214204637_music_discovery_notification_events.sql`; compatibility repair draft is required first |
| `member_reports` | `reviewed_by`, `review_note`, admin list/review RPCs and risk trigger | `20261214204449_member_report_moderation.sql`, `20261214204326_phone_and_risk_signals.sql` |
| `profile_likes` | `is_priority` and server-side priority-like/entitlement behavior | `20261215214101_add_priority_likes.sql` |

### Missing routine family map

The 68-name live inventory is reconciled to the source families below. Later migrations redefine earlier routines; the release must use the final guarded/visibility-aware definition, not the first definition in the original feature migration.

| Routine family | Principal source migrations |
|---|---|
| Admin root, verification and risk review | `20261214204316_identity_verification_admin_review.sql`, `20261214204326_phone_and_risk_signals.sql` |
| Match recommendations, likes received, nearby discovery, location privacy and pass undo | `20261214204333_compatibility_matching.sql`, `20261214204415_advanced_discover.sql`, `20261215045817_member_rpc_feature_and_maintenance_guards.sql`, `20261215045838_guard_feature_read_rpcs.sql`, `20261215045900_guard_discover_mutations.sql`, `20261215213356_enforce_incognito_across_discovery_endpoints.sql`, `20261215213452_complete_incognito_rls_visibility_rules.sql`, `20261215213630_restrict_member_discovery_helper_rpcs.sql` |
| Message read receipts and block/unmatch | `20261214204422_advanced_messaging.sql`, `20261214204445_blocked_members_unmatching.sql`, `20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| Report moderation and risk review | `20261214204326_phone_and_risk_signals.sql`, `20261214204449_member_report_moderation.sql` |
| Group dates | `20261214204507_group_dating.sql`, `20261215045817_member_rpc_feature_and_maintenance_guards.sql`, `20261215050548_group_date_feature_response_guard.sql` |
| Communities | `20261214204514_interest_communities.sql`, `20261215045817_member_rpc_feature_and_maintenance_guards.sql`, `20261215045838_guard_feature_read_rpcs.sql` |
| Events and RSVPs | `20261214204519_events_group_meetups.sql`, `20261215045817_member_rpc_feature_and_maintenance_guards.sql`, `20261215045838_guard_feature_read_rpcs.sql` |
| Music shares | `20261214204526_music_discovery.sql`, `20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| Membership, entitlements, skins, likes and boosts | `20261214204600_membership_entitlements.sql`, `20261215050528_owner_premium_preview_entitlements.sql`, `20261215214101_add_priority_likes.sql` |
| Account deletion storage inventory | `20261214204606_account_deletion_audit.sql` plus the reviewed account-deletion draft and Edge Function |
| Notification preference, grouping and event producers | `20261214204615_notification_preferences.sql`, `20261214204621_notification_event_triggers.sql`, `20261214204625_moment_notification_events.sql`, `20261214204631_community_event_notification_events.sql`, `20261214204637_music_discovery_notification_events.sql`, `20261214204642_notification_quiet_hours_and_grouping.sql` |
| Push subscription backend | `20261214204648_amora_push_subscriptions.sql` |
| Support, admin reporting, staff scope and audit | `20261214204659_admin_payment_reporting.sql`, `20261214204704_admin_support_centre.sql`, `20261214204709_admin_activity_log.sql`, `20261214204714_admin_staff_permissions.sql`, `20261214204721_global_platform_settings.sql`, `20261214204726_admin_staff_permission_audit.sql`, `20261215045013_support_staff_scope_enforcement.sql` |
| Feature flags, maintenance and public settings | `20261215044517_public_feature_flags_and_maintenance.sql`, `20261215044803_feature_flag_row_level_enforcement.sql`, `20261215044829_maintenance_row_level_gate.sql`, `20261215045345_public_flags_invoker_view.sql`, `20261215045422_public_flags_invoker_view_rls.sql` |
| Speed Dating | `20261215214357_add_secure_speed_dating_sessions.sql` through `20261215215206_cancel_speed_dates_after_member_block.sql` |
| Astrology compatibility | `20261215214907_add_astrology_compatibility_lookup.sql`, `20261215215104_limit_astrology_to_visible_adult_profiles.sql` |
| Username availability and signup validation | `20261216072844_prevent_duplicate_username_signup_failures.sql`, `20261216072912_correct_signup_date_validation_regex.sql` |

### Production-specific conflicts that are now explicit

1. **Notification writes currently cannot work for the event families.** Production's `notifications.type` check only allows `new_match`; `match_id` is NOT NULL, while Moment/community/event/music producers omit it. The compatibility draft must make `match_id` nullable and allow exactly the exhaustively verified event types before event triggers are installed. Add event FKs and partial unique indexes only after their target tables exist.
2. **Existing admin identity is not portable.** Create the admin registry empty. Provision the actual production owner out-of-band after identity verification; never copy the dev admin UUID.
3. **Existing settings FK differs.** Keep production `amora_global_settings.updated_by ON DELETE SET NULL`; do not adopt the development `RESTRICT` behavior without a separate owner decision.
4. **Payment history behavior is owner-approved.** Preserve payment rows by changing `membership_payments.user_id` to nullable `ON DELETE SET NULL`; this is implemented in the account-deletion draft and must be tested with disposable accounts.
5. **Report retention is owner-approved.** On deletion of either report participant, anonymize both participant IDs, clear free text and reviewer identity/note, and retain only category/status/timestamps. Test the trigger on disposable accounts.
6. **Candidate bundles are source snapshots, not production migrations.** They preserve dev migration order but include dev-specific assumptions and intermediate definitions. Do not apply them to production or mark them executable until all object-level differences are reconciled and tested.

### Completion checkpoint

- [x] All 31 missing public table names mapped to their originating source migration(s).
- [x] Shared-table missing columns mapped to source migration families.
- [x] Missing routine names reconciled to source migration families and later hardening chains.
- [ ] Every routine signature/body, SECURITY DEFINER property, fixed search_path, EXECUTE grant and dependency verified against the final dev definition and production baseline.
- [ ] Every table's columns, constraints, indexes, triggers, policies, grants and FK delete behavior compared predicate-by-predicate.
- [ ] Every Storage bucket/object policy and Realtime policy fully reconciled.
- [ ] Every candidate bundle converted into small production-specific migrations with preflight assertions and recovery notes.
- [ ] Full SQL execution, idempotency, rollback/forward-fix and actor-matrix tests on an isolated production-shaped database.
- [ ] Only after staging passes: owner approval, production backup and controlled production rollout.

**Result:** the missing-object source mapping is now materially complete at the table/name-family level. Group 1 database migration implementation is NOT complete: production-specific SQL and runtime validation remain blocked by the missing isolated production-shaped test database. No production or development database was modified.


## SECURITY DEFINER catalog audit — development source checkpoint (2026-12-16)

A read-only `pg_proc` metadata audit was run against development project `lirnvuitsjiwpumaugev` to capture final routine identity arguments, result type, owner, `prosecdef`, `proconfig`, ACL, definition length and definition hash. This was metadata inspection only; no function body was changed.

### Explicit search_path hardening queue

The development catalog still contains the following SECURITY DEFINER routines with a non-empty search_path. They must not be copied verbatim into production. Each body needs a line-by-line qualification review, then a hardened final definition with a fixed empty search_path (or a justified, tightly controlled alternative):

- `public.cancel_amora_event(uuid)`
- `public.cancel_amora_group_date(uuid)`
- `public.create_amora_community(text,text,text)`
- `public.create_amora_community_post(uuid,text)`
- `public.create_amora_event(text,text,text,timestamptz,text,integer)`
- `public.create_amora_group_date(text,text,timestamptz,text,uuid[])`
- `public.get_amora_community_member_counts(uuid[])`
- `public.get_amora_event_rsvp_counts(uuid[])`
- `public.get_amora_group_date_roster(uuid)`
- `public.join_amora_community(uuid)`
- `public.leave_amora_community(uuid)`
- `public.leave_amora_event(uuid)`
- `public.respond_amora_group_date(uuid,text)`
- `public.rsvp_amora_event(uuid)`
- `public.amora_list_owned_storage_objects(uuid)` — current config is `search_path=pg_catalog, storage, public`; prefer an empty search_path and fully qualified catalog references after reviewing the function body.

The private trigger function `private.handle_new_amora_user()` has an empty search_path but retains default ACL metadata; explicitly revoke direct execution from PUBLIC/anon/authenticated and preserve only trigger invocation semantics.

### ACL/signature rules for the production routine package

- Preserve exact identity argument signatures and return types recorded from the dev catalog, then compare them with every `supabase.rpc(...)` client call and Edge Function call.
- For every SECURITY DEFINER routine, explicitly revoke from PUBLIC and anon first, then grant only the required role(s). Do not assume an omitted ACL means a safe default.
- Trigger functions should not receive direct API EXECUTE grants.
- Service-only routines (payment settlement, storage inventory, push-subscription access and audit writers) must remain service_role-only.
- Admin routines must check the production `is_amora_admin()` root or the exact scoped staff permission; staff scope must never confer owner-admin authority.
- Review all SECURITY DEFINER bodies for auth.uid() ownership, blocked-pair checks, feature/maintenance gates, incognito visibility, adult-only discovery, idempotency and data minimization.
- The source functions using `search_path=public, auth` are not cleared merely because they currently grant EXECUTE only to authenticated; SECURITY DEFINER + mutable search path remains a security review blocker.

### Status

- [x] Development routine metadata captured for source security review.
- [x] Non-empty SECURITY DEFINER search_path routines identified.
- [ ] Rewrite and individually review the 15 listed routines (including storage inventory) for empty search_path/schema qualification.
- [ ] Explicitly harden default ACL on private trigger helper(s).
- [ ] Compare the final signatures, body hashes and ACLs with production release client and Edge Function call sites.
- [ ] Run Supabase security advisors and actor-matrix tests on the isolated production-shaped database.

This audit is a source hardening checkpoint only. It does not establish that the current development database is production-secure or that the production migration package is ready.


### Search-path hardening draft created

A dedicated draft was added at `supabase/production/drafts/20261216_security_definer_search_path_hardening_DRAFT.sql` (commit `e9a21aca72157c6facf5ceb6147276b4ee09234e`).

The 14 public SECURITY DEFINER routines above were inspected from their actual `pg_get_functiondef` bodies. Their table references, auth functions and Amora helper calls are schema-qualified, so the draft sets `search_path = ''` without changing the function bodies or signatures. The service-role-only storage inventory function was also inspected; it uses `storage.objects` with a schema-qualified reference and explicitly checks the service-role JWT claim, so it is included in the same empty-path hardening. The private auth trigger helper is explicitly revoked from direct API execution roles.

**Still draft-only:** the preflight and verification blocks have not been run against a production-shaped clone. Confirm that the private auth trigger helper exists in the production baseline/candidate chain before including that statement in the final release sequence.


## Production existing-routine reconciliation — live comparison (2026-12-16)

A read-only comparison of actual production and development routine bodies found several existing production functions that must be replaced or reconciled, even though they are not part of the 68 missing-routine list.

| Existing production routine | Production finding | Reviewed development target / action |
|---|---|---|
| `private.handle_new_amora_user()` | Auth trigger is attached to `auth.users`; current DOB regex is the older escaped-digit form and the body lacks the final duplicate-username error mapping. | Replace with corrected `^[0-9]{4}-[0-9]{2}-[0-9]{2}$` expression and unique-index conflict handler. Draft: `20261216_auth_signup_trigger_correction_DRAFT.sql`. |
| `public.get_amora_public_settings()` | SECURITY DEFINER; production settings table has RLS enabled but no policies. | Replace with SECURITY INVOKER function reading only an invoker-secure allowlisted `amora_public_feature_flags` view, backed by an allowlist RLS policy and column grants. Draft: `20261216_existing_routine_reconciliation_DRAFT.sql`. |
| `public.are_users_blocked(uuid,uuid)` | SECURITY DEFINER implementation in production. | Replace with SECURITY INVOKER public wrapper over a private SECURITY DEFINER helper that rejects calls unless caller is one of the supplied users. Production private schema currently has no authenticated USAGE grant; draft adds the narrowly required USAGE and function EXECUTE grants. Same reconciliation draft. |
| `private.create_match_notifications()` | Production trigger helper inserts match notices without checking notification preferences. | Replace with final preference-aware source helper after `member_notification_preferences` exists; ensure the legacy match trigger is not duplicated. |
| `public.get_amora_visible_profile_memberships(uuid[])` | Production function lacks the final incognito/visibility exceptions. | Replace with the final source definition after `profiles.incognito_enabled` and profile visibility dependencies exist. |
| `public.process_amora_membership_payment(text,timestamptz)` | Body semantics match the dev source on KES plan amount validation, row locking, pending/successful handling and subscription period update; text hashes differ. | Preserve production implementation unless a later exact semantic diff proves a necessary change. Keep service_role-only execution and verify webhook replay/idempotency in staging. |

### Additional live facts used by these drafts

- Production `auth.users` has trigger `on_auth_user_created_amora` pointing to `private.handle_new_amora_user()`.
- Production has unique index `profiles_username_lower_unique` on `lower(username)`; this is the conflict name handled by the corrected trigger.
- Production `amora_global_settings` has RLS enabled and currently no policies; only service_role table grants were returned. The invoker-view draft therefore explicitly adds the eight-key allowlist policy and column SELECT grants.
- Production's `private` schema currently has no explicit ACL; the invoker wrapper requires narrowly granting schema USAGE to authenticated, while the helper itself remains unavailable to anon and only EXECUTABLE by authenticated.

### New production-specific drafts

- `supabase/production/drafts/20261216_existing_routine_reconciliation_DRAFT.sql` — commit `5bc11eda779959de12e7daa5615aa0a802f8e483`.
- `supabase/production/drafts/20261216_auth_signup_trigger_correction_DRAFT.sql` — commit `3b8c38012867e509be2eaef26820d75c10db0265`.

Both are drafts only. Their preflight blocks and runtime behavior have not been executed on a production-shaped clone. In particular, signup tests must use disposable accounts and verify valid adult DOB, malformed/invalid DOB rejection, under-18 rejection, case-insensitive duplicate username handling, atomic profile/private-details creation, and continued trigger attachment.


### Signup regex behavior verified against PostgreSQL (read-only)

A direct expression test against the production database confirmed:
- the legacy escaped-digit expression from the current Auth trigger does **not** match a valid date string such as `1990-01-01`;
- the corrected explicit digit-class expression matches that valid date string;
- the corrected expression rejects malformed text such as `not-a-date`.

This confirms the current production signup-trigger defect at the regex level. The correction draft also preserves the later unique-username conflict handler. No signup or auth row was created or modified during this test.


## Draft consistency review — shared foundation and moderation ACLs (2026-12-16)

A static cross-review of the existing production drafts found and corrected two packaging issues:

1. The consolidated shared profile/messaging/safety foundation now includes the Moment expiry default and the source-aligned `moments_expiry_after_creation` check after backfill. The older overlapping `20261216_shared_table_column_delta_DRAFT.sql` is marked SUPERSEDED; do not execute both.
2. The safety/moderation draft now revokes all anon/authenticated table privileges on `member_reports` and `user_blocks`, then grants only report SELECT/INSERT and block SELECT/INSERT/DELETE. RLS policies remain the row-level boundary.

These are static draft edits only. The complete migration sequence still requires preflight and staging execution; the changes have not been applied to either Supabase project.


### PostgreSQL compatibility and payment-function body equivalence

- Both live projects report PostgreSQL **17.12**, so the reviewed source's `security_invoker=true` view option and the `MAINTAIN` privilege revocation syntax are supported by the current server version.
- A whitespace-normalized `prosrc` hash comparison for `public.process_amora_membership_payment(text,timestamptz)` matches exactly between production and development. Preserve the existing production body; its different raw hash is formatting only, not a semantic change.


## Exact 68-routine source mapping — all development-only public routines

This list is generated from the live development-only routine inventory and the embedded source migration boundaries in all seven candidate bundles. Multiple source files indicate an initial definition followed by guarded or visibility-aware replacements; the release must retain the final definition in source order.

| Routine | Source migration chain |
|---|---|
| `public.activate_amora_profile_boost` | `20261214204600_membership_entitlements.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql`<br>`20261215045900_guard_discover_mutations.sql` |
| `public.admin_get_global_settings` | `20261214204721_global_platform_settings.sql` |
| `public.admin_get_payment_overview` | `20261214204659_admin_payment_reporting.sql` |
| `public.admin_list_activity_log` | `20261214204709_admin_activity_log.sql` |
| `public.admin_list_member_reports` | `20261214204449_member_report_moderation.sql` |
| `public.admin_list_risk_flags` | `20261214204326_phone_and_risk_signals.sql` |
| `public.admin_list_staff_permission_audit` | `20261214204726_admin_staff_permission_audit.sql` |
| `public.admin_list_staff_permissions` | `20261214204714_admin_staff_permissions.sql` |
| `public.admin_list_support_tickets` | `20261214204704_admin_support_centre.sql`<br>`20261215045013_support_staff_scope_enforcement.sql` |
| `public.admin_list_verification_requests` | `20261214204316_identity_verification_admin_review.sql` |
| `public.admin_reply_support_ticket` | `20261214204704_admin_support_centre.sql`<br>`20261215045013_support_staff_scope_enforcement.sql` |
| `public.admin_review_member_report` | `20261214204449_member_report_moderation.sql` |
| `public.admin_review_risk_flag` | `20261214204326_phone_and_risk_signals.sql` |
| `public.admin_review_verification_request` | `20261214204316_identity_verification_admin_review.sql` |
| `public.admin_revoke_staff_permissions` | `20261214204714_admin_staff_permissions.sql` |
| `public.admin_set_global_settings` | `20261214204721_global_platform_settings.sql`<br>`20261215044517_public_feature_flags_and_maintenance.sql` |
| `public.admin_set_staff_permissions` | `20261214204714_admin_staff_permissions.sql` |
| `public.amora_current_membership_plan` | `20261214204600_membership_entitlements.sql`<br>`20261215050528_owner_premium_preview_entitlements.sql` |
| `public.amora_list_owned_storage_objects` | `20261214204606_account_deletion_audit.sql` |
| `public.cancel_amora_event` | `20261214204519_events_group_meetups.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.cancel_amora_group_date` | `20261214204507_group_dating.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.capture_amora_report_risk_signal` | `20261214204326_phone_and_risk_signals.sql` |
| `public.capture_amora_staff_permission_change` | `20261214204726_admin_staff_permission_audit.sql` |
| `public.capture_amora_support_admin_activity` | `20261214204709_admin_activity_log.sql` |
| `public.create_amora_community` | `20261214204514_interest_communities.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.create_amora_community_post` | `20261214204514_interest_communities.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.create_amora_event` | `20261214204519_events_group_meetups.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.create_amora_group_date` | `20261214204507_group_dating.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.create_amora_music_share` | `20261214204526_music_discovery.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.delete_amora_music_share` | `20261214204526_music_discovery.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.finish_amora_speed_date` | `20261215214633_add_finish_speed_date_rpc.sql` |
| `public.get_amora_astrology_compatibility` | `20261215214907_add_astrology_compatibility_lookup.sql`<br>`20261215215104_limit_astrology_to_visible_adult_profiles.sql` |
| `public.get_amora_boosted_profile_ids` | `20261214204600_membership_entitlements.sql`<br>`20261215045838_guard_feature_read_rpcs.sql`<br>`20261215050528_owner_premium_preview_entitlements.sql`<br>`20261215213602_hide_incognito_profiles_from_boost_ranking.sql`<br>`20261215213630_restrict_member_discovery_helper_rpcs.sql` |
| `public.get_amora_community_member_counts` | `20261214204514_interest_communities.sql`<br>`20261215045838_guard_feature_read_rpcs.sql`<br>`20261215050528_owner_premium_preview_entitlements.sql` |
| `public.get_amora_entitlement_status` | `20261214204600_membership_entitlements.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql`<br>`20261215214101_add_priority_likes.sql` |
| `public.get_amora_event_rsvp_counts` | `20261214204519_events_group_meetups.sql`<br>`20261215045838_guard_feature_read_rpcs.sql`<br>`20261215050528_owner_premium_preview_entitlements.sql` |
| `public.get_amora_group_date_roster` | `20261214204507_group_dating.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.get_amora_likes_received` | `20261214204415_advanced_discover.sql`<br>`20261215045838_guard_feature_read_rpcs.sql`<br>`20261215050528_owner_premium_preview_entitlements.sql`<br>`20261215213356_enforce_incognito_across_discovery_endpoints.sql`<br>`20261215213506_keep_initiated_incognito_likes_visible.sql` |
| `public.get_amora_likes_received_priority` | `20261215214101_add_priority_likes.sql` |
| `public.get_amora_nearby` | `20261214204415_advanced_discover.sql`<br>`20261215045838_guard_feature_read_rpcs.sql`<br>`20261215050528_owner_premium_preview_entitlements.sql`<br>`20261215213356_enforce_incognito_across_discovery_endpoints.sql` |
| `public.get_amora_recommendations` | `20261214204333_compatibility_matching.sql`<br>`20261215045838_guard_feature_read_rpcs.sql`<br>`20261215050528_owner_premium_preview_entitlements.sql`<br>`20261215061648_discover_age_distance_preferences.sql` |
| `public.get_amora_speed_date_status` | `20261215214357_add_secure_speed_dating_sessions.sql`<br>`20261215214410_harden_speed_date_session_decisions.sql`<br>`20261215215206_cancel_speed_dates_after_member_block.sql` |
| `public.get_amora_staff_access` | `20261215045013_support_staff_scope_enforcement.sql` |
| `public.get_amora_visible_profile_skin_selections` | `20261214204600_membership_entitlements.sql`<br>`20261215045510_limit_visible_skin_lookup.sql`<br>`20261215045838_guard_feature_read_rpcs.sql`<br>`20261215050528_owner_premium_preview_entitlements.sql`<br>`20261215213452_complete_incognito_rls_visibility_rules.sql` |
| `public.is_amora_admin` | `20261214204316_identity_verification_admin_review.sql` |
| `public.is_amora_app_available` | `20261215044829_maintenance_row_level_gate.sql` |
| `public.is_amora_feature_enabled` | `20261215044803_feature_flag_row_level_enforcement.sql`<br>`20261215044829_maintenance_row_level_gate.sql` |
| `public.is_amora_staff_scope` | `20261215045013_support_staff_scope_enforcement.sql` |
| `public.is_amora_username_available` | `20261216072844_prevent_duplicate_username_signup_failures.sql` |
| `public.join_amora_community` | `20261214204514_interest_communities.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.join_amora_speed_date_queue` | `20261215214357_add_secure_speed_dating_sessions.sql`<br>`20261215214559_require_speed_date_preference_profiles.sql` |
| `public.leave_amora_community` | `20261214204514_interest_communities.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.leave_amora_event` | `20261214204519_events_group_meetups.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.leave_amora_speed_date` | `20261215214357_add_secure_speed_dating_sessions.sql` |
| `public.mark_amora_conversation_read` | `20261214204422_advanced_messaging.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.protect_profile_verified_flag` | `20261214204316_identity_verification_admin_review.sql` |
| `public.remove_match_after_block` | `20261214204445_blocked_members_unmatching.sql` |
| `public.respond_amora_group_date` | `20261214204507_group_dating.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql`<br>`20261215050548_group_date_feature_response_guard.sql` |
| `public.respond_amora_speed_date` | `20261215214357_add_secure_speed_dating_sessions.sql`<br>`20261215214410_harden_speed_date_session_decisions.sql`<br>`20261215214428_allow_early_speed_date_decisions.sql`<br>`20261215214655_require_finished_speed_date_before_choice.sql`<br>`20261215214740_enforce_speed_date_decision_deadline.sql` |
| `public.rsvp_amora_event` | `20261214204519_events_group_meetups.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |
| `public.save_amora_discovery_location` | `20261214204415_advanced_discover.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql`<br>`20261215045900_guard_discover_mutations.sql` |
| `public.select_amora_profile_skin` | `20261214204600_membership_entitlements.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql`<br>`20261215050528_owner_premium_preview_entitlements.sql` |
| `public.send_amora_like` | `20261214204600_membership_entitlements.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql`<br>`20261215045900_guard_discover_mutations.sql` |
| `public.send_amora_priority_like` | `20261215214101_add_priority_likes.sql` |
| `public.send_amora_super_like` | `20261214204600_membership_entitlements.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql`<br>`20261215045900_guard_discover_mutations.sql`<br>`20261215213356_enforce_incognito_across_discovery_endpoints.sql` |
| `public.set_amora_nearby_sharing` | `20261214204415_advanced_discover.sql` |
| `public.undo_last_amora_pass` | `20261214204415_advanced_discover.sql`<br>`20261214204600_membership_entitlements.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql`<br>`20261215045900_guard_discover_mutations.sql` |
| `public.unmatch_amora_member` | `20261214204445_blocked_members_unmatching.sql`<br>`20261215045817_member_rpc_feature_and_maintenance_guards.sql` |

The source map covers **68 of 68** development-only public routine names. It is still a source-name map: exact overload signatures, default arguments, function body semantics, security mode, search_path, grants and client call-site compatibility remain separate validation gates.


## Production RLS, API grants, Storage and Realtime reconciliation — 2026-12-16

### Live catalog comparison

| Area | Production | Development target | Required action |
|---|---:|---:|---|
| Public RLS policies | 36 | 70 | Reconcile final policy definitions on shared tables; install feature-slice policies with each new table. |
| RLS-enabled public tables | 18 | 49 | Ten development tables have no policies and are intentionally server-only/internal; see below. |
| RLS-enabled public tables with no policy | 1 | 10 | Production's one is `amora_global_settings`; the allowlist invoker-view draft addresses it. |
| Storage object policies | 7 | 16 | Add exact profile-media, chat-media and verification-selfies policies. |
| Storage buckets | 2 | 5 | Production is missing three development buckets. |
| Realtime publication tables | `messages` | `messages` | Client also subscribes to `notifications`; add that table to production publication. |

### Shared-table policy differences found

The final development policy set differs from production on these shared tables:

- `profiles`: production retains old discoverable-profile and owner-only update policies. Replace them with the consolidated policy that checks admin, maintenance, Discover flag, discoverability, visibility and incognito likes/matches.
- `messages`: both production policies are older expressions. Replace with the final matched-member + not-blocked policies, using `(select auth.uid())`.
- `moments`, `moment_comments`, `moment_likes`: production visibility does not enforce the 24-hour `expires_at` cutoff. Replace read policies with active-only versions.
- `membership_payments`, `membership_subscriptions`, `profile_skin_purchases`: replace member-only read policies with the consolidated member-or-Amora-admin policy.
- `profile_passes`: add the missing owner-only DELETE policy for undo.
- `profile_likes`: remove the obsolete direct-insert policy and revoke authenticated INSERT. The client uses `send_amora_like(uuid)`; the final dev ACL exposes SELECT/DELETE only, so quota, block, incognito and entitlement checks cannot be bypassed through direct inserts.

The exact final policy set for these differences is packaged in `20261216_shared_rls_policy_reconciliation_DRAFT.sql`. It must be applied after admin/feature helpers, incognito columns, Moment expiry fields and the caller-scoped block-check helper exist.

### Ten development RLS tables without policies

These are server-side/internal tables, not missing member policies: `amora_admin_activity_log`, `amora_admin_staff_permission_audit`, `amora_admin_staff_permissions`, `amora_admins`, `amora_profile_boosts`, `amora_push_subscriptions`, `amora_risk_flags`, `amora_speed_date_queue`, `amora_support_ticket_audit`, and `member_entitlement_usage`.

Read-only ACL review found no anon/authenticated table grants on these tables. Service-role CRUD is limited to server-managed audit/staff/push tables; some other internal tables have no API-role grants and are used through definer RPCs. Preserve the no-member-access model and verify each RPC/server call in staging. Do not add blanket policies to these tables.

### Storage bucket/source reconciliation

- `chat-media`: private, 20 MiB, exact JPEG/PNG/WEBP/GIF, MP4/WEBM/QuickTime and audio MIME allowlist. The development source migration defines conversation-participant, path-owner and mutual-block checks for upload/read/delete.
- `verification-selfies`: private, 5 MiB, JPEG/PNG/WEBP. Owner may upload/read/replace; Amora admin may read for verification review. The admin review function is required before adding the admin storage policy.
- `profile-media`: public, 10 MiB, JPEG/PNG/WEBP and audio WEBM/OGG/MPEG/MP4. Client code uses this bucket for profile gallery images and voice intros; development catalog has it, but no checked-in migration in the current source list creates it. The release draft therefore creates it explicitly and limits writes/deletes to the member's first path folder.
- Production already has `avatars` public 5 MiB and `moments` private 50 MiB; preserve their current settings and policies.
- The final source migration `20261215213029_tighten_media_storage_policies.sql` drops the earlier broad Moments/maintenance restrictive Storage policies. Do not reintroduce those superseded policies as part of final production alignment.

Storage definitions and policies are packaged in `20261216_storage_buckets_and_owner_policies_DRAFT.sql`. It must be staged after profile metadata, messaging/block checks and identity/admin objects.

### Realtime publication alignment

The current `app.js` subscribes to:
- `public.messages` for conversation INSERT/UPDATE events filtered by `conversation_id`.
- `public.notifications` for the signed-in member filtered by `user_id`.

Both live databases currently publish only `public.messages`. Production needs `public.notifications` added after notification columns and RLS are installed. No client Postgres Changes subscriptions were found for Moments, likes, profiles or matches; typing/calls/presence use Realtime Broadcast/Presence and do not require publication table additions.

Draft: `20261216_realtime_notifications_publication_DRAFT.sql`.

### Production API table ACL/default-privilege defect

The production catalog shows stale `REFERENCES`, `TRIGGER` and `TRUNCATE` privileges on many public tables for service_role, plus anon/authenticated on `member_reports`, `profile_passes`, `profile_skin_purchases` and `user_blocks`. All 18 production public tables are owned by `postgres`. Its public-schema default table ACL also grants future tables `Dxtm` (TRUNCATE, REFERENCES, TRIGGER, MAINTAIN) to anon/authenticated/service_role.

Draft `20261216_public_table_acl_default_privilege_hardening_DRAFT.sql` removes the existing special privileges and updates default privileges for the current `postgres` table owner. It preserves ordinary CRUD grants needed by authenticated members and service_role. Verify no unintended direct API operation breaks before rollout. The existing general hardening source migration did not close the default-privilege issue.

### New drafts

- `20261216_storage_buckets_and_owner_policies_DRAFT.sql` — commit `f5545e00d2a1c478648fd06b07aa2ba6d4d919bb`.
- `20261216_realtime_notifications_publication_DRAFT.sql` — commit `adc95048b6fdf8da7903edb61aaf8a8fc9929f3b`.
- `20261216_public_table_acl_default_privilege_hardening_DRAFT.sql` — commit `3d54b4c52f151730f13c27dc61e97374d5157422`.
- `20261216_shared_rls_policy_reconciliation_DRAFT.sql` — commit `272c4568da39053a60585be33964795acfd9ce65`.

All are unexecuted drafts. No live policies, grants, buckets, or publication tables were changed.


### Notification event type CHECK defect confirmed on both live projects

Both production and development currently define `notifications_type_check` as `CHECK (type = 'new_match')`. However, the checked-in trigger source inserts these eight event types: `new_match`, `new_message`, `moment_like`, `moment_comment`, `community_post`, `event_rsvp`, `event_cancelled`, and `music_share`.

This is an existing source-side schema defect, not just a production drift. If the later event triggers are installed without widening this CHECK, their inserts fail and may abort the originating message/Moment/community/event/music write. New production-specific draft `20261216_notification_type_constraint_compatibility_DRAFT.sql` widens the CHECK to the exact eight source event types after verifying no unknown existing types are present. Apply it before installing notification event producer triggers.


### Direct client write paths and feature/maintenance enforcement gap

A static scan of the current `app.js` identified direct client writes to `messages`, `profile_passes`, `moments`, `moment_comments`, `moment_likes`, plus safety, verification, profile, notification and support tables. The final source migration removes broad feature/maintenance RLS policies; the remaining direct insert policies on messages, passes and Moments interactions do not themselves check the maintenance/feature helpers.

A narrow production draft `20261216_direct_write_feature_maintenance_gates_DRAFT.sql` adds restrictive INSERT policies for:
- messages while maintenance is off (or Amora admin);
- direct profile passes while maintenance is off and Discover is enabled (or admin);
- Moments, comments and likes while maintenance is off and Moments is enabled (or admin);
- chat-media, profile-media and Moments object uploads during maintenance; Moment object uploads also require Moments enabled (or admin).

Owner deletes are deliberately not blocked, so members can remove their own content while a feature is disabled. Safety actions (block/report) are not gated by this draft. This is a proposed production hardening layer and needs regression tests for admin access, all direct writes, feature-off behavior, maintenance, and safety/billing exceptions before adoption.


### Additional source-policy weaknesses corrected in the production RLS draft

A closer review of the final development predicates found two remaining edge cases worth closing in the production-specific reconciliation:

- Direct `profile_passes` upsert is intentionally retained, but the final source predicate checks only discoverability and visibility. The production draft now additionally rejects incognito targets, self-passes and either-direction blocks.
- Direct Moment comment/like INSERT policies in the source check approval but not `expires_at`. The production draft now requires the parent Moment to remain active at write time.

These are narrow hardenings; they do not change the current client write contract. They require the same owner/other-member/incognito/blocked/expired-Moment staging tests.


### Candidate bundle coverage check — 2026-12-16

A second static scan of all seven candidate bundles confirms:
- all **31/31** development-only public tables have a `CREATE TABLE` statement in the bundle set;
- all **68/68** development-only public routine names have a `CREATE FUNCTION` or `CREATE OR REPLACE FUNCTION` definition in the bundle set;
- all **15/15** known shared-column gaps appear in the candidate SQL.

This confirms object-name coverage in the candidate package. It does not validate SQL execution, exact overload/default-argument/client compatibility, dependency order inside every bundle, data backfills, RLS actor behavior, storage operations or rollback safety. Those remain staging gates.


### Candidate bundle destructive-statement static scan — 2026-12-16

All seven candidate bundles were scanned for `DROP TABLE`, `DROP COLUMN`, direct `TRUNCATE`, Auth-user updates and migration-history inserts. None were found. The only occurrences of the word `TRUNCATE` are privilege revocations. The `DELETE FROM` occurrences are inside reviewed feature RPC bodies for member-initiated unmatch/leave/cleanup and Speed Dating queue expiry/session handling; no standalone table-clearing migration statement was found.

This is a static text scan, not a proof of safe runtime effects. Function behavior and data backfills still require isolated staging tests and before/after row-count checks.


### Account-deletion Storage inventory path fallback

Review of the current `delete-account` Edge Function and `amora_list_owned_storage_objects(uuid)` RPC found that the RPC currently enumerates only `storage.objects.owner_id` / `owner` metadata. Normal authenticated uploads populate those fields, but a future service-role-created object may not. The current app's object paths provide a safe fallback:
- first path segment = user ID for `avatars`, `moments`, `profile-media`, and `verification-selfies`;
- second path segment = user ID for `chat-media` (`conversation_id/user_id/object`).

Draft `20261216_storage_account_deletion_inventory_DRAFT.sql` updates the service-role-only inventory RPC to include those exact path conventions while retaining owner metadata checks and an empty search_path. Test with synthetic metadata-present and metadata-absent objects for multiple users, >500 objects, and >100-object deletion batches. No production objects were listed or deleted by this review.


### Exact 68-routine development contract captured

A read-only PostgreSQL 17.12 catalog export now records all 68 missing routines with their full argument list (including defaults), identity signature, return type, SECURITY DEFINER flag, search_path and EXECUTE ACL in `supabase/production/AMORA_GROUP_1_ROUTINE_CONTRACT.md` (commit `92dc12932e2aa7ee5b94433fda978bf92e86c692`). All 68 names resolved to exactly one development catalog row. This closes the signature inventory step; final source-definition equivalence, client argument/return compatibility, admin scope and runtime actor tests remain open.


## Live production catalog refresh — 2026-12-24 (read-only)

This section supersedes older object-count statements where they conflict. It is a point-in-time catalog read of project `jxhisqoyacqxpgcadsom`; no DDL or data was changed.

### Confirmed public baseline

**18 public tables:**
`amora_global_settings`, `conversations`, `matches`, `member_reports`, `membership_payments`, `membership_subscriptions`, `messages`, `moment_comments`, `moment_likes`, `moments`, `notifications`, `private_user_details`, `profile_likes`, `profile_passes`, `profile_skin_purchases`, `profile_skin_selections`, `profiles`, `user_blocks`.

**6 public functions:**
- `are_users_blocked(uuid, uuid)`
- `create_match_after_profile_like()`
- `enforce_profile_skin_membership()`
- `get_amora_public_settings()`
- `get_amora_visible_profile_memberships(uuid[])`
- `process_amora_membership_payment(text, timestamptz)`

The live `are_users_blocked(uuid,uuid)` is SECURITY DEFINER with an empty search_path. Its security mode differs from the development version recorded in the earlier security comparison; this must be resolved by comparing the exact function bodies and every caller before any replacement. Do not change its SECURITY DEFINER setting based on name or parity alone.

### Confirmed live migration metadata and feature flags

- Live `supabase_migrations.schema_migrations` contains 20 rows, versions from `20261212074634` through `20261218031020`.
- `communities_enabled`, `events_enabled`, `group_dates_enabled`, and `music_enabled` are all currently `true`.
- The production catalog still lacks the feature tables/RPC contracts for those four areas. This is a release compatibility blocker: client exposure must remain withheld until the complete server-side contract is installed and tested. Do not toggle production flags in this planning task.

### Dependency-first migration slices (planning only)

The current inventory supports the following order. Each slice must be built as a production-specific migration, not replayed as a raw development migration:

1. **Shared authorization foundation:** compare and reconcile `is_amora_admin`, feature/maintenance helpers, trusted-admin bootstrap, and caller-scoped block-check behavior. Source anchors: `20261214204316_identity_verification_admin_review.sql`, `20261215044803_feature_flag_row_level_enforcement.sql`, `20261215044829_maintenance_row_level_gate.sql`, `20261215045013_support_staff_scope_enforcement.sql`. This slice is a hard prerequisite for admin-reviewed verification, support, feature RPCs, and final RLS.
2. **Shared member data and safety:** add only required profile/preference/verification/safety objects and shared-column deltas after checking live definitions. Source anchors: `20261214204311_identity_verification.sql`, `20261214204321_lock_verification_member_updates.sql`, `20261214204326_phone_and_risk_signals.sql`, `20261214204333_compatibility_matching.sql`, `20261214204434_better_profiles.sql`, `20261214204439_safety_tools.sql`.
3. **Messaging and Moments compatibility:** reconcile existing `messages` and `moments` columns first; then reactions/read receipts, expiry backfill, final block/incognito policies, private storage policies, and notification event constraints. Source anchors: `20261214204422_advanced_messaging.sql`, `20261214204455_moments_24_hour_stories.sql`, `20261214204621_notification_event_triggers.sql`, `20261214204625_moment_notification_events.sql`, `20261215213029_tighten_media_storage_policies.sql`.
4. **Membership entitlements and payments:** reconcile existing payment tables and the exact current `process_amora_membership_payment` function before any payment migration. Apply immutable attempt/idempotency and retention changes only as a coordinated set; then webhook/initializer code. Source anchors: `20261214204600_membership_entitlements.sql` plus the current Group 5 candidate drafts and payment assertions. Obsidian Diamond remains Premium-included; do not introduce standalone skin checkout.
5. **Social feature slices independently:** Group Dates, Communities, Events, Music, Boosts, Priority Likes, Speed Dating and Astrology each require their own table/RPC/RLS/grant/Realtime/storage/client-contract tests. Keep each feature disabled in the release client until its own slice passes. Relevant anchors are listed in Phase 4 above.
6. **Admin/support and cross-cutting controls:** only after trusted-admin helpers, create support/admin audit and staff-scope tables; then install notification triggers, storage policies, final policy consolidation, ACL/default-privilege hardening, Realtime publication changes and FK indexes. Do not install triggers before their functions/columns and event-type constraints exist.

### Mandatory pre-migration gate

For every object in a proposed slice, record: current live definition, source migration(s), dependent objects, client call sites, data backfill, RLS actor matrix, grants/EXECUTE ACL, SECURITY DEFINER/search_path, rollback strategy, and test evidence. Mark each operation as **already present**, **absent**, or **conflicting**. A slice is not ready merely because a matching object name exists.

**Status:** This refreshed catalog inventory and dependency order are planning evidence only. No production SQL, feature flags, Edge Functions, secrets, or payments were changed.


## Live production reconciliation — 2026-12-24 (read-only verification)

This section supersedes older assumptions in the preliminary map where they conflict with the live catalog. The checks below were run against production project `jxhisqoyacqxpgcadsom`; they were read-only. No production DDL, data updates, feature-flag changes, Edge Function deployment, payment or Vercel production deployment was performed.

### Confirmed baseline

- Production migration history contains **22 applied migrations**, latest `20261224072218`.
- `20261224072204 amora_admin_helper_foundation` and `20261224072218 amora_admin_dashboard_core` are already applied. Do not replay either foundation/core draft.
- `amora_admins` and `member_report_reviews` exist; there is one owner-admin record (identity intentionally omitted).
- `member_reports` currently has neither `review_note` nor `reviewed_by`. It has no `anonymized_at` column either.
- `member_report_reviews` exists with nullable reviewer_id and review_note; report_id cascades on report deletion.
- `amora_admin_staff` does not exist and `is_amora_staff(text)` is absent. The currently live report-list/review RPCs remain owner-admin-only.
- `membership_payments.user_id` is NOT NULL and the account FK still cascades. The member-scoped `get_amora_membership_payment_status(text)` RPC is absent. The browser payment-status lookup has been changed in staging to use that RPC, so do not deploy that browser code before the payment grant/RPC migration.
- The live feature settings table uses `setting_key` / `setting_value`. Current values: `communities_enabled`, `group_dates_enabled`, `events_enabled`, and `music_enabled` are all TRUE; `maintenance_mode` is FALSE. These four feature areas do not yet have their expected production tables. Do not leave these flags enabled at a client cutover unless the full feature schema, RPCs, RLS, Storage/Realtime and notification dependencies are installed and tested.
- Live schema includes 20 public tables, including the admin foundations; production has 22 migration-history rows. Do not confuse these counts with the larger development schema.

### Corrected production rollout dependency order (still approval-gated)

1. **Shared moderation foundation:** reconcile and install the production-specific report moderation columns and constraints (`reviewed_by`, `review_note`, reviewer FK and note limit) against the live `member_reports` definition. The older `20261216_safety_moderation_blocking_DRAFT.sql` is not sufficient by itself: it assumes those columns already exist.
2. **Staff permission registry:** apply the tested `20261224_admin_staff_management_DRAFT.sql` only after the shared moderation columns and the live admin foundation are confirmed. This creates staff/audit tables, `is_amora_staff(text)`, and replaces the live owner-only report RPC authorization with report-scoped staff checks.
3. **Support scope bridge and support inbox:** install only after checking whether the legacy support permission table and support inbox prerequisites exist; preserve owner-only staff management.
4. **Payment safeguards:** apply payment attempt safeguards, then the member-scoped payment grant/RPC draft, then the renewal/expiry draft in the exact tested order. Reconcile existing production routine definitions and constraints before execution. The browser client must not be deployed before the status RPC exists.
5. **Account deletion retention:** apply only after report moderation, staff permissions, payment safeguards and exact FK preflight are in place. Current production lacks the report columns required by this retention draft, so it is not presently executable.
6. **Remaining member foundations:** reconcile profile verification, Moments expiry, messaging media/reactions/receipts, safety tools, storage buckets and notification contracts as separate tested slices. Do not apply development migrations wholesale.
7. **Social feature modules:** group dates, communities, events and music must each be installed as complete feature slices (tables, constraints, RPCs, RLS/grants, storage/realtime/notifications and client gates). Until then, keep their public feature flags disabled before enabling the corresponding UI/client paths.
8. **Client and Edge Function cutover:** deploy only the matching app and function versions after every database RPC/column/bucket/constraint contract they call has been installed and verified. Production currently has initializer v7 and webhook v6; the staging client and newer webhook behavior are not production-live.

### Validation evidence and boundaries

- GitHub Actions run `51549458103` passed all three jobs: Edge Function type-check/browser checks, disposable feature/privacy/skin/TURN PostgreSQL checks, and disposable payment/retention/Storage checks.
- Passing disposable CI proves the candidate slices against their fixtures; it does **not** prove production migrations were applied or that production cutover is complete.
- Vercel preview deployment remains blocked by the free-tier daily deployment quota; the available READY preview is stale relative to the current branch head.
- PR #7 remains draft/unmerged. Production DB, payment settings and production deployment remain unchanged.

**Next safe work:** create and test a narrowly scoped production moderation-foundation migration (including a preflight against the exact live report constraints/FKs), then rerun the complete disposable suite. No live migration should be run without explicit owner approval.


### Report moderation foundation candidate added — 2026-12-24

- Added `20261224_member_report_moderation_foundation_DRAFT.sql`. It is deliberately narrower than the older shared-profile draft: it adds only nullable `member_reports.reviewed_by` (UUID FK to Auth users with ON DELETE SET NULL) and nullable `review_note` (maximum 500 characters).
- The candidate has a production-baseline preflight for the existing `member_reports`, `member_report_reviews`, profile label fields, `reviewed_at`, and both participant cascade FKs. It rejects unexpected pre-existing column types or mismatched constraint definitions.
- It does not replace report RPCs, alter RLS/grants, modify report rows, or anonymize existing data. The live report RPCs therefore remain owner-only until the separate tested staff-management migration is installed.
- Added disposable assertions that require the fixture to begin without these two columns, apply the candidate, preserve the legacy report row, verify nullable types and the reviewer FK, accept a 500-character note, reject a 501-character note, and confirm authenticated users have no direct UPDATE privilege.
- CI now applies this candidate before the staff-management draft in the disposable admin dashboard fixture. The latest workflow run after the psql escaping correction is `51584331324` (in progress at last check); do not claim this candidate passed until that run completes successfully.
- This remains a DRAFT only. No production migration was executed. Once CI passes, the next prerequisite is a reviewed production-specific rollout script/order, not a direct click/run against the live project.


## Content-report extension — 2026-12-24 (staging candidate)

The new production-specific draft `20261224_content_reports_foundation_DRAFT.sql` depends on:
- the existing production `member_reports` and `member_report_reviews` tables;
- the moderation foundation columns `reviewed_by` and `review_note`;
- `is_amora_staff(text)` and the staff-authorized `admin_review_member_report(uuid,text,text)` RPC;
- block and feature helper functions;
- all four social target tables: Group Dates, Communities/posts, Events and Music shares.

It adds nullable `target_type`/`target_id` fields, a duplicate-target index, a member-scoped submission RPC, and staff-only list/detail RPCs. Direct member-report inserts remain supported but are constrained to null content targets. The admin member-report queue filters out content targets and preserves anonymized member labels. Account deletion dynamically clears optional content targets when either report participant deletes their account; the retention test fixture covers participant deletion and reviewer-only deletion separately.

The corresponding `tests/sql/admin-foundation/content-reports-assertions.sql` exercises all four target types, duplicate rejection, block enforcement, direct-write rejection, ordinary member-report compatibility, moderator/owner access, analyst denial, content detail visibility and audit review. Latest full CI run `51597983716` passed this test and all three validation jobs. This draft and its UI are staging-only; production remains unchanged.
