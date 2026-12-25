# AmoraConnect — Master Unfinished Work Checklist

**Purpose:** Track the ten remaining work groups one at a time. Keep this as the master checklist and update it as tasks are verified.
**Working release branch:** `production-release-2026-12-16`
**Live site:** https://amoraconnect1.github.io/Amoraconnect/
**Rule:** Mark an item complete only after it has been tested or verified. Development implementation alone does not mean production-ready.

## Group 1 — Database and backend compatibility
- [x] Complete read-only production/development inventory and record object counts and missing object names in `supabase/production/AMORA_GROUP_1_DATABASE_INVENTORY.md`.
- [x] Create a preliminary feature/migration dependency map in `supabase/production/drafts/AMORA_GROUP_1_MIGRATION_DEPENDENCY_MAP_DRAFT.md`.
- [x] Read and review all 80 post-baseline source migrations in full across tranches 2–4 and the four foundational feature migrations; see the tranche 2, 3 and 4 review documents. Source review is complete; production-baseline reconciliation and fixes remain open.
- [x] Capture exact shared-table column-name differences for every table shared by production and development.
- [x] Complete shared-table constraint, index, trigger, grant and full RLS predicate diff (see `AMORA_GROUP_1_POLICY_AND_CATALOG_DIFF.md`).
- [x] Confirm production notification constraint and missing event-specific foreign keys from the live catalog.
- [x] Capture production/development table-level ACL summary and identify residual API-role TRUNCATE/TRIGGER/REFERENCES grants.
- [x] Extract direct Supabase table, storage-bucket and RPC references from the release client for compatibility mapping.
- [x] Complete the static client-to-database map across all JS/MJS files and record dynamic RPC dispatch sites (see `AMORA_GROUP_1_CLIENT_AND_SOURCE_MAP.md`).
- [x] Map all missing tables and routines to their source definitions and dependencies (verified against `AMORA_GROUP_1_CLIENT_AND_SOURCE_MAP.md`, source migration map and dependency map).
- [ ] Build production-specific migrations from the actual production schema. (Ordering checkpoint completed; executable waves still require isolated validation.)
- [ ] Add missing profile fields (including verification and incognito).
- [ ] Add missing message fields (message type, media metadata and read receipts).
- [ ] Add Moment expiry support.
- [ ] Add required supporting tables for development features.
- [ ] Add missing client RPCs and supporting database functions.
- [ ] Add notification relationships and required triggers.
- [ ] Review grants, RLS policies and storage policies for every feature.
- [ ] Verify schema and RPC signatures against the release client.
- [x] Keep the development-only core schema snapshot out of production (all seven candidate bundles explicitly exclude it; static review confirms no core snapshot is included).

- [x] Record read-only production/development schema and migration-history test evidence in PRODUCTION_SHAPED_TEST_EVIDENCE.md.
- [x] Finalize the ordered production migration dependency sequence in PRODUCTION_MIGRATION_BUILD_PLAN.md.
- [x] Verify the existing GitHub Pages build and deploy workflow succeeded for main commit 9800b325219eeff4353e979ca9c84e0df504f08d.
- [ ] Run production-shaped migration/RLS/storage/payment/account-deletion integration tests on an isolated production-baseline test database.
- [ ] Deploy the compatible production release branch and complete live browser/database smoke tests.


## Group 2 — Supabase staging and production safety
- [x] Obtain and re-verify the correct Supabase organization ID: `xnhzfjpcydayuqvcfcna` (organization `Amoraconnect`; distinct from production project ID).
- [x] Check and re-verify the exact staging-branch cost: **$0.01344/hour** (hourly; no branch created).
- [x] Obtain explicit user approval before accepting the quoted $0.01344/hour branch compute cost; user approved on 2026-12-16. Supabase cost confirmation was obtained, but branch creation was rejected because the organization is on Free plan and branching requires Pro. No branch was created and no branch compute charge started.
- [ ] Create an isolated staging environment after approval.
- [ ] Test the production-specific migration sequence in staging.
- [ ] Verify existing production member and payment data is preserved.
- [x] Prepare and review the ordered production migration dependency sequence (see PRODUCTION_MIGRATION_BUILD_PLAN.md and drafts/AMORA_GROUP_1_MIGRATION_DEPENDENCY_MAP_DRAFT.md).

## Group 3 — Edge Functions and server services
- [x] Compare production and development Edge Function inventories; confirm production has only the two Paystack functions and all four Group 3 functions are active in development.
- [x] Retrieve and review the source for `delete-account`, `send-push-notification`, `manage-push-subscription` and `amora-turn-credentials`.
- [x] Check database prerequisites read-only and record missing production objects in `AMORA_GROUP_3_EDGE_FUNCTIONS_AUDIT.md`.
- [x] Review source-level JWT settings, authentication/authorization, CORS, error handling and required secret names.
- [ ] Deploy and verify `delete-account` in production.
- [ ] Deploy and verify `send-push-notification` in production.
- [ ] Deploy and verify `manage-push-subscription` in production.
- [ ] Deploy and verify `amora-turn-credentials` in production.
- [ ] Install and validate required database prerequisites on an isolated production-shaped test database.
- [ ] Verify required production secrets are present (names/status only; never expose values).
- [x] Design and implement the candidate TURN participant-authorization and rate-limiting contract across SQL, Edge Function and prelaunch client; isolated validation/deployment remain open.
- [ ] Test successful, unauthorized, malformed, replayed and upstream-failure requests using disposable fixtures.
- [ ] Verify production CORS, auth behavior, logs and error responses after deployment.

## Group 4 — Authentication and member accounts
- [ ] Test fresh signup on the production domain.
- [ ] Test email confirmation and redirect.
- [ ] Test login, logout and session persistence.
- [ ] Test profile creation and completion.
- [ ] Verify username availability and duplicate handling.
- [ ] Test account deletion.
- [ ] Verify blocking and account recovery behaviour.

## Group 5 — Payments and memberships
- [ ] Verify production Paystack live-mode configuration and settlement readiness.
- [ ] Verify payment initialization and webhook signature validation.
- [ ] Test successful, failed and duplicate payment callbacks.
- [ ] Verify Free, Plus, VIP and Premium entitlements.
- [ ] Verify prices: Free KSh 0; Plus KSh 299; VIP KSh 499; Premium KSh 799.
- [ ] Verify subscription expiry and renewal behaviour.
- [ ] Verify the non-refundable membership policy is correctly disclosed and enforced.
- [ ] Test payment history and admin payment reporting.

## Group 6 — Admin dashboard and moderation
- [ ] Verify owner/admin account access.
- [ ] Verify staff permission separation and least privilege.
- [ ] Test member management.
- [ ] Test verification request reviews.
- [ ] Test member reports and moderation actions.
- [ ] Test risk flags.
- [ ] Test support tickets and replies.
- [ ] Test payment and subscription reporting.
- [ ] Test admin activity logs.
- [ ] Test global settings, feature switches and maintenance mode.

## Group 7 — Dating, matching and communication
- [ ] Test Discover and recommendations.
- [ ] Test likes, matches and unmatching.
- [ ] Test Super Likes and priority likes.
- [ ] Test rewind/undo pass.
- [ ] Test Likes You and membership restrictions.
- [ ] Test messaging between separate test accounts.
- [ ] Test read receipts and conversation status.
- [ ] Test photo and video messaging.
- [ ] Test blocking, reporting and incognito visibility rules.

## Group 8 — Social and premium features
- [ ] Test Moments posting, viewing, liking, commenting and deletion.
- [ ] Test profile skins and membership-tier access.
- [ ] Verify skin prices and displayed categories.
- [ ] Test profile verification.
- [ ] Test communities and community posts.
- [ ] Test events and event RSVPs.
- [ ] Test group dates.
- [ ] Test music sharing.
- [ ] Test boosts and nearby discovery.
- [ ] Test video speed dating.
- [ ] Test astrology and compatibility features.
- [ ] Test photo enhancement and profile gallery.

## Group 9 — Notifications, media and PWA
- [ ] Verify push notification provider credentials and VAPID configuration.
- [ ] Test push subscription lifecycle and delivery on a real Android device.
- [ ] Verify image, video and voice upload permissions.
- [ ] Verify storage limits, file access and storage policies.
- [ ] Test offline loading and service-worker caching.
- [ ] Test PWA installation on Chrome Android.
- [ ] Verify app icons, splash screen and navigation.
- [ ] Recheck mobile layouts and interactive controls on target screen sizes.

## Group 10 — Final quality assurance and publishing
- [x] Development JavaScript and prelaunch checks passed (recorded in the project audit).
- [x] Local mobile layout checks passed (recorded in the project audit).
- [x] Existing GitHub Pages deployment pipeline verified (this verifies the existing production deployment, not the unreleased development client).
- [ ] Run complete browser tests against the production-compatible release.
- [ ] Test member journeys with multiple test accounts.
- [ ] Test admin journeys and permissions.
- [ ] Resolve release-blocking bugs.
- [ ] Merge the approved release into `main`.
- [ ] Publish the new version to GitHub Pages.
- [ ] Verify the actual live version and its critical features.

---

## Working rule
We will tackle **one group at a time**, in numerical order unless the user changes the order. Before moving to the next group, record what was changed, what was tested, what remains blocked, and the relevant commit or evidence. Do not claim 100% completion until all required release checks are verified.


### Group 1 build progress — 2026-12-16

- [x] Added `supabase/production/PREFLIGHT_READ_ONLY.sql` — read-only catalog checks for shared columns, required feature tables, storage buckets/privacy, notification constraints/FKs, selected client RPCs and role grants.
- [x] Executed the equivalent read-only production preflight summary successfully: 18 public tables, 0 public tables without RLS, 36 public policies, 5 public trigger actions, 2 storage buckets; notification type constraint remains `type = 'new_match'`.
- [x] Added `supabase/production/PRODUCTION_MIGRATION_BUILD_PLAN.md` with dependency-ordered phases P00–P90, test matrix, security gates and release requirements.
- [ ] Build executable production-specific migrations from exact source definitions after the full source/policy diff and staging validation. Do not execute production SQL yet.


### Group 1 live policy/catalog diff — 2026-12-16

- [x] Compared live production and development RLS/storage policy names and predicates: 43 vs 86 total; 52 additional development policies, 9 retired/replaced production policy names, 2 same-name message predicate changes.
- [x] Compared live public constraints and indexes: 88 vs 253 constraints; 45 vs 133 indexes.
- [x] Compared live triggers: 4 vs 16; documented notification/audit/security trigger deltas and duplicate-match-trigger risk.
- [x] Recorded two differing FK delete behaviors requiring an explicit data-retention decision (global settings and membership payments).
- [x] Added `supabase/production/AMORA_GROUP_1_POLICY_AND_CATALOG_DIFF.md`.
- [x] Added seven staging-only candidate bundles containing all 80 post-baseline development migrations in source order; the core schema snapshot was excluded. These are copied source candidates, not approved production migrations.
- [ ] Review every source migration and reconcile its DDL against the live production baseline.
- [ ] Run all candidate bundles in order on isolated staging and verify schema, policies, storage, functions, triggers and app flows.
- [ ] Finalize production-specific SQL only after staging passes and retention decisions are resolved.


### Group 1 source/client mapping progress — 2026-12-16

- [x] Captured all 80 post-baseline source migrations in seven ordered staging-only candidate bundles, with source file names and SHAs; excluded the existing core-schema snapshot.
- [x] Mapped 32 distinct CREATE TABLE definitions and 83 distinct CREATE FUNCTION definitions from the candidate source set to their originating migration files.
- [x] Completed static literal reference scan across five client JS/MJS files: 26 table references, 56 RPC names, 4 storage buckets, 4 Edge Function names; two dynamic RPC dispatch sites recorded for runtime testing.
- [x] Compared production/development role-table grants and documented residual production API-role privileges.
- [ ] Candidate bundles remain source copies for isolated staging review; they are not production-specific final migrations and have not been executed.


### Group 1 source review tranche 2 — 2026-12-16

- [x] Read and documented 19 additional source migration files covering verification, messaging, profile extensions, reports, Moments, entitlements, notification events, incognito, payment policy cleanup, priority likes and signup validation.
- [x] Confirmed the final DOB validation function comes from the correction migration; the earlier intermediate regex definition must not be used.
- [x] Recorded feature prerequisites, private storage requirements, migration ordering and production-specific release gates in `AMORA_GROUP_1_SOURCE_REVIEW_TRANCHE_2.md`.
- [ ] Complete semantic review of the remaining source migrations and reconcile every operation with production definitions.
- [ ] Package and test production-specific migrations; no staging or production execution has occurred.


### Group 1 source review tranche 3 — 2026-12-16

- [x] Read and documented 10 additional source migrations covering risk signals, compatibility recommendations, Discover/location, Realtime calls, safety tools, block/unmatch, account deletion audit, quiet hours, push subscriptions and support tickets.
- [x] Recorded dependencies and security gates, including exact-location privacy, private push credentials and Realtime topic membership.
- [x] Flagged the production/development payment-history FK conflict for an explicit retention decision before deployment.
- [ ] Complete semantic review of the remaining migration files and reconcile final definitions with production.
- [ ] Build production-specific migration package and test its preflight/runtime contracts; no staging or production migration execution has occurred.


### Confirmed notification schema defect — 2026-12-16

- [x] Read-only comparison confirms both projects constrain `notifications.type` to `new_match` only.
- [x] Read-only comparison confirms `notifications.match_id` is NOT NULL in both projects.
- [x] Confirmed later Moment/community/event/music notification producers emit additional types and omit `match_id`; these inserts are incompatible with the current schema.
- [x] Added a clearly marked draft correction: `drafts/20261216_notifications_schema_compatibility_DRAFT.sql`.
- [x] Exhaustively enumerate SQL notification producers and all six Edge Function entry points; confirm the eight currently emitted types. No Edge Function inserts notification rows. Future push-routing labels are not current producers.
- [ ] Test each notification event against a disposable database before considering any production rollout.
- [ ] Do not execute the draft against production until the full notification migration sequence is approved.


### Group 1 source review tranche 4 — 2026-12-16

- [x] Cross-checked the source migration directory: 81 SQL files total, comprising one development core snapshot plus 80 post-baseline migrations. All 80 post-baseline migration filenames are now accounted for across the source-review tranches.
- [x] Reviewed the four foundational group-date, community, event and music migrations and the remaining admin, feature-flag, maintenance, incognito, speed-date, astrology, index and signup-hardening migrations.
- [x] Added `AMORA_GROUP_1_SOURCE_REVIEW_TRANCHE_4.md` with the source findings and release dispositions.
- [x] Confirmed the current SQL notification producers emit exactly eight types; reviewed all six Edge Function entry points and confirmed none inserts notification rows.
- [x] Identified a critical source regression: later migrations remove maintenance/feature restrictive policies from public tables and remove both storage gates, while the client still performs direct Moments, Moment-like/comment and profile-pass writes/reads. These paths can bypass feature-off/maintenance expectations.
- [x] Identified that final Speed Dating status, finish and respond RPCs plus Realtime signaling policies do not consistently enforce maintenance/Discover availability.
- [ ] Draft and review corrected table/storage gate policies and Speed Dating guards without breaking safe settings, admin, service-role or session-drain behavior.
- [ ] Reconcile all source operations against the live production catalog, resolve the two FK retention decisions, and prepare production-specific migrations.
- [ ] Test the corrected sequence on isolated staging and run the complete client contract matrix. No database changes were made.

- [x] Prepared `drafts/20261216_feature_maintenance_gate_repair_DRAFT.sql`: scoped feature-table and storage gate repair; DRAFT ONLY, not executed.
- [x] Prepared `drafts/20261216_speed_dating_feature_gate_drain_DRAFT.sql`: explicit feature-off/maintenance behavior for queued users versus existing sessions; DRAFT ONLY, not executed.
- [ ] Review both corrective drafts against production's exact table/policy catalog and the final client call-site inventory; revise before isolated replay.

- [x] Ran fresh read-only policy/RLS catalog checks on production and development; confirmed restrictive feature/maintenance gates are absent from the relevant feature tables and Moments storage in both current catalogs. Recorded evidence in tranche 4.

- [x] Cross-checked feature settings, helper functions, Speed Dating routines and storage buckets in both live catalogs; production has the settings but lacks the new feature helpers/feature tables/Speed Dating routines, so prerequisite migration order is mandatory.
- [x] Refined the feature/maintenance repair to preserve existing matches, Likes You/Super Likes reads, premium history reads and existing media reads during maintenance; mutations and feature-owned data remain gated as appropriate.
- [x] Fixed Speed Dating status ordering so a live queue entry is not hidden by an older terminal session, while feature-off removes queued rows and preserves terminal results.
- [ ] Run both drafts through isolated SQL replay and authenticated role tests; no staging clone is available without paid branch compute.

- [x] Verified notification unique-index behavior: nullable match_id supports multiple non-match notifications; event-specific partial unique indexes are installed by the later event migrations before trigger upserts. Draft and tranche 4 updated.

- [x] Rechecked FK nullability and delete rules in both live catalogs. Recommended retaining payment audit rows with nullable `membership_payments.user_id ON DELETE SET NULL` as the source migration specifies; admin-settings `updated_by` delete behavior remains a deliberate policy decision.


### Additional Speed Dating integration finding — 2026-12-16

- [x] Compared the draft RPC signature, return states, SECURITY DEFINER configuration and grants with the live development catalog.
- [x] Compared the new `unavailable` state with the development `app.js` consumer: it currently falls through to idle and exposes Join. The client needs an explicit unavailable-state branch before this RPC draft can be integrated.
- [x] Confirmed the current production-release `app.js` does not yet contain the Speed Dating UI; it must be brought in with the state handler when the feature client is integrated.
- [ ] Implement and test the client unavailable-state handling alongside the matching release client integration.
- [ ] Replay the RPC in an isolated database and test queue/session concurrency and feature-off transitions. No paid staging branch or live SQL change has been made.


### Production global-settings reconciliation — 2026-12-16

- [x] Rechecked `amora_global_settings` columns and exact constraints in both live catalogs. Production already permits `maintenance_mode`; no key-constraint patch is needed.
- [x] Confirmed the production settings table currently has no persisted rows; feature helpers therefore use their documented defaults (features enabled, maintenance disabled).
- [x] Confirmed `updated_by` remains nullable / `ON DELETE SET NULL` in production, versus non-null / `ON DELETE RESTRICT` in development. Preserve production behavior pending an explicit owner decision; do not change silently.
- [ ] Complete function/policy migration ordering and validate all settings helper grants before production assembly.


### Applied migration-history reconciliation — 2026-12-16

- [x] Re-read production and development `supabase_migrations.schema_migrations` tables. Production has 18 records; development has 81.
- [x] Confirmed histories differ: production has its own baseline and payment/privacy migrations; development contains the dev-only core snapshot plus 80 post-baseline migrations. Production's latest recorded version is `20261215205605`; development's is `20261216072912`.
- [x] Recorded that candidate bundles must not be replayed wholesale and development migration-history rows must not be fabricated in production.
- [ ] Build new CLI-timestamped production-specific migrations from the live production baseline; validate catalog state and dependencies before any rollout.


### Shared-table policy reconciliation — 2026-12-16

- [x] Compared exact production/development policy expressions for profiles, messages, member_reports, user_blocks, membership payments/subscriptions, skin purchases and skin selections.
- [x] Identified production profiles policies as older than development incognito/maintenance/Discover rules; `incognito_enabled` prerequisite is missing in production.
- [x] Identified missing production admin-read access for membership payments, subscriptions and skin purchases compared with development's consolidated policies.
- [x] Confirmed production member_reports lacks `reviewed_by` and `review_note` moderation columns.
- [x] Confirmed matching policy counts do not guarantee matching policy semantics; migration must replace exact policies, not append duplicates.
- [ ] Build production-specific policy migration and test member A/member B/admin/anon behavior before deployment.


### Shared profile / messaging / safety foundation — 2026-12-16

- [x] Re-read exact production columns, constraints and indexes for profiles, messages, Moments, profile_likes, member_reports, blocks, matches and conversations.
- [x] Confirmed production lacks verification/incognito flags, message media/type/read fields, Moment expiry, priority-like flag and report moderation fields.
- [x] Created production-specific additive foundation draft with conservative backfills.
- [ ] Validate draft against a production-shaped database and representative existing rows.
- [ ] Review identity-verification admin bootstrap, RLS and private storage policies before building its production migration.
- [ ] Build and test moderation RPCs and incognito policy replacement after prerequisites.

No production SQL was executed.


### Identity verification production review — 2026-12-16

- [x] Confirmed production has no verification table, admin registry or private selfie bucket.
- [x] Audited development request constraints, role grants, admin RPC ownership/security, bucket privacy and storage policies.
- [x] Confirmed development member UPDATE is revoked; preserve this final state.
- [x] Confirmed one dev admin exists; no verification requests exist. Do not copy dev admin identity to production.
- [x] Created production-specific identity verification/private storage/admin draft, dependent on shared-profile `is_verified` column.
- [x] Found rejected-resubmission orphan selfie and missing owner DELETE storage policy for failed-upload cleanup.
- [ ] Fix client old-selfie cleanup and test owner-only object deletion.
- [ ] Define account deletion/orphan selfie retention cleanup.
- [ ] Test admin/non-admin/member/anon behavior and provision production admin only through verified owner-controlled process.

No production SQL or storage changes were made.


### Safety moderation and blocking — 2026-12-16

- [x] Compared live production/dev report, block, match and like schemas, constraints, RLS policies, grants, triggers and RPCs.
- [x] Found production report RLS exists but authenticated SELECT/INSERT grants are missing.
- [x] Found production missing admin report list/review RPCs.
- [x] Found production missing block-after-insert cleanup trigger and secure unmatch RPC.
- [x] Found residual anon/authenticated REFERENCES/TRIGGER/TRUNCATE grants on reports and blocks.
- [x] Created production-specific safety moderation/blocking draft, dependent on shared report columns and identity admin helper.
- [ ] Decide report evidence retention/anonymization when either account is deleted.
- [ ] Test report submission/review, block cleanup, unmatch ownership and all grants before deployment.

No production SQL was executed.


### Account deletion and safety moderation completion gates — 2026-12-16

- [x] Created payment audit retention draft to align production FK with source account-deletion intent (ON DELETE SET NULL).
- [x] Reviewed delete-account Edge Function source: recent reauthentication, typed email/phrase, fail-closed storage enumeration and deletion, then Auth deletion.
- [x] Confirmed production release client has report/block actions but no unmatch RPC UI yet; development client has unmatch flow.
- [ ] Deploy/test delete-account Edge Function only after confirming required production secrets and storage RPC are installed.
- [ ] Port/test unmatch UI in a separate client change; don't assume it exists in current production release.
- [ ] Owner decision: report evidence retention/deletion/anonymization period.
- [ ] Test payment audit row survives test-user deletion with user_id NULL.

No production database or Edge Function changes were made.


### Production-release safety UI port — 2026-12-16

- [x] Scanned exact release `index.html` and `app.js` for safety/admin/account-deletion entry points.
- [x] Confirmed basic Discover report and block inserts exist in release app.
- [x] Confirmed release app lacks blocked-members management, admin report queue, identity admin UI, account deletion UI and unmatch RPC UI.
- [ ] Port the tested development safety/admin/account-deletion UI and required markup/styles into release branch, preserving existing release design and checking for duplicate IDs/listeners.
- [ ] Verify report/block/unmatch/delete flows end-to-end against a disposable test account before production rollout.


### Report retention decision — resolved 2026-12-16

- [x] Owner chose anonymized retention rather than cascade deletion or identified retention.
- [x] Production-specific account-deletion draft updated: both reporter/reported references become nullable and SET NULL; before Auth deletion, report rows involving that account lose both participant links, free-text details, moderator notes and reviewer link; anonymized_at is set.
- [x] Retained fields are limited to category, status and timestamps; no identity snapshots or reversible identifiers.
- [ ] Validate the draft after the shared safety foundation is applied to a disposable test database/account.
- [ ] Verify admin report queue gracefully labels rows with NULL reported_user_id as anonymized reports.
- [ ] Apply only after explicit production migration approval.


## Group 1 database migration implementation — source mapping checkpoint (2026-12-16)

- [x] Extract and map all 31 development-only public tables to their originating source migrations.
- [x] Map the six shared-table families with missing production columns to their source migration chains.
- [x] Reconcile the 68 missing routine names to their feature/security migration families.
- [x] Record production-specific conflicts: notification type + nullable match_id, admin identity isolation, settings FK retention, payment-history SET NULL, report anonymization.
- [ ] Complete signature/body/search_path/EXECUTE-grant review for every routine.
- [ ] Complete predicate-level table/Storage/Realtime policy and ACL reconciliation.
- [ ] Replace source-snapshot candidate bundles with smaller production-specific migration files, generated with the Supabase CLI and guarded by preflight assertions.
- [ ] Run the complete ordered migration sequence on an isolated production-shaped database, including RLS, Storage, deletion, webhook, rollback and forward-fix tests.
- [ ] Obtain owner approval and execute a controlled production rollout only after all tests pass.

**Checkpoint commit:** `c2370e98c240ad39e603a57836bff4ee5ec81c7b` on `production-release-2026-12-16`. The dependency-map draft was expanded with the exact table/source mapping and routine-family mapping. No SQL was executed against production or development; no staging branch was created; no production deployment occurred.


### Group 1 routine security metadata review — 2026-12-16

- [x] Read-only development routine metadata audit captured signatures, return types, SECURITY DEFINER status, owner, search_path, ACL and definition hashes.
- [x] Identified 14 SECURITY DEFINER public routines retaining `search_path=public, auth`, plus `amora_list_owned_storage_objects(uuid)` retaining `search_path=pg_catalog, storage, public`.
- [x] Flagged `private.handle_new_amora_user()` default ACL for explicit trigger-only hardening.
- [ ] Individually review and schema-qualify those routine bodies before production packaging.
- [ ] Verify exact client/Edge Function signatures and final grants.
- [ ] Run security advisors and RLS actor-matrix tests on isolated production-shaped staging.


### Group 1 SECURITY DEFINER search_path remediation draft — 2026-12-16

- [x] Reviewed all 14 public SECURITY DEFINER routines whose development catalog retained `search_path=public, auth`; their bodies use schema-qualified application/auth references.
- [x] Reviewed the service-role-only storage inventory function body; its storage reference is schema-qualified and it checks the service-role claim.
- [x] Created `supabase/production/drafts/20261216_security_definer_search_path_hardening_DRAFT.sql` to set empty search_path and revoke direct API execution from the private auth trigger helper.
- [ ] Confirm production/candidate presence of `private.handle_new_amora_user()` before including its ACL statement.
- [ ] Execute and verify the hardening draft on isolated production-shaped staging.
- [ ] Run full actor/permission tests after the routine changes.


### Production existing-routine reconciliation — 2026-12-16

- [x] Compared production and development function signatures, security mode, search_path, ACL and definition hashes.
- [x] Confirmed production signup trigger is attached and identified the outdated DOB regex / missing duplicate-username error handler.
- [x] Confirmed production public settings RPC is SECURITY DEFINER while source target is SECURITY INVOKER with an allowlisted view/RLS policy.
- [x] Confirmed production block helper is SECURITY DEFINER while source target uses a caller-scoped private helper and invoker wrapper.
- [x] Identified preference-blind match notifications and missing incognito visibility checks in existing production function bodies.
- [x] Confirmed production payment processor logic matches source semantics and retained its service_role-only contract pending replay tests.
- [x] Created production-specific signup and existing-routine reconciliation drafts.
- [ ] Apply these drafts only on isolated production-shaped staging and run the full actor/behavior tests.


### Signup trigger defect proof — 2026-12-16

- [x] Ran a read-only PostgreSQL regex test: legacy DOB pattern fails on a valid ISO date; corrected `[0-9]` pattern passes and rejects malformed text.
- [x] Added this evidence to the Group 1 migration dependency map.
- [ ] Apply the correction only on isolated staging and verify full disposable signup behavior before production approval.


### Static migration draft consistency review — 2026-12-16

- [x] Added the Moment expiry default and integrity CHECK to the consolidated shared foundation.
- [x] Marked the overlapping shared-column draft as superseded to prevent duplicate application.
- [x] Tightened report/block ACL drafts to revoke all API-role table privileges before granting exact member operations.
- [ ] Validate these consolidated drafts in a disposable production-shaped database.


### PostgreSQL version and payment processor equivalence — 2026-12-16

- [x] Confirmed production and development are both PostgreSQL 17.12.
- [x] Confirmed normalized function-body hash for `process_amora_membership_payment(text,timestamptz)` is identical in both projects; preserve the production body and service-role-only ACL.


### Exact missing-routine source map — 2026-12-16

- [x] Expanded the routine mapping from feature families to exact source migration chains for all 68 development-only public routine names.
- [ ] Verify each exact overload/signature/default argument and final definition body against client/Edge Function call sites and the production baseline.


### Group 1 final RLS / grants / Storage / Realtime audit — 2026-12-16

- [x] Compared public policy counts and exact shared-table policy definitions: production 36, development 70.
- [x] Identified old permissive policies on profiles, messages, Moments, payment/subscription records and skin purchases.
- [x] Identified direct profile_likes INSERT privilege/policy that bypasses the final server-side like RPC. Later live catalog check confirmed profile_passes has no DELETE grant in either environment; no pass-undo feature is currently exposed.
- [x] Verified ten development internal tables have no anon/authenticated table grants and are intended to remain server-only.
- [x] Identified production API-role special table grants and unsafe postgres-owner default privileges.
- [x] Created production ACL hardening draft, including default privileges for future postgres-owned public tables.
- [x] Compared Storage buckets/policies; created explicit profile-media, chat-media and verification-selfies production bucket/policy draft.
- [x] Confirmed profile-media is referenced by current app.js for gallery and voice intros but is not created by a checked-in source migration.
- [x] Confirmed notification client subscribes to public.notifications but production publication currently contains only public.messages; created publication draft.
- [x] Confirmed no client Postgres Changes subscription was found for Moments/profiles/matches; those client channels use Broadcast/Presence or regular reads.
- [ ] Validate all RLS changes with anon, owner, other member, matched, blocked, admin, scoped staff and service_role actors on isolated staging.
- [ ] Validate all three Storage buckets with owner/non-owner/matched/admin actors, public profile-media read behavior, and account-deletion cleanup.
- [ ] Validate notification INSERT/UPDATE delivery through Realtime after publication change.
- [ ] Validate service_role Edge Function operations after table ACL hardening and test default privileges for future public tables.


### Notification event CHECK defect — 2026-12-16

- [x] Confirmed production and development both restrict `notifications.type` to `new_match`.
- [x] Compared all notification trigger source files and identified eight emitted event types.
- [x] Created a production-specific CHECK compatibility draft to accept exactly those eight event types.
- [ ] Apply and verify on isolated staging before installing event triggers; note source/dev also needs this correction.


### Direct client write feature/maintenance gap — 2026-12-16

- [x] Scanned app.js direct write calls and matched them against final development table grants and policies.
- [x] Confirmed profile_passes direct upsert is intentional; keep authenticated SELECT/INSERT only. Development implements pass undo through `undo_last_amora_pass()` SECURITY DEFINER RPC; do not grant direct table DELETE. Production lacks the RPC until migrations are applied, and the release UI does not currently expose undo.
- [x] Confirmed profile_likes direct INSERT must be revoked; client uses send_amora_like RPC.
- [x] Confirmed profile_skin_selections direct writes must be revoked; client uses select_amora_profile_skin RPC.
- [x] Identified direct message/Moment/pass writes not independently guarded by final feature/maintenance policies.
- [x] Added narrow direct-write feature/maintenance and storage upload gate draft.
- [ ] Test feature-off, maintenance, admin bypass, safety/report/block exceptions and owner-delete behavior on isolated staging.


### Additional direct-write RLS hardening — 2026-12-16

- [x] Strengthened direct pass upsert policy to reject self-passes, incognito targets and either-direction blocks while preserving the client upsert contract.
- [x] Strengthened Moment comment/like INSERT policies to reject expired Moments, not just unapproved Moments.
- [ ] Validate these stricter predicates against real member actor scenarios in isolated staging.


### Candidate bundle static coverage verification — 2026-12-16

- [x] Confirmed all 31/31 missing public tables have CREATE TABLE statements across the seven candidate bundles.
- [x] Confirmed all 68/68 missing public routine names have function definitions across the seven candidate bundles.
- [x] Confirmed all 15/15 known shared-column gaps appear in the candidate SQL.
- [ ] Validate SQL execution, overload/default-argument contracts, dependency ordering, data backfills, RLS/Storage behavior and rollback in isolated staging.


### Candidate bundle destructive-statement scan — 2026-12-16

- [x] Static scan found no DROP TABLE, DROP COLUMN, direct TRUNCATE, Auth-user UPDATE or migration-history INSERT statements in the seven candidate bundles.
- [x] Confirmed DELETE statements are inside member/feature RPC bodies and Speed Dating queue cleanup routines, not standalone table-clearing migration steps.
- [ ] Verify all function side effects and data backfills with pre/post row counts on isolated staging.


### Account-deletion Storage inventory hardening — 2026-12-16

- [x] Reviewed the live development storage inventory RPC and current delete-account Edge Function.
- [x] Identified that owner metadata lookup alone may miss future service-role-created objects.
- [x] Added a service-role-only path fallback for avatars, Moments, profile-media, verification-selfies and chat-media.
- [ ] Test owner metadata present/absent, cross-user isolation, pagination over 500 objects and removal batches over 100 on isolated staging.


### Exact routine signature/security contract — 2026-12-16

- [x] Captured all 68 development routine full argument lists (including defaults), identity signatures, return types, SECURITY DEFINER flags, search_path settings and EXECUTE ACLs in `AMORA_GROUP_1_ROUTINE_CONTRACT.md`.
- [ ] Compare final bundled definitions against the contract and verify all client argument/return shapes.
- [ ] Complete per-function authorization and actor tests in isolated staging.


### Production owner-admin bootstrap runbook — 2026-12-16

- [x] Added a manual owner-admin bootstrap runbook with exact production Auth UUID verification, safe SQL template and verification/rollback checks.
- [ ] After schema staging and release approval, verify the intended production owner Auth UUID and provision exactly that account. Do not copy the development admin UUID.


### Client/database contract audit — 2026-12-16

- [x] Compared app.js and payment Edge Function direct table references against both live catalogs: 33 distinct tables referenced; all 33 exist in development.
- [x] Identified 18 client-referenced tables absent from production; all 18 appear in candidate bundle CREATE TABLE coverage.
- [x] Compared effective anon/authenticated privileges for the client-referenced tables in both environments.
- [x] Confirmed production still has direct profile_likes INSERT and profile_skin_selections INSERT/UPDATE; the shared RLS reconciliation draft removes these RPC-bypass paths.
- [x] Confirmed production member_reports currently lacks authenticated SELECT/INSERT privilege while development has both; exact intended report client grant must be verified in candidate SQL and staging.
- [x] Compared all six existing production public routine definitions with development and documented behavior differences in the client/database audit report.
- [x] Checked 41 explicit client RPC argument-object call sites against development argument names; no name mismatch found.
- [ ] Verify all 33 client table contracts, effective grants and returned column shapes after isolated migration execution.
- [ ] Verify final changed existing routine definitions, RPC result shapes, authorization and feature gates with runtime actors.
- [ ] Test Paystack webhook replay/idempotency and account deletion against disposable synthetic accounts.
- [ ] Complete browser smoke tests against the migrated schema.


### Routine body comparison — 2026-12-16

- [x] Compared all 68 candidate routine bodies with the current development catalog definitions.
- [x] Confirmed 66 direct body matches.
- [x] Traced the two remaining body differences to the later guarded, idempotent incognito patch in bundle 5; it updates `get_amora_recommendations` and `send_amora_like` after their latest definitions and skips already-patched bodies.
- [ ] Validate that patch and all routine definitions execute successfully on an isolated production-shaped database.
- [ ] Verify post-migration routine ACLs, search_path settings, return contracts and actor-level behavior.


### Private routine source coverage — 2026-12-16

- [x] Compared all 10 development private routine bodies against the candidate source; all 10 match.
- [x] Documented the additional development-only `private.are_users_blocked` helper; production's existing public routine retains caller-participant scoping and is not broadened.
- [ ] Validate private routine creation, grants and trigger invocation on isolated staging.


### Live Edge Function deployment comparison — 2026-12-16

- [x] Compared deployed Edge Function inventories: development has six active functions; production has two.
- [x] Verified production `initialize-paystack-payment` source is byte-for-byte identical to development and current GitHub source.
- [x] Verified production `paystack-webhook` source is byte-for-byte identical to development and current GitHub source.
- [x] Confirmed production `verify_jwt=false` for both payment functions; their handlers enforce bearer-token validation/signature validation internally.
- [ ] Deploy and test `delete-account` only after its database RPC, Storage inventory fallback, secrets and disposable account tests are ready.
- [ ] Deploy and test `manage-push-subscription`, `send-push-notification` and `amora-turn-credentials` only after push/TURN secrets and DB prerequisites are verified.
- [ ] Confirm the KSh 70 `obsidian-diamond` one-off skin purchase remains in product scope before release.
- [ ] Verify production Paystack payment settlement and webhook replay/idempotency with disposable test references.


### Group 1 five-area follow-up — 2026-12-16

- [x] Compared the 14 public SECURITY DEFINER routines with `search_path=public, auth` in the routine contract against the hardening draft: exact 14/14 coverage.
- [x] Confirmed the extra storage-inventory routine is created by the separate P60 draft and must exist before the search_path hardening draft runs.
- [x] Confirmed production's private signup trigger is attached to `auth.users`; candidate bundle 07 replaces its function body. Keep signup smoke tests as a required staging gate.
- [x] Reviewed candidate bundle source ordering and retained the hard dependency: widen the existing notification type CHECK before candidate bundle 02 is applied as a whole or before any notification event trigger is installed.
- [x] Read-only production catalog verified member_reports reporter-only SELECT and reporter-bound INSERT RLS; the missing authenticated SELECT/INSERT table grant is supplied narrowly by the safety draft.
- [x] Corrected live grant audit: production profile_passes is SELECT/INSERT only, but development also has authenticated DELETE plus an unused own-pass DELETE policy. The release client exposes no pass-undo workflow, so the shared-RLS draft now drops that policy and explicitly revokes DELETE to align the release with production.
- [x] Updated release app.js to use send_amora_like(p_to_user_id) instead of direct profile_likes upsert.
- [x] Updated release app.js to use select_amora_profile_skin(p_skin_id) instead of direct profile_skin_selections upsert.
- [x] Added owner-only verification-selfie Storage DELETE policy for failed upload cleanup.
- [x] Audited current/development Storage object path conventions against the account-deletion inventory fallback.
- [x] Rechecked live migration history: production 18 applied migrations through 20261215205605; development 81 through 20261216072912; candidate bundles cover 80 post-baseline migrations and exclude the core schema snapshot for explicit production-baseline reconciliation.
- [x] Static execution-harness scan of all seven bundles found no concurrent-index/materialized-view refresh, VACUUM, CREATE DATABASE, ALTER SYSTEM, Auth-user writes, or migration-history writes.
- [x] Corrected notification CHECK draft ordering: run after notification schema readiness but before event producer triggers and before bundle 02 as a whole.
- [x] Recorded that bundles 06 and 07 have no explicit BEGIN/COMMIT blocks; migration-runner atomicity must be proven or source migrations split before execution.
- [ ] Obtain a no-cost isolated PostgreSQL environment or explicitly approve a quoted Supabase branch cost; no branch was created ($0.01344/hour quote).
- [ ] Test the changed release app RPC calls in browser against an isolated migrated schema.
- [ ] Add/test cleanup of the previous selfie object when a rejected verification request is resubmitted.
- [ ] Run the complete Storage actor matrix, migration dependency sequence, and post-hardening routine actor tests on isolated production-shaped staging.

All checks above are source/catalog checks unless explicitly marked read-only live catalog verification. No SQL migration, Storage change, Edge Function deployment, or production release was executed.


- [x] Ran read-only Supabase security advisors for production and development.
- [x] Recorded production SECURITY DEFINER warnings for public settings, caller-scoped block helper and visible-membership RPC; preserve intended authenticated/public calls only with their internal checks and actor tests.
- [x] Recorded leaked-password protection disabled in both projects as an Auth configuration follow-up.


### Supabase staging branch attempt — 2026-12-16

- [x] Owner explicitly approved the quoted staging branch compute price of USD 0.01344/hour.
- [x] Supabase cost confirmation was obtained for a branch at the quoted hourly rate.
- [x] Attempted to create `amora-staging-2026-12-16` from production project `jxhisqoyacqxpgcadsom`.
- [x] Supabase rejected branch creation with `Branching is supported only on the Pro plan or above`; organization remains on Free plan.
- [x] Rechecked production branch inventory: only the existing `main` branch is present; no staging branch was created and no branch compute charge started.
- [ ] Create isolated staging only if a no-cost supported alternative is established or the owner later chooses a plan that supports branching.
- [ ] Execute production-specific migration sequence and integrity/security tests in that isolated environment.
- [ ] Verify preservation of production member/payment data using pre/post baselines and disposable synthetic fixtures; do not use production data as disposable test data.

**Decision:** Do not upgrade or incur additional costs automatically. Production and development remain unchanged. A GitHub Actions/local Supabase test harness may be evaluated, but it must first demonstrate a faithful production baseline; static checks or a generic PostgreSQL container alone do not satisfy production-shaped validation.


### Group 5 payments and memberships audit — 2026-12-16

- [x] Review production Paystack initialization and webhook function status/source; both are active and retain source-level authentication/signature/transaction verification.
- [x] Cross-check agreed Free/Plus/VIP/Premium prices against checkout source, database payment validation and release plan cards.
- [x] Read-only review of payment/subscription schema, constraints, owner-scoped RLS and function execution ACL.
- [x] Capture production payment/subscription/skin-purchase row counts; all three tables currently contain zero rows.
- [x] Document findings and blockers in `AMORA_GROUP_5_PAYMENTS_MEMBERSHIPS_AUDIT.md`.
- [x] Commit app membership lookup changes so dashboard and skin UI ignore not-yet-started/expired periods.
- [x] Prepare (but do not apply) renewal/skin-trigger SQL draft: `drafts/20261216_group_5_renewal_expiry_DRAFT.sql`.
- [x] Update plan-page and Terms copy to disclose non-refundable paid memberships, including after account deletion; retain preview no-payment notice.
- [ ] Execute and validate renewal/expiry migration on an isolated production-shaped database, including grants, trigger attachment, concurrent callbacks and boundary cases.
- [ ] Verify Paystack live-mode activation, settlement destination and KES settlement readiness in provider dashboard.
- [ ] Verify production Paystack secret presence by name/status only; never expose or retrieve secret values.
- [ ] Complete successful, failed, invalid-signature, amount/currency/email mismatch, replay and concurrent webhook tests with disposable accounts in Paystack test mode.
- [ ] Verify Free/Plus/VIP/Premium entitlements, renewal, upgrade/downgrade and expiry using disposable test accounts.
- [ ] Implement and test least-privilege admin payment/subscription reporting after a verified admin authorization model exists; production `public.amora_admins` was absent in the earlier audit.
- [ ] Verify payment history owner isolation and approved account-deletion payment retention behavior.

**Group 5 boundary:** Source changes and a SQL draft are committed, but the migration has not been executed. No production payment was initiated, no webhook was invoked, no production SQL was written, no Edge Function was deployed, and no secret value was accessed. Live settlement and runtime behavior remain unverified.


### Group 5 follow-up source fixes — 2026-12-16

- [x] Confirmed production's existing profile-skin enforcement trigger is attached to INSERT and UPDATE on `profile_skin_selections`.
- [x] Confirmed the production release calls `select_amora_profile_skin(text)`, but that RPC is absent from production; added an authenticated-only, SECURITY DEFINER, timestamp-gated implementation to the un-applied Group 5 draft.
- [x] Confirmed the selection table is owner-readable only; added a safe Discover RPC draft that returns only currently entitled skins for discoverable profiles, and updated release `app.js` to use it.
- [x] Updated release skin entitlement labels for Free/Plus/VIP/Premium tiers and added a Free-skin fallback when a previously selected paid skin expires.
- [x] Updated early-renewal draft to serialize separate payment references for the same user, preserve remaining paid time, link payment to subscription, and close expired active rows.
- [x] Verified release `app.js` parses successfully; verified all 30 SVG skin symbols are present and the six luxury/one-time skin cards have matching SVG symbols.
- [x] Recorded a new critical account-deletion retention mismatch: production `membership_payments.user_id` is NOT NULL with ON DELETE CASCADE, conflicting with the approved payment-history retention approach. One-time skin purchases also currently cascade on account deletion.
- [ ] Validate the expanded SQL draft on an isolated production-shaped database, including function ACLs, trigger behavior, renewal concurrency, expiry boundaries and public skin visibility.
- [ ] Resolve payment-history and pending-payment handling during account deletion with Group 3 before rollout.
- [ ] Verify Paystack live mode, KES settlement destination and secret presence by name/status only.
- [ ] Run the full Paystack initialization/webhook and entitlement test matrix.
- [ ] Implement payment reporting only after the admin authorization model is verified.
- [ ] Group 5 remains incomplete and is not approved for paid production launch. No production SQL, deployment, secret access or live payment was performed in this follow-up.


### Group 5 Paystack test preparation — 2026-12-16

- [x] Rechecked active production Paystack Edge Function versions and read their current source through Supabase.
- [x] Confirmed membership and Obsidian KSh amounts are server-defined and KES-only; confirmed webhook verifies Paystack transaction state and customer email before granting membership.
- [x] Added `AMORA_GROUP_5_PAYMENT_TEST_PLAN.md` with initialization, webhook, replay/concurrency, entitlement, expiry, retention and provider-readiness test cases.
- [x] Identified additional code blockers: failed/cancelled provider events are ignored, Obsidian retries overwrite prior references, membership initialization permits multiple pending attempts, pending-account deletion is unresolved, and there is no pending-payment reconciliation worker.
- [ ] Fix the above payment-attempt lifecycle issues in version-controlled Edge Function source and review before deployment.
- [ ] Resolve account-deletion retention and pending-charge handling with Group 3.
- [ ] Verify Paystack live activation, KES settlement and webhook configuration in the provider dashboard.
- [ ] Verify required Edge Function secrets by name/status only (no secret-value access).
- [ ] Run test-mode scenarios in an isolated production-shaped environment; Supabase branching is blocked by the Free plan.
- [ ] Implement payment reporting after admin authorization is verified.
- [ ] Group 5 remains incomplete; no production SQL, function deployment, live payment, or secret access was performed.


### Group 5 source-control and payment lifecycle — 2026-12-16

- [x] Captured active production `initialize-paystack-payment` v5 source in the release branch as a review baseline (not deployed from GitHub).
- [x] Captured active production `paystack-webhook` v4 source in the release branch as a review baseline (not deployed from GitHub).
- [x] Added a lifecycle remediation design covering immutable attempts, duplicate checkout protection, webhook state transitions, reconciliation, and deleted-account callbacks.
- [ ] Implement immutable payment-attempt records and idempotent state transitions after schema and Group 3 account-deletion review.
- [ ] Add provider-verified pending-payment reconciliation; never fail attempts solely because they are old.
- [ ] Compile/type-check and test revised Edge Functions in an isolated environment before deployment.
- [ ] Group 5 remains incomplete. No production SQL, function deployment, live payment, or secret access was performed.


### Group 5 — Deno validation result — 2026-12-16

- [x] GitHub Actions run `49807752623` passed; Deno type-checks completed for both candidate payment Edge Functions.
- [ ] SQL draft and runtime Paystack scenarios still require isolated integration testing.


## Group 5 — Payment lifecycle validation update (2026-12-16)
- [x] Implement release-branch candidate handling for failed Paystack events without downgrading successful payments.
- [x] Preserve immutable Obsidian Diamond provider-attempt references and make entitlement processing idempotent.
- [x] Prevent multiple pending membership checkouts with an application guard and partial unique index.

### Live release gate recheck — 2026-12-17

- [x] Rechecked production/development migration histories, Supabase branches, Edge Function inventories and current security/performance advisor snapshots; evidence: `AMORA_20261217_LIVE_RELEASE_GATE_RECHECK.md`.
- [x] Confirmed production still has only the two Paystack Edge Functions; four supporting functions remain development-only and must not be deployed before prerequisites/tests.
- [x] Confirmed no isolated staging branch exists and production remains unchanged. Supabase branching is unavailable on the current Free plan; the previous $0.01344/hour branch quote does not itself enable branching on Free.
- [ ] Group 1 production-specific migrations remain unexecuted and unvalidated. Do not advance dependent deployment groups until an isolated production-baseline test environment exists.
- [ ] Resolve advisor findings through reviewed migration/configuration changes; do not blanket-revoke SECURITY DEFINER RPCs or add broad policies to server-only tables.


### Live feature-gate reconciliation — 2026-12-17

- [x] Rechecked all eight production feature-setting keys and confirmed draft key names match live settings.
- [x] Rechecked current production Moments, interaction and Storage policies, RLS status and bucket privacy/limits.
- [x] Confirmed production lacks the three helper functions required by the feature-gate repair draft; that draft is therefore not executable against the current production baseline.
- [x] Confirmed nine supporting feature tables remain absent from production, including communities, events, group dates, music shares and super likes.
- [x] Added `AMORA_20261217_LIVE_FEATURE_GATE_RECONCILIATION.md` with the live catalog evidence and corrected dependency order.
- [ ] Build and validate helper/view/grant migrations and missing feature schemas on isolated production-shaped staging before applying any restrictive feature-gate policy.
- [ ] Add and validate Moment expiry enforcement; production currently has no `expires_at` column/active-only read policy.


### Account-deletion retention reconciliation — 2026-12-17

- [x] Rechecked live payment, skin-purchase and moderation-report foreign keys and nullability.
- [x] Confirmed production payment, skin-purchase and both report participant references are NOT NULL with ON DELETE CASCADE; this would delete financial/moderation history on Auth deletion.
- [x] Added `AMORA_20261217_ACCOUNT_DELETION_RETENTION_RECONCILIATION.md` with the required nullable/SET NULL migration design and disposable test matrix.
- [ ] Implement and test the retention migration, including NULL-aware admin/RLS/RPC behavior and deleted-account webhook tombstones, on isolated staging before any account-deletion deployment.


### Production feature-flag helper foundation draft — 2026-12-17

- [x] Compared exact development source definitions for `is_amora_admin()`, `is_amora_feature_enabled(text)`, `is_amora_app_available()` and the invoker-safe public settings view/RPC.
- [x] Confirmed production lacks `amora_admins`, `amora_public_feature_flags` and all three helper functions; confirmed current public settings keys and base-table columns.
- [x] Added `drafts/20261217_feature_flag_admin_helper_foundation_DRAFT.sql`, isolated to the helper/view/grant dependency layer and preserving an empty admin roster until a verified owner bootstrap.
- [ ] Review/replay this helper foundation on isolated production-shaped staging; verify all three API roles and the view's security-invoker behavior before installing restrictive feature/maintenance policies.


### Group 3 TURN authorization design — 2026-12-17

- [x] Re-read live development TURN Edge Function v2 and current prelaunch call-client request behavior.
- [x] Mapped the exact conversation and Speed Date context identifiers and participant columns from the client/database contracts.
- [x] Added `AMORA_GROUP_3_TURN_CREDENTIAL_AUTHORIZATION_DESIGN.md` covering server-side participant/block checks, durable rate limiting, shorter credential TTL, client request changes and test matrix.
- [ ] Implement server authorization and rate limiting with the matching client contract; validate on isolated staging before production deployment.


### Production shared-column and Moment-expiry draft — 2026-12-17

- [x] Rechecked live production constraints and columns for profiles, messages, Moments, reports, notifications and profile likes.
- [x] Extracted final source contracts for verification protection, message media/sticker/read receipt metadata, 24-hour Moment expiry and priority-like metadata.
- [x] Added `drafts/20261217_shared_column_and_moment_expiry_DRAFT.sql` with the production-specific additive columns, Moment active-only table/storage policies and explicit staging test matrix.
- [ ] Validate the helper prerequisite, policy replacement behavior, existing Moment backfill and message constraints on isolated production-shaped staging.
- [ ] Deploy complete incognito visibility, read-receipt, media Storage and priority-like RPC/quota paths with the matching client; columns alone do not enable these features.


### Notification contract recheck — 2026-12-17

- [x] Rechecked live notification constraints in both production and development; both still allow only `new_match` and require `match_id`.
- [x] Confirmed the seven non-match notification types emitted by source producers are incompatible with the current development constraint too; development cannot be treated as passing this integration contract.
- [x] Revalidated the existing eight-type compatibility draft and documented the required target-table/FK/index/producer order in `AMORA_20261217_NOTIFICATION_CONTRACT_RECHECK.md`.
- [ ] Apply and test the correction on isolated staging before any notification producer deployment or production rollout.


### Account-deletion retention validation — 2026-12-17

- [x] Reconciled live production FK/nullability and owner-approved anonymized report retention.
- [x] Reused the existing `drafts/20261216_account_deletion_payment_retention_DRAFT.sql`, which makes payment links nullable, changes Auth FKs to SET NULL, and anonymizes reports through a BEFORE DELETE trigger.
- [x] Verified GitHub Actions run `49810993362` applied the retention draft to a disposable PostgreSQL 17.12 production-shaped fixture; assertions passed for payment retention, late captured_unapplied handling, participant anonymization, reviewer-only deletion and Deleted member queue labels.
- [ ] Replay the same migration against an isolated full production baseline and verify the prerequisite moderation/admin foundation before production application.


### TURN authorization migration draft — 2026-12-17

- [x] Added `drafts/20261217_turn_credential_rate_limit_DRAFT.sql` with participant verification for matched conversations and active Speed Date sessions, bidirectional block checks, service-role-only execution and a serialized rolling issuance limit.
- [ ] Review rate threshold and provider TTL against legitimate reconnect behavior; validate concurrent requests and authorization on isolated staging.
- [ ] Update the TURN Edge Function and matching client to submit context type/ID/partner ID before enabling credentials in production.

### Group 3 function source versioning — 2026-12-17

- [x] Copied exact active development source snapshots for `send-push-notification`, `manage-push-subscription` and `amora-turn-credentials` into `supabase/functions/` on the release branch and recorded their source SHA-256 values in the Group 3 audit.
- [x] Confirmed `delete-account` source was already tracked on the release branch.
- [x] Deno type-check all four release Edge Function candidates and static contract checks passed in release validation run 154;

### Public profile-media privacy review — 2026-12-17

- [x] Compared live production/development Storage buckets and exact profile gallery table/object policies.
- [x] Identified that the source's public `profile-media` bucket can serve media directly even when gallery metadata RLS hides a private/non-discoverable profile.
- [x] Added `AMORA_20261217_PUBLIC_PROFILE_MEDIA_PRIVACY_REVIEW.md` with a private-bucket/signed-URL design and release gate.
- [ ] Choose and implement the intended gallery media privacy model before creating `profile-media` or shipping gallery upload; separately review existing public avatar URL visibility.


### TURN Edge Function candidate hardening — 2026-12-17

- [x] Updated the release-branch TURN Edge Function candidate to require call context/partner IDs, verify the bearer user, reserve issuance through the service-role-only authorization/rate-limit RPC, map authorization errors safely and shorten ICE credential TTL to one hour.
- [ ] Update the matching client request contract, Deno-compile and run unauthorized/authorized/rate-limit/upstream-failure tests on isolated staging before deployment.


### Account deletion function source alignment — 2026-12-17

- [x] Reconciled the release candidate with the coordinated deletion-lock SQL draft. The current release candidate uses `amora_begin_account_deletion`, `amora_cancel_account_deletion` and `amora_list_owned_storage_objects`; all are defined in the existing storage inventory draft.
- [x] Restored the lock-aware release candidate rather than the older active development v9 snapshot. It serializes uploads against deletion, inventories Storage objects and cancels the lock on failure.
- [x] Confirmed the existing storage inventory SQL and account-retention SQL passed disposable PostgreSQL CI assertions in run `49810993362`.
- [x] Deno type-check for the lock-aware Edge Function passed in CI run `49812119570`.
- [ ] Exercise the function's authenticated Supabase Auth/Storage cleanup and all error branches against an isolated Supabase project before deployment.


### Owned Storage inventory and upload lock — 2026-12-17

- [x] Confirmed production `storage.objects` contains both `owner_id text` and `owner uuid` columns.
- [x] Reused `drafts/20261216_storage_account_deletion_inventory_DRAFT.sql`, which adds service-role-only inventory, a single-flight deletion lock and an upload gate that serializes against in-flight avatar/Moment uploads.
- [x] Confirmed CI run `49810993362` passed Storage ownership/path-fallback, lock acquisition, concurrent-delete rejection, upload blocking and lock-cancellation assertions.
- [ ] Replay against isolated production-shaped Supabase Storage and validate every actual production policy before deployment.


### Profile skin monetization scope restored — 2026-12-17

- [x] Removed the standalone KSh 70 Obsidian Diamond checkout action from the release client; Obsidian Diamond now follows the Premium membership entitlement like the original tier-based skin plan.
- [x] Updated the membership payment initializer candidate to reject new standalone paid-skin checkout requests while preserving webhook reconciliation for legacy in-flight skin payment references.
- [x] Updated the skin card label to `Premium included` and removed the client-side paid-ownership lookup for selecting this skin.
- [ ] Validate the Premium entitlement RPC and any legacy paid skin payment reconciliation on isolated staging before release.


### Server-side tier-based skin entitlement draft — 2026-12-17

- [x] Rechecked live development trigger, selection RPC and visible-skin lookup; all three still treat Obsidian Diamond as a paid purchase.
- [x] Added `drafts/20261217_tier_based_skin_entitlements_DRAFT.sql` to align the database trigger/RPC/profile lookup with Obsidian Diamond being Premium-included.
- [ ] Replay after the membership-plan helper and feature-gate prerequisites on isolated staging; test Free/Plus/VIP/Premium and expired entitlements before release.


### Skin scope PWA cache refresh — 2026-12-17

- [x] Bumped the release client script to `app.js?v=42`, updated the service-worker precache to the same asset version, and advanced the cache name to `amora-auth-v56` so tier-based skin changes are not masked by the previous cached script.
- [ ] Verify install/update behavior and skin selection in the final browser/device test phase.


### Account-deletion lock lease recovery — 2026-12-17

- [x] Added a 30-minute renewable lease to the account-deletion upload lock; expired locks no longer block uploads indefinitely and a new request can replace an expired lease.
- [x] Added service-role-only renewal RPC and updated delete-account to renew before each inventory page, each media removal batch and final Auth deletion.
- [x] Expanded Storage SQL assertions for lease renewal, expiry recovery, reacquisition and request-ID isolation.
- [x] Release validation run 54 passed the updated lease/renewal assertions and Deno checks for the account-deletion function.


### Notification compatibility disposable test suite — 2026-12-17

- [x] Strengthened the notification compatibility draft so `new_match` and `new_message` must retain a non-NULL `match_id`, while event-linked types can use NULL match IDs.
- [x] Added a minimal PostgreSQL fixture and assertions for all eight emitted types, invalid types, match-link requirements and NULL uniqueness behavior under `tests/sql/notifications/`.
- [x] Added the notification fixture/apply/assert steps to `.github/workflows/amora-release-validation.yml`.
- [x] Release validation run 54 passed the notification compatibility fixture and all eight notification-type assertions; event-specific foreign keys/partial unique indexes still follow target-table creation.


### Release foundation disposable test harness — 2026-12-17

- [x] Added `tests/sql/release-foundation/bootstrap.sql` with a production-shaped Auth/Storage/profile/Moments/messages/notification/membership/conversation/Speed Date fixture.
- [x] Added P00/P10 assertions for invoker-safe public settings, maintenance/admin behavior, protected verification, incognito defaults, 24-hour Moment expiry across rows/comments/likes/media, message media constraints and deferred Priority Like metadata.
- [x] Added Premium-tier skin entitlement assertions proving Obsidian is Premium-included without a paid purchase, plus expiry behavior.
- [x] Added TURN participant/block/session/rate-limit assertions for the service-role reservation RPC.
- [x] Added the disposable release-foundation database job to `.github/workflows/amora-release-validation.yml`.
- [x] Release validation run 54 passed the disposable feature-flag, Moment, message, tier-based skin and TURN SQL assertions. This validates the drafts against the committed production-shaped fixture only; it is not a substitute for isolated Supabase staging.


### Supabase Edge Function deployment configuration — 2026-12-17

- [x] Added `supabase/config.toml` with explicit JWT verification matching the live function inventory: manual-auth Paystack initializer/webhook and secret-auth push sender are gateway JWT-disabled; account deletion, push subscription management and TURN credentials require JWT verification.
- [x] Omitted a project ref so deployment cannot silently link to production from this release repository.
- [ ] Verify the config with the installed Supabase CLI and deploy only to isolated staging after prerequisites and secrets are validated.


### Prelaunch client alignment — 2026-12-17

- [x] Updated `amora-prelaunch` client to send TURN context type, context ID and partner ID for matched conversations and active Speed Date sessions; the release candidate Edge Function validates these fields against the database.
- [x] Updated the prelaunch TURN function source and explicit JWT config, but did not deploy it because the reservation RPC migration is still unvalidated/unapplied.
- [x] Removed standalone Obsidian KSh 70 checkout from prelaunch UI and initializer source; Obsidian is labeled Premium-included.
- [x] Kept Obsidian selection temporarily disabled in prelaunch until the development database's legacy paid-skin entitlement guard is replaced by the tier-based migration; this avoids a misleading button that would fail server-side.
- [x] Refreshed prelaunch PWA cache to `amora-auth-v145` and `app.js?v=127`; the HTML script URL and service-worker precache are aligned.
- [ ] Apply and validate the tier-based skin migration and TURN reservation migration in isolated staging before enabling Obsidian selection or deploying the secure TURN function.


### Prelaunch client validation workflow — 2026-12-17

- [x] Added `.github/workflows/amora-prelaunch-validation.yml` on `amora-prelaunch` to run `node --check app.js`, verify TURN context and Premium skin product-scope invariants, check PWA asset/cache alignment and Deno-type-check the updated TURN/payment/account-deletion Edge Function sources.
- [x] GitHub Actions run 19 passed: JavaScript syntax, TURN context, Premium skin scope, removal of the old standalone skin price label, membership-only refund wording, PWA cache assertions, and Deno checks for payment/TURN/account-deletion functions.


### Prelaunch membership entitlement timing — 2026-12-17

- [x] Updated the prelaunch skin membership lookup to require both `current_period_start <= now()` (or NULL) and `current_period_end > now()` (or NULL), matching the server-side entitlement functions.
- [x] Refreshed the prelaunch asset version to `app.js?v=127` and service-worker cache to `amora-auth-v145`; aligned the HTML script URL and workflow assertions.
- [x] Prelaunch source/PWA static checks passed in GitHub Actions run 432 (12 checks) and the dedicated validation workflow run 19. Runtime tier display remains blocked on the isolated database entitlement migration.


### Release browser-client validation — 2026-12-17

- [x] Extended `.github/workflows/amora-release-validation.yml` to run `node --check app.js` and assert the Premium-included Obsidian scope, absence of standalone skin checkout, initializer rejection and matching release PWA cache (`app.js?v=42`, `amora-auth-v56`).
- [x] Release validation run 53 passed the browser-client scope check, Deno type-checks, payment/retention/Storage checks and notification compatibility fixture. P00/P10 feature flags, Moment/message constraints and tier-based skin assertions passed. TURN assertions exposed a test-fixture role issue; corrected in the latest commit and rerunning in run 54.

### CI evidence and test-driven corrections — 2026-12-17

- [x] Fixed a disposable TURN test fixture that attempted to read the admin table before registering its test admin; the test now seeds the fixture-only admin explicitly.
- [x] Fixed the release-foundation public-settings assertion to count jsonb_object_keys() (PostgreSQL does not provide jsonb_object_length()).
- [x] Fixed a TypeScript index-signature error in send-push-notification; the release Deno type-check now passes.
- [x] Removed the dead one-time skin-purchase branch from the prelaunch Paystack initializer after CI exposed its incompatible union row type; membership payments remain supported.
- [x] Replaced repeated OR filters in the prelaunch skin membership lookup with a bounded active-subscription query and explicit period filtering, avoiding ambiguous repeated PostgREST or parameters.
- [x] Aligned index.html, service-worker.js, and the prelaunch validation assertion at app.js?v=126 / amora-auth-v143.
- [x] Dedicated prelaunch validation workflow run 11 passed; existing prelaunch static and database/payment wiring checks run 424 passed.
- [x] Release validation run 53 passed Deno type-checking and the full payment/retention/Storage/notification job; feature-flag/Moments/message and tier-based skin SQL assertions passed.
- [x] Release validation run 54 completed successfully across all three jobs: Deno Edge Function checks, payment/retention/Storage/notification SQL checks, and feature-flag/Moments/messages/skin/TURN SQL checks. No live Supabase schema/data changes or Edge Function deployments were made.

### Membership-only Paystack initializer cleanup — 2026-12-17

- [x] Removed the obsolete standalone skin-purchase branch from both release and prelaunch Paystack initializers; only membership payment attempts can be created, while non-empty `product` requests return HTTP 410.
- [x] Preserved legacy webhook reconciliation for historical skin-payment references without permitting new skin checkout attempts.
- [x] Release validation run 60 passed the membership-only initializer assertion, Deno type-checks, payment lifecycle SQL tests, account-deletion retention/Storage tests, notification compatibility, and the release foundation SQL suite.
- [ ] Paystack test-mode provider requests, live-mode/settlement readiness and isolated callback replay/concurrency tests remain open.

### Candidate bundle transaction consistency — 2026-12-17

- [x] Added explicit outer BEGIN/COMMIT wrappers to candidate bundles 06 and 07 so all seven ordered candidate bundles have consistent atomic execution boundaries.
- [x] Rechecked bundles 06/07 for CREATE INDEX CONCURRENTLY, VACUUM, ALTER SYSTEM and CREATE DATABASE; none were found.
- [x] Updated AMORA_GROUP_1_CANDIDATE_BUNDLE_STATIC_REVIEW.md with current byte counts, wrapper counts and the static scan result.
- [ ] Replay all seven bundles against an isolated production-shaped database and reconcile any runtime/production catalog conflicts before creating final production-specific migrations. No Supabase database was changed.
### Live production policy/trigger drop reconciliation — 2026-12-17

- [x] Compared all candidate bundle DROP POLICY/TRIGGER targets with the current production pg_policies/pg_trigger catalog using read-only queries.
- [x] Recorded exact name matches, absent source-only names, retained production policies and the old/new match-notification trigger handoff in AMORA_GROUP_1_CANDIDATE_BUNDLE_STATIC_REVIEW.md.
- [ ] Complete predicate-level policy/grant reconciliation and run the full ordered candidate sequence on isolated production-shaped staging. No live database changes were made.
### Profile skin direct-write privilege reconciliation — 2026-12-17

- [x] Read-only production/development grant comparison confirmed production currently grants authenticated INSERT/UPDATE on profile_skin_selections, while development does not.
- [x] Confirmed candidate bundle 02 revokes those direct-write grants; skin changes then use the maintenance-checked selection RPC, with the membership trigger as an independent tier guard.
- [x] Confirmed the disposable skin entitlement assertions already test the no-direct-write privilege boundary and passed in release validation run 54. No redundant RLS policy was added and no live grants were changed.
### Direct-write feature/maintenance gate validation — 2026-12-17

- [x] Extended the production-shaped release fixture with a source-like `profile_passes` table/policy and a message INSERT policy so the restrictive gates are tested against real permissive write paths.
- [x] Added CI coverage for message, pass, Moment, comment, like and Moment-media inserts; maintenance blocks ordinary members, admin bypass remains, avatar uploads remain available, Moments-off blocks Moments writes/media, and Discover-off blocks passes.
- [x] Release validation run 76 passed all three jobs, including the new direct-write gate SQL assertions. No live Supabase policy, grant or data changes were made.
### Membership refund wording alignment — 2026-12-17

- [x] Updated the prelaunch Terms so the non-refundable rule applies to completed membership purchases, with the legacy skin-purchase clause clearly limited to purchases made before standalone skin checkout was paused.
- [x] Prelaunch validation run 19 passed the membership-only refund wording assertion and all Edge Function checks; prelaunch static checks run 432 also passed.
- [ ] Final legal review and country-specific consumer-law compliance remain before public launch.
### Expanded Discover/profile privacy gate verification — 2026-12-17

- [x] Direct profile SELECT is constrained by a restrictive policy: public Discover visibility, incognito exceptions, mutual-block denial, existing matches, active Speed Date sessions, and shared community/group-date/event contexts.
- [x] Shared-context helpers honor their respective feature flags; disabling all shared contexts removes unrelated profile, membership-tier and skin visibility.
- [x] SECURITY DEFINER Like/Super Like/Undo Pass/Profile Boost/boosted-profile lookup RPCs now enforce maintenance and Discover state; Like/Super Like also enforce incognito and block privacy.
- [x] Recommendation RPC excludes incognito profiles; astrology compatibility RPC checks maintenance and Discover.
- [x] Direct match INSERT is gated by Discover and maintenance; new conversation INSERT is gated by maintenance while existing matches can still start conversations with Discover off.
- [x] Release validation run 118 passed all three jobs, including the expanded SQL assertions, tier-based skin privacy tests, TURN tests, Edge Function checks and payment/retention/Storage checks.
- [ ] Full ordered candidate migration replay against an isolated production-shaped database and deployment remain blocked by the absence of an isolated Supabase staging branch on the current Free plan. No live database changes were made.
### Feature-off read visibility verification — 2026-12-17

- [x] Add restrictive Moments read gates for moments, comments, likes and media; own-content management access remains.
- [x] Add restrictive read gates for Communities, Group Dates, Events and Music shares; own membership/RSVP/share records remain accessible for cleanup.
- [x] Verify shared-context profile visibility is controlled by its corresponding feature flag, with mutual blocks overriding relationship exceptions.
- [x] Release validation run 140 passed all three jobs: feature/privacy/skin/TURN SQL, payment/retention/Storage SQL, and Edge Function/browser static checks.
- [ ] Full candidate migration replay and deployment remain pending isolated production-shaped staging access. No live schema, data, or Edge Function deployment changes were made.
### Group 3 Edge Function hardening and prelaunch sync — 2026-12-17

- [x] Bound JSON payloads for account deletion (4 KiB), push webhook (8 KiB), push subscription management (8 KiB), TURN credentials (2 KiB), membership payment initialization (4 KiB) and Paystack webhook (32 KiB).
- [x] Push subscription management validates provider host, HTTPS, credentials/port, base64url keys, a 20-device account cap and ownership-safe insert/update behavior that avoids cross-account endpoint transfer races.
- [x] TURN checks provider configuration before consuming a reservation slot; account deletion still requires recent reauthentication and explicit phrase/email confirmation.
- [x] Paystack initializer explicitly rejects standalone paid-skin products; webhook verifies signed success/failure events and processes membership payment callbacks through the idempotent database RPC.
- [x] Synchronized the hardened delete-account, push sender, push subscription, TURN, Paystack initializer and Paystack webhook sources into `amora-prelaunch`.
- [x] Prelaunch validation runs 27 and 440 passed after the four non-payment function sync; payment source sync validation runs are pending.
- [ ] Test authorized/unauthorized/malformed/replay/upstream-failure Edge Function behavior against isolated Supabase Auth, Storage, Paystack test mode and Cloudflare TURN; confirm required secret names/status only.
- [ ] Deploy and verify production functions only after the ordered SQL prerequisites pass on isolated production-shaped staging.
### Follow-up release hardening — 2026-12-17

- [x] Complete explicit transaction wrappers for all seven candidate SQL bundles (bundle 04 gained BEGIN; bundle 05 gained COMMIT; bundles 01–03 and 06–07 already had wrappers).
- [x] Require app availability for non-owner/non-admin direct profile reads, so maintenance closes profile visibility even for existing matches and shared social contexts.
- [x] Add a disposable SQL assertion for maintenance profile visibility while preserving own-profile access.
- [x] Preserve the participant-scoped block helper in the disposable fixture; remove the duplicate unscoped helper.
- [ ] Re-run the latest release SQL/static validation. The prior run 112 failed at skin-function creation because that run's fixture revision lacked the block helper; the fixture correction is now committed, but no new GitHub Actions run has been observed for the latest commits.
- [ ] Isolated production-shaped Supabase staging and deployment remain blocked by the Free-plan branch restriction. No production or development database changes were made.

### Group 4 — Password recovery implementation — 2026-12-17

- [x] Added a forgot-password request form on the prelaunch login flow using Supabase Auth reset email delivery and a generic response that does not disclose whether an email is registered.
- [x] Added PASSWORD_RECOVERY event handling and URL-session fallback so reset links open the dedicated password-recovery page.
- [x] Added 12–128 character strong-password validation, confirmation matching and Supabase updateUser password update; successful recovery keeps the member signed in.
- [x] Updated the prelaunch app asset and service-worker cache versions and added CI contract assertions for the recovery forms, event, redirect and cache.
- [x] Prelaunch validation run 37 passed: browser JavaScript syntax, password-recovery form/event/redirect/cache contract, TURN context contract, skin product scope and Edge Function Deno checks.
- [ ] Verify Supabase Auth redirect allowlist includes the exact deployed app URL and perform a real email reset using a disposable account. No live signup or password-reset email has been sent.

- [x] Follow-up review added password-recovery to the unauthenticated navigation allowlist and public-page restore list; otherwise the forgot-password link would have been redirected to Home. The public-navigation, expired-link, URL-token cleanup and Auth-readiness assertions passed in prelaunch validation run 53; browser syntax and all three Edge Function Deno checks passed. Prelaunch static checks run 466 also passed.

- [x] Recovery flow follow-up: password-recovery is public to logged-out visitors, expired links return to a clear request form, and Supabase recovery tokens are removed from the address bar after session parsing. App/service-worker cache and static contract checks were advanced accordingly; latest follow-up changes passed in prelaunch validation run 53 (JavaScript syntax, recovery contract, TURN/skin contract and Deno checks).

- [x] Added a resend-confirmation control to the login page, using Supabase Auth resend with the same deployed-page redirect and generic responses that avoid exposing account-confirmation status. Prelaunch validation run 63 and static checks run 476 passed after this addition, including JavaScript syntax, the Auth recovery/resend contract, PWA asset integrity, payment wiring and Edge Function Deno checks.

### Group 5 — Membership payment return flow — 2026-12-17

- [x] After a verified successful membership payment, the prelaunch client now refreshes membership entitlements, profile skins/badge and the member profile rather than relying on a later page reload.
- [x] Prelaunch validation run 67 and static checks run 480 passed after the payment-return refresh change, including JavaScript syntax, payment wiring, PWA integrity and Edge Function Deno checks.
- [ ] Verify the full checkout → provider return → webhook → idempotent subscription grant flow in Paystack test mode with a disposable account; this has not been exercised against the provider or deployed Edge Functions.

- [x] Prelaunch validation run 68 passed the static assertions for Plus/VIP/Premium KES price amounts, KES checkout currency and the GitHub Pages payment callback URL, alongside browser syntax and Edge Function type checks.

- [x] Prelaunch validation run 70 passed additional static checks for member JWT authentication, HMAC-SHA512 webhook signature verification, Paystack transaction verification, KES amount/currency matching, idempotent membership RPC processing and retained late charges for deleted accounts.

### Group 6 — Staff scope separation — 2026-12-17

- [x] Added a disposable PostgreSQL staff permission test covering owner-only grants/revocation, support-only staff access, non-admin status, denial of owner-only staff audit/permission management, member denial, support reply audit attribution and immediate revocation.
- [x] Added release CI steps to apply the support ticket, staff permission, scope enforcement and permission-audit migrations in a disposable database before running the new staff assertions.
- [x] Added prelaunch static checks confirming moderation, verification, member lookup, payments and health scopes remain disabled in the staff UI until their server-side tools are implemented; prelaunch run 71 passed.
- [x] Release validation run 197 passed all three jobs. The disposable PostgreSQL job passed staff permission separation/audit, profile/message/Moment, notification, TURN, skin, direct-write, feature-read and maintenance assertions; the independent payment/account-deletion/Storage job also passed. Deno and release-client static checks passed.
- [ ] Repeat the full actor matrix on a faithful production-shaped Supabase staging environment and confirm production-specific object names/data before deployment. The disposable fixture is not a full production clone; no live database was changed.

- [x] The first disposable run successfully passed all staff permission separation/audit assertions; it then exposed a duplicate owner fixture seed in the subsequent profile/admin assertions. The fixture seed is now idempotent, and the full release harness is being rerun.

### Group 7 — Super Like and Priority Like implementation coverage — 2026-12-17

- [x] Added disposable tests that extract the exact Super Like RPC from candidate bundle 05 and Priority Like RPC from candidate bundle 06, then exercise Free/Plus/VIP/Premium daily quotas, serialized per-member quota locking, active-period expiry, incognito/block rejection and authenticated-only RPC ACLs.
- [ ] Run the expanded disposable release workflow and resolve any fixture/source mismatches. These are database harness checks only; full two-account Discover/like/match UI tests remain in Group 10 final QA.

- [x] The first expanded run passed the new Free/Plus/VIP/Premium Super Like and VIP/Premium Priority Like quota/privacy/ACL assertions. It then exposed an obsolete assertion that still expected the Priority Like column to be absent; that assertion now requires the column and atomic RPC together, and the fixture's Premium subscription is restored after expiry testing for downstream skin assertions. Full rerun #212 is pending.

- [x] The expanded quota suites passed in run 210; the following baseline Discover assertion then detected that the new Super Like tests had inserted a like pair used by an earlier incognito test. The quota suites have been moved to the end of the disposable PostgreSQL sequence so their test data cannot contaminate baseline match/Discover fixtures. The new full-order rerun is pending.


## 2026-12-18 live security remediation and release recheck

- [x] Re-ran the production catalog inventory: 18 public base tables, 6 public routines and 20 applied production migrations.
- [x] Confirmed development remains at 49 public base tables, 74 public routines and 81 applied migrations; production still lacks 31 public tables and 68 public routines.
- [x] Applied production migration `20261218030924_harden_amora_security_and_fk_indexes`: optimized the two messages RLS policies, added the two missing FK-supporting indexes, and began moving public settings to invoker rights.
- [x] Applied production migration `20261218031020_align_public_feature_flags_invoker_view`: added the security-invoker `amora_public_feature_flags` view, restricted anon/authenticated to the two public setting columns and eight allowlisted keys, and routed the public settings RPC through the view.
- [x] Verified anonymous public settings RPC and view reads; verified anon/authenticated cannot read `updated_by` or `updated_at`; verified the RPC is SECURITY INVOKER and the view has `security_invoker=true`.
- [x] Supabase advisors no longer report the public-settings SECURITY DEFINER warning, missing RLS policy on `amora_global_settings`, message RLS initplan warnings, or the two unindexed FK warnings.
- [ ] Leaked-password protection is disabled; Supabase documents it as Pro plan and above, while the organization is Free. Owner must decide whether to upgrade; no plan change was made.
- [ ] Complete actor-level tests for the two remaining authenticated SECURITY DEFINER functions (`are_users_blocked` and `get_amora_visible_profile_memberships`).
- [ ] Observe the five unused-index warnings under real workload before considering any removal; two indexes were just added to support foreign keys and may naturally remain unused in a fresh/low-traffic database.
- [ ] Revoke unnecessary `REFERENCES`, `TRIGGER` and `TRUNCATE` privileges from `anon` and `authenticated` on `member_reports`, `profile_passes`, `profile_skin_purchases` and `user_blocks`, then validate service-role Edge Function and member workflows. Live `has_table_privilege` checks confirmed these privileges are currently true; use the existing ACL hardening draft only after isolated staging.
- [ ] Revoke authenticated direct `INSERT`/`DELETE` on `profile_likes` and direct `INSERT`/`UPDATE` on `profile_skin_selections`; these bypass the quota/entitlement-aware RPC paths. Preserve the intentional `profile_passes` INSERT and `user_blocks` INSERT/DELETE contracts.
- [ ] Resolve the like-quota reset path: `send_amora_like` counts current `profile_likes` rows, while authenticated DELETE is granted in both production and development. With no unlike action in the release client, revoke DELETE/policy or implement immutable daily usage before exposing unlike.
- [ ] Finish Storage owner/non-owner/matched actor tests and the complete production-vs-development dependency contract.

**Process deviation requiring explicit attention:** These two narrow migrations were applied directly to production before the isolated production-shaped staging gate was available, contrary to the migration build plan's normal rule. Their catalog/RPC checks passed, but staging validation has not. No further production DDL or Edge Function deployment should proceed until an isolated production-baseline test path and release approval exist.

**Working branch:** `production-release-super-like-fixture-fix`. The two applied migration files and a detailed remediation record are included on this branch. GitHub Actions validation is being used to correct the existing disposable Super Like quota fixture collision; the production client and database have not been released as a full-feature deployment.


### 2026-12-18 disposable CI regression result

- [x] GitHub Actions run `50216044414` passed all three jobs: Deno Edge Function type-check, feature/privacy/skin/TURN PostgreSQL fixture tests, and payment/account-deletion/Storage PostgreSQL fixture tests.
- [x] Isolated Super Like quota actors, restored the Premium membership fixture after skin-expiry assertions, and aligned Priority Like blocked-pair test actor IDs.
- [ ] Do not treat this as a production-shaped staging pass: the CI fixture does not yet recreate the complete live production schema, Supabase-managed Auth/Storage behavior, all live ACLs, or the full migration sequence.


### Group 2 — no-cost production schema export prepared (2026-12-18)

- [x] Added a manual-only, confirmation-gated GitHub Actions workflow for a schema-only production export; it has no push/PR trigger and uses read-only CLI dump plus catalog-only metadata queries.
- [x] Added a metadata SQL file covering API grants/default ACLs, RLS/function metadata, Storage buckets/policies, Realtime publication and migration history.
- [x] Owner confirmed `AMORA_PRODUCTION_DB_URL` is configured as a GitHub Actions secret. The export workflow was separated into PR #6 targeting `main`; it is not merged and has not been run.
- [ ] Restore the schema into a local Supabase stack and prove the production baseline, then apply/test candidate migrations there. The workflow is not yet run and Group 2 remains open.

- [ ] Before release client rollout, set `communities_enabled`, `events_enabled`, `group_dates_enabled` and `music_enabled` to false while their production tables/RPCs are absent; re-enable only after the full feature dependencies pass staging. Current live values are true; no flag changes were made in this remediation.


### 2026-12-18 follow-up audit and CI confirmation

- [x] Rechecked live production API-role ACLs read-only: unnecessary REFERENCES/TRIGGER/TRUNCATE remain on member_reports, profile_passes, profile_skin_purchases and user_blocks; authenticated direct INSERT/DELETE remain on profile_likes; authenticated direct INSERT/UPDATE remain on profile_skin_selections. No live grants were changed.
- [x] Compared production and development definitions of are_users_blocked(uuid,uuid) and get_amora_visible_profile_memberships(uuid[]). Both are authenticated-only with empty search_path. Production membership-visibility function lacks development's maintenance gate and incognito exceptions; actor-test cases and the exact discrepancy are recorded in AMORA_20261218_SECURITY_DEFINER_ACTOR_TEST_GAP.md. No live functions were changed.
- [x] Corrected shared RLS draft to revoke authenticated DELETE as well as INSERT on profile_likes. The current client has no unlike action, and deletion can replenish the row-count-based daily quota. Verified the amended draft content after commit.
- [x] Latest branch head 9bb365c02057adc7137ee92f84c63ec223ceac03 passed GitHub Actions run 50216921879 (run #251): all three jobs succeeded — Deno/client checks, feature/privacy/skin/TURN PostgreSQL fixture, and payment/retention/Storage PostgreSQL fixture.
- [ ] Run the manual production schema-only export after owner review/merge of PR #6 and addition of the public age recipient as `AMORA_EXPORT_AGE_RECIPIENT`. The `AMORA_PRODUCTION_DB_URL` secret is already configured. Dispatch with the explicit confirmation input, decrypt the one-day artifact locally, and restore it into local Supabase for production-shaped tests. PR #6 is intentionally separate from the broader release PR #4.
- [ ] Restore the schema-only export into a local Supabase stack and validate the production baseline, migration order, grants, RLS actor matrix, Storage and Realtime behavior. Disposable CI success is not a full production-shaped staging pass.
- [ ] Continue withholding production DDL, Edge Function deployments, feature-flag changes and PR merge until the staging path, test gates and owner approval are complete.

- [x] Latest branch head 9bb365c02057adc7137ee92f84c63ec223ceac03 passed run #251 (50216921879); all three jobs and their assertions completed successfully.
- [x] Confirmed repository default branch is `main`. Split the read-only export workflow and metadata SQL into separate draft PR #6 targeting `main`, because GitHub manual workflow dispatch requires the workflow to be present on the default branch. Closed superseded draft PR #5 (wrong base). PR #6 is not merged and no workflow has run.


### 2026-12-18 encrypted export workflow hardening

- [x] Added age encryption before artifact upload because the repository is public; plaintext schema and metadata files are removed from the runner before artifact upload.
- [x] Added required public recipient repository variable `AMORA_EXPORT_AGE_RECIPIENT`; private identity remains local/offline and is never stored in GitHub.
- [x] Moved PostgreSQL client and age installation ahead of the first production database connection, so tool-install failures occur before DB access.
- [x] Re-fetched the workflow and confirmed its three direct GitHub Actions dependencies remain pinned to full commit SHAs; pin review reports zero unresolved references.
- [x] Updated the Security Definer actor-test report to reflect that the database URL secret is already configured and to document the remaining PR #6 review/merge and age-recipient-variable prerequisites.
- [ ] Owner review and merge of PR #6; add `AMORA_EXPORT_AGE_RECIPIENT`; manually dispatch the confirmation-gated export; decrypt locally; restore into local Supabase and run the production-shaped migration/actor test matrix.
- [ ] Production release remains blocked on faithful baseline validation, security actor tests, ACL/RLS/Storage reconciliation and owner-approved release sequencing. No further production DDL or Edge Function deployment.

### 2026-12-24 live production inventory refresh

- [x] Used connected read-only Supabase inspection to verify production is ACTIVE_HEALTHY on PostgreSQL 17.12; no password or database URL changes required.
- [x] Corrected the production migration baseline: 22 applied migration rows through `20261224072218`, 20 public tables with RLS enabled.
- [x] Confirmed the admin helper and admin dashboard core are already in production migration history. Do not replay their draft SQL; their original migration files are not present in the repository migration directory, so preserve the live catalog definitions.
- [x] Confirmed owner-managed staff roles are not yet installed (`amora_admin_staff` / `is_amora_staff` absent).
- [x] Confirmed live payment processor still resets early renewals, has no NULL-owner guard, and production lacks `get_amora_membership_payment_status(text)`.
- [x] Confirmed live membership/skin payment and report participant foreign keys still cascade account deletion; retention migration remains unapplied.
- [x] Confirmed production app source still directly reads `membership_payments`; production Paystack functions are versions 7/6 and older than the hardened release source.
- [x] Recorded live ACL and advisor findings, including excess TRIGGER/TRUNCATE/REFERENCES grants and duplicate member-report indexes, in `AMORA_GROUP_5_PAYMENTS_MEMBERSHIPS_AUDIT.md`.
- [ ] Finish production-shaped migration replay and actor tests using the refreshed baseline; no production DDL, Edge Function deployment, payment config, secrets or live payment changes until the full gate and owner approval.

Important correction: earlier checklist references to 18 applied migrations and 6 or fewer production tables/migrations were stale. The read-only live catalog is now authoritative.

### 2026-12-24 member navigation cleanup and preview limit

- [x] Removed the regular member Dashboard page and its nav link; the permission-gated owner/staff Admin page remains separate.
- [x] Replaced the member dashboard data loader with a minimal membership badge refresh on My Profile; removed the unused dashboard notifications handler.
- [x] Added fallback from stale saved `dashboard` routes to Discover for signed-in members (or landing for signed-out users).
- [x] Updated PWA assets to `app.js?v=55` and service-worker cache `amora-auth-v68`.
- [x] Static release checks and all three CI jobs passed on commit `725169a55e304dadeb19ac819fcc3e09bef12d1d` (run `51549127719`).
- [ ] Vercel preview for the current UI commit is not yet available. The latest READY preview remains on earlier commit `4416a0e`; a new preview deployment was blocked by Vercel's `api-deployments-free-per-day` limit (over 100 deployments, retry after 24 hours). No production deployment was attempted.
- [ ] Re-open a fresh preview after Vercel's deployment limit resets, then visually verify the updated navigation on phone and desktop.

- [x] Read-only live feature-flag check confirmed communities, group dates, events and music are enabled while their feature tables are absent from the current production schema.
- [ ] Before the new client is released, either complete those feature schemas and access controls or obtain owner approval to disable those four flags. No production flags were changed.

### 2026-12-24 latest staging validation and preview safety

- [x] Corrected the moderation privacy fixture to use a third member who owns neither the legacy report nor the newly submitted report.
- [x] Full release validation passed on latest reviewed staging commit `819648f8256beeacccc6a6c371a8366725b564f5`: push run `51585823686` and PR run `51585831561`, each with all three jobs successful (Deno/browser checks, feature/privacy/skin/TURN PostgreSQL, payment/retention/Storage PostgreSQL).
- [x] Added static checks for read-only preview behavior, Premium-included Obsidian, no Moments Home shortcut, and matching PWA cache versions.
- [x] Added a preview-host guard: only the canonical production hostname may initialize the live Supabase client; Vercel branch previews do not initialize the production backend. Preview sign-up/login forms and membership checkout are disabled.
- [x] Verified a READY preview for commit `8273f52eecb5a6690ec909ca0d365d11b72a3581` returns HTTP 200 and serves the read-only preview notice, Premium skin copy, and no Home shortcut.
- [ ] Vercel reports the latest commits are deployment-rate-limited (retry after 24 hours). The newest safe READY preview predates the final sign-in-control ordering correction and workflow assertion; do not claim the newest commit is deployed. Existing preview is browse-only; do not use sign-up, login or payment.
- [ ] Production remains unreleased: PR #7 is open/draft/unmerged. No production SQL, Edge Function deployment, feature-flag change, live payment or production deploy was performed.
- [ ] Full production-shaped release remains blocked on a faithful restored production baseline and recovery proof; missing production staff/payment/retention foundations; missing Group Dates/Communities/Events/Music schemas and dependencies while their flags remain enabled; production Storage/Realtime/expiry reconciliation; and matching app/Edge Function cutover.
- [ ] Do not bypass these gates. The passing disposable suites validate the candidate SQL against controlled fixtures, not the full live Supabase baseline or provider settlement.


### 2026-12-24 social feature foundation and member UI tranche

- [x] Added production-specific Group Dates schema/RPC draft with match-only invites, 1–5 invite limit, host/member block checks, participant-only RLS, roster privacy, host cancellation and feature/maintenance gates.
- [x] Added Group Dates invite, response and cancellation notifications; cancellation notices are suppressed for blocked participants.
- [x] Added Communities schema/RPC draft with starter communities, creator auto-membership, join/leave, member counts, member-only posts, block-aware join/post visibility and feature/maintenance gates.
- [x] Added Community post notifications; blocked members do not receive notices for authors they have blocked or who blocked them.
- [x] Added Events schema/RPC draft with host RSVP, serialized capacity enforcement, block-aware RSVP checks, leave/cancel and aggregate RSVP counts.
- [x] Added Event RSVP and cancellation notifications; cancellation notices are sent only to unblocked attendees.
- [x] Added Music Discovery schema/RPC draft with discoverability/visibility and block-aware reads, owner-only deletion, and HTTPS allowlisting for Spotify, YouTube, Apple Music, SoundCloud, Deezer and Tidal.
- [x] Added member-facing pages and navigation for Group Dates, Communities, Events and Music, including create/join/post/RSVP/share actions and responsive styling.
- [x] Updated staging PWA assets to `app.js?v=61`, `styles.css?v=54`, service-worker cache `amora-auth-v75`.
- [x] Latest full CI run `51592255599` / run #1036 passed all three jobs, including isolated actor/privacy/feature/notification tests for the social modules, browser syntax/Edge Function checks, and existing payment/retention/Storage/messaging checks.
- [ ] These are staging-only migrations and client changes. None of the social schemas, notification triggers or new client pages has been applied/deployed to production.
- [ ] Remaining social release work: add content-report/moderation paths for community posts and events; reconcile notification Realtime delivery; validate final Storage/Realtime policies and feature gates against the production schema.
- [ ] Preview remains behind Vercel deployment quota. The existing READY preview is stale relative to the current branch and remains browse-only; do not sign up, log in or pay on it.
- [ ] Production remains unchanged and unreleased. PR #7 remains draft/unmerged; production SQL, flags, Edge Functions, Paystack configuration and live payments remain untouched.


### 2026-12-24 social Realtime and preview mode

- [x] Added a production-specific Realtime publication draft for notifications, Group Dates, Communities, community posts, Events and Music shares; existing messages publication entry is preserved.
- [x] Added isolated ordered fixture verifying publication membership, RLS, member-scoped notification reads and idempotent application.
- [x] Full CI run #1066 (`51593757040`) passed all three jobs, including social Realtime, all social actor tests, payment/retention/Storage/messaging tests, browser syntax and Edge Function checks.
- [x] Staging preview source now supports a sample-data member UI without Supabase initialization. Forms and data-changing controls are disabled; navigation and PWA installation remain available.
- [x] Current staging assets: `app.js?v=63`, `styles.css?v=54`, `amora-auth-v77`, service worker registration `?v=28`.
- [ ] Vercel preview deployment for the latest branch is blocked by the 100-deployments-per-day limit (retry after 24 hours). Existing READY preview `https://amoraconnect-9dl69diys-amoraconnect.vercel.app` is stale and remains browse-only; it does not contain the new demo member pages.
- [ ] Production still contains only `messages` in Realtime. No social publication, schema, flags, Edge Functions or client deployment has been applied to production.


### 2026-12-24 Paystack captured-unapplied hardening

- [x] Confirmed production payment status constraints do not allow `captured_unapplied`, while the staging webhook handles a provider-confirmed charge after account deletion using that status.
- [x] Added safe preflight and status extension to `20261216_group_5_payment_attempt_safeguards_DRAFT.sql` for both `membership_payments` and `profile_skin_purchases`.
- [x] Payment grants draft now requires the status safeguards first; no duplicate constraint replacement.
- [x] Added isolated tests that write and verify `captured_unapplied` in both ledgers, then restore the membership fixture to `successful` for the member-scoped status RPC test.
- [x] Full CI run #1092 (`51595436332`) passed all three jobs.
- [ ] Production payment constraints remain unchanged until approved migration sequence; no live charge/refund/provider configuration changes.


### 2026-12-24 social content moderation

- [x] Added content-target reporting for Community posts, Events, Group Dates and Music shares, with block/visibility/membership/feature checks and duplicate-report protection.
- [x] Added moderator-only content report list/detail RPCs and a separate admin content moderation panel; analyst access is denied and owner access retained.
- [x] Added Report actions on the four social content types. Existing member-report insert remains supported but direct client inserts cannot forge content targets.
- [x] Account deletion clears optional content target IDs/types when a report participant deletes their account; reviewer-only deletion preserves the target.
- [x] Added tests for all four content types, duplicate reports, blocked content, direct-write rejection, moderator review audit and role separation.
- [x] CI run #1141 (`51597983716`) passed all three jobs.
- [ ] This moderation foundation and its UI are staging-only; production remains unchanged.


## 2026-12-25 release verification checkpoint

- [x] Group 1 staging CI run #1189 (51748172516) passed all three jobs: payment/retention/Storage, feature/privacy/skin/TURN, and Deno Edge Function type-check.
- [x] Follow-up release-validation run 51748647907 also passed all three jobs after the latest cutover-runbook update.
- [x] Verified the current READY Vercel branch preview https://amoraconnect-4aoawm2ue-amoraconnect.vercel.app: app bundle returns successfully, preview guard executes before Supabase initialization, only synthetic sample identity is used, and sign-in/signup/write/payment controls are disabled.
- [x] Updated the cutover runbook with the latest read-only production catalog checkpoint and preview verification.
- [ ] Group 1 is NOT production-complete. A faithful isolated replay of the complete production schema/migration chain, Auth/Storage integration and actor/data-preservation matrix remains outstanding.
- [ ] Supabase staging branch creation is blocked on the current Free plan. The schema-only export workflow needs a valid protected AMORA_PRODUCTION_DB_URL secret; do not print or request its value in chat.
- [ ] Production payment safeguards/RPC/grants, social feature foundations, Storage buckets, notification Realtime publication, staff roles and other missing migration waves remain unapplied.
- [ ] PR #7 remains draft/unmerged. No production SQL, feature flag, Edge Function, Paystack configuration or canonical production deployment was changed by this checkpoint.
- [ ] Next safe step: resolve the approved read-only schema export credential path or establish a no-cost isolated environment capable of importing a full schema-only baseline; then replay the ordered production-specific migration candidates and run Auth/Storage/RLS/payment/account-deletion actor tests before asking for production-change approval.


### 2026-12-25 schema-export credential root cause correction

- [x] Inspected main workflow run #22 (`51023641846`) and its job logs. Secret-presence validation and URI parsing passed; `pg_dump` then failed with PostgreSQL password-authentication failure.
- [x] Identified that the injected password value is a literal placeholder, not a valid database password. This corrects earlier statements that the secret was already configured correctly. The secret name exists, but its value is unusable.
- [ ] Owner must privately replace the placeholder in GitHub Actions repository secret `AMORA_PRODUCTION_DB_URL` with the actual connection URI. Never paste the URI/password into chat or commit it.
- [ ] After that owner-side update, rerun the existing manual confirmation-gated schema-only export, then decrypt/restore the encrypted artifact locally and run the complete production-baseline migration and actor matrix.
- [ ] Do not rerun the export until the secret has been corrected. No production schema/data, feature flags, Edge Functions, Paystack settings or canonical deployment were changed by this failed run.
