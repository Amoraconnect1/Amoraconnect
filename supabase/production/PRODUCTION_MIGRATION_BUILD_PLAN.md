# AmoraConnect — Production Migration Build Plan

**Prepared:** 2026-12-16  
**Status:** Build specification; no production SQL executed.  
**Production project:** `jxhisqoyacqxpgcadsom`  
**Development source:** `amora-prelaunch` / Supabase project `lirnvuitsjiwpumaugev`

## Non-negotiable safety rules

1. Production is the source of truth for existing member, payment, subscription and message data. Every migration is additive or has a reviewed, explicit data-preserving replacement.
2. Never apply `20261214204248_amora_core_schema_snapshot.sql`; it is explicitly DEV-ONLY.
3. Never replay the 81 development migrations wholesale or fake their migration-history entries in production.
4. Do not run a DDL migration against production until it passes on an isolated staging clone with production-shaped data and the matching client.
5. Do not relax private buckets, RLS, or grants to make a UI upload/query work. Fix the precise ownership/participant policy.
6. Keep each feature disabled until its entire database, RPC, policy, storage, Realtime and Edge Function path is ready.
7. Back up production and capture a fresh schema snapshot immediately before any approved production rollout. Have a tested restore/forward-fix plan.
8. Supabase's 2026-10-30 Data API change means newly created public tables are not automatically exposed. Every table/function needs deliberate role grants in addition to RLS. See the cited Supabase change record in the release notes.

## Current confirmed baseline

- Production: 18 public base tables, 6 public routines, 18 applied migrations.
- Development: 49 public base tables, 74 public routines, 81 applied migrations.
- Every existing production public table has RLS enabled.
- Production's notification type check currently permits only `new_match`.
- Production lacks notification event columns/FKs for Moments, communities, events and music shares.
- Production lacks the current client feature tables, many RPCs and the `chat-media`, `profile-media`, and `verification-selfies` buckets.
- Production's current client is therefore not compatible with the full development client.

## Build architecture and dependency order

### P00 — Capture and freeze baseline
- Capture current production DDL, policies, grants, indexes, triggers, bucket definitions/object policies, Auth triggers and Realtime policies.
- Capture row counts and key integrity checks for existing production tables; do not export secrets or private member content into Git.
- Record production migration history and compare it with the actual catalog.
- Run `PREFLIGHT_READ_ONLY.sql` and retain output in the release record.
- Obtain an isolated staging project/branch only after its exact cost is displayed and explicitly approved by the owner.

**Exit:** baseline artifacts reviewed; staging isolated; backup/restore path known.

### P10 — Shared foundations and member profile contracts
Create only missing objects required by the current client, after checking source DDL:
- profile/match preferences and public profile details;
- discovery locations, safety settings and date plans;
- profile gallery and entitlement usage;
- username availability and signup validation dependencies.

Review the Auth signup trigger, DOB parsing and username uniqueness/race behavior against the actual production Auth schema before replacing anything.

**Exit:** profile/member data contract tests pass; private fields remain private; all new exposed tables have explicit grants plus RLS.

### P20 — Messaging and media
- Add message metadata and read receipt fields using source-defined types/checks.
- Create reactions and message preference tables.
- Create private `chat-media` bucket (20 MiB) and matched-conversation participant policies.
- Install read-receipt RPC only after verifying conversation membership, block checks, preference defaults, fixed search_path and explicit EXECUTE grants.
- Verify all storage paths use conversation ID + member ID; test other-member, blocked-member and unrelated-member access denial.

**Exit:** text/media/reactions/read receipts pass positive and negative access tests.

### P30 — Moments and notifications
- Add `moments.expires_at`; backfill existing rows to `created_at + 24 hours` exactly as source specifies.
- Apply final active-only Moment/comment/like read policies.
- Extend notification type constraint to the reviewed final allowlist before event trigger installation.
- Add event notification columns and foreign keys only after their target tables exist.
- Install private notification helpers and event triggers after preference tables and event tables exist.
- Preserve idempotency and remove duplicate match notification trigger behavior according to the final source migration.

**Exit:** expiry, visibility, preferences, event notifications and duplicate prevention tested.

### P40 — Safety, verification and moderation
- Create verification request and risk-flag structures.
- Create private `verification-selfies` bucket (5 MiB) with owner-only upload and admin-only review paths.
- Add report reviewer metadata and admin review RPCs.
- Apply final verification-member-update lock and moderation policies; members must never set their own verified/reviewer state.
- Review every SECURITY DEFINER function and every admin authorization boundary.

**Exit:** member cannot self-verify, change review metadata, read another member's private evidence, or invoke admin-only review.

### P50 — Membership entitlements, skins and payment support
- Reconcile current production plans, prices and existing subscriptions before adding entitlement accounting.
- Add usage/entitlement structures and the exact RPC contract expected by the client.
- Preserve existing Paystack payment and webhook flow; confirm idempotency, currency, amount, reference and subscription period handling.
- Restrict payment/subscription/skin purchase records to their owner and trusted admin/service roles.
- Test Free, Plus, VIP and Premium behavior and expiry/renewal transitions without mutating real paid accounts.

**Exit:** entitlement and payment integration tests pass with test-mode provider credentials.

### P60 — Social discovery extensions
Deploy in independent feature slices, not one giant transaction:
1. communities + membership + posts;
2. group dates + members;
3. events + RSVPs;
4. music shares;
5. boosts;
6. priority likes;
7. speed-date queue/sessions + Realtime signals;
8. astrology compatibility.

For each slice: tables → constraints/indexes → private helpers → RLS/grants → RPCs → triggers/Realtime/storage → client feature flag. Verify all participant, block, age, entitlement and feature/maintenance checks. Never expose private DOB or location details.

**Exit:** each slice passes member/member, owner/non-owner, blocked, anonymous and disabled-feature tests before its flag is enabled.

### P70 — Admin, staff, support and platform controls
- Create admin/staff permission model, activity/audit logs, support tickets/audit and global settings.
- Keep owner admin identity separate from staff scopes.
- Audit logs and sensitive admin tables remain service-role-only unless source explicitly requires otherwise.
- Apply public feature flags through an allowlisted SECURITY INVOKER view; expose no secrets or private configuration.
- Enforce maintenance and feature flags in server-side RPC/storage paths, not only navigation.

**Exit:** owner/admin/staff/member authorization matrix passes; staff cannot gain owner powers; audit trail is immutable to client roles.

### P80 — Push and external service integration
- Add push subscriptions and private member ownership policies.
- Deploy push/notification functions only after VAPID secrets and provider configuration are verified.
- Deploy TURN credential function only after relay credentials and expiry/security behavior are confirmed.
- Deploy account deletion only after the retention/refund/payment policy and all dependent rows/storage cleanup are tested.

**Exit:** push, TURN and deletion flows pass without exposing credentials or leaving orphaned private objects.

### P90 — Final hardening and release contract
- Apply only relevant FK indexes for tables that exist; do not run the dev-wide index migration blindly.
- Apply final policy consolidation and incognito visibility rules as a reviewed final set.
- Reconcile every table grant, sequence grant, function EXECUTE grant, storage object policy, trigger and Realtime policy.
- Regenerate client DB types/contract manifest and compare all direct table/bucket/RPC references in all client JS files, not just app.js.
- Run SQL tests, Supabase advisors, auth signup tests, RLS negative tests, storage ownership tests, payment webhook idempotency tests and browser QA.
- Merge the compatible client and production migrations only after all gates pass.

**Exit:** no missing client dependencies; no unexplained security warnings; production smoke tests pass; deployment URL verified.

## Production migration packaging standard

Each deployable migration must:
- have a unique timestamp generated by the Supabase CLI (never hand-invent one);
- be self-contained and ordered by dependencies;
- use explicit schema qualification and safe search_path for privileged functions;
- explicitly revoke PUBLIC/anon execution from privileged functions and grant only required roles;
- enable RLS on all exposed tables and add purpose-specific policies;
- explicitly grant only the table/column/function access required by the browser client;
- include indexes for its own foreign keys where justified;
- use idempotent DDL only where idempotency does not mask a conflicting production definition;
- include preflight assertions that fail closed on unexpected production state;
- include verification queries and a tested recovery/forward-fix procedure;
- never include secrets, production member data, or test accounts copied from production.

## Required test matrix

| Actor / scenario | Expected result |
|---|---|
| anon, any member table | no private row access; only deliberate public settings/availability RPC |
| authenticated member, own profile | permitted fields only |
| authenticated member, another profile | only approved public fields and only when discoverable |
| blocked pair | no messaging/media/like/notification/discovery bypass |
| matched participant | conversation content and media only for the two participants |
| unrelated authenticated member | denied access to private media, reactions and read receipts |
| ordinary member, admin RPC | denied |
| scoped staff, out-of-scope admin action | denied |
| owner admin | allowed only for authorized admin operations |
| feature disabled / maintenance active | server-side RPC and storage operation denied |
| payment webhook replay | idempotent; no duplicate entitlement |
| expired Moment | hidden from non-owner; no interaction through stale references |
| verification owner | can submit own evidence, cannot approve or set verified status |

## Current build status

- [x] Production/development inventory and initial client dependency scan.
- [x] Shared-column names and storage bucket gaps identified.
- [x] Notification type constraint and missing event FKs confirmed from production catalog.
- [x] Read-only preflight SQL added.
- [ ] Complete predicate-by-predicate RLS and storage policy diff.
- [ ] Complete all 81 source migration review and object-level mapping.
- [ ] Build executable production-specific migration files from exact reviewed source definitions.
- [ ] Create staging after explicit cost approval; validate all migrations and matching client.
- [ ] Production backup, execution approval and rollout.
- [ ] Production client release and live smoke tests.

**This plan is an engineering build specification, not a deployable migration. Production remains unchanged.**

## Supabase platform note

Supabase announced that, from 2026-10-30, public tables are no longer automatically exposed to the Data API. The production migration set must therefore include explicit grants for the intended roles alongside RLS. Supabase CLI v3 also defaults database commands to the local stack and requires explicit hosted targeting/confirmation; any future CLI deployment automation must be reviewed for that behavior.


## Migration-history reconciliation addendum — 2026-12-16

Production's migration history has 18 records and development's has 81. Production's recorded latest version is `20261215205605`, while development's is `20261216072912`. The histories have separate origins and cannot be reconciled by replaying or inserting development version records. The production release must use newly generated migration versions, each checked against the live catalog and the production-specific dependency graph. This is an explicit reason not to run the seven candidate source bundles as a single migration or use blanket schema push.


## Additional account-deletion dependency

Before enabling the delete-account Edge Function in production, install and verify the service-role-only `amora_list_owned_storage_objects(uuid)` RPC and storage inventory coverage, deploy the reviewed Edge Function with required Supabase secrets, and test failure-safe cleanup on disposable test accounts. Align `membership_payments.user_id` FK to `ON DELETE SET NULL` using `20261216_account_deletion_payment_retention_DRAFT.sql` so payment audit rows survive account deletion. Replace the report FK behavior with the owner-approved anonymization design in the following section. The release client currently lacks the development unmatch RPC UI and needs a separate tested client port.


## Approved report anonymization policy for account deletion

Product owner selected anonymized report retention on 2026-12-16. The account-deletion migration must run after the shared report foundation adds review fields. It makes reporter_id/reported_user_id nullable with ON DELETE SET NULL and installs a BEFORE DELETE auth.users trigger that clears both participant links, free-text report details, moderator review_note and reviewed_by, then stamps anonymized_at. It preserves only categorical reason, status and timestamps. No profile snapshots or reversible identity hashes are permitted. The admin report queue must display anonymized rows without trying to resolve a profile. Disposable-account tests are mandatory before production. No production SQL has been executed.


## Source validation checkpoint — 2026-12-16

The report anonymization draft was checked against the actual dev migration definitions and read-only production constraints. Production currently has the two expected CASCADE FK names; the dev report schema confirms the reason/status CHECK values and review fields. The trigger must unlink BOTH participant IDs when either participant deletes their account, not merely null the deleted user's ID. It also clears reviewer-authored notes when the reviewer alone is deleted. Dev admin queue already handles NULL identities. Required disposable-account tests remain outstanding; production changes remain unexecuted.


## Production Storage ownership checkpoint — 2026-12-16

Read-only inventory of the current production Storage catalog found two buckets: public `avatars` and private `moments`. All 9 current objects (8 avatars, 1 moment) have both `owner_id` and `owner` populated, and all use nested object paths. The Storage object catalog exposes the exact columns used by the ownership RPC (`bucket_id`, `name`, `owner_id`, `owner`). This supports the RPC's current ownership filter for the existing inventory, but it does not prove future service-role uploads will have owner metadata. Before enabling account deletion, test a member-uploaded object in each bucket and a service-role-created object; ensure ownership enumeration does not silently omit objects. The delete-account Edge Function remains undeployed in production, and no objects or accounts were modified.


## Group 1 execution checkpoint — production-shaped tests, ordering and deployment verification

**Verified 2026-12-16 using live read-only Supabase catalog queries and GitHub Actions records. No database writes, migrations, branch merges or production deployments were performed.**

### Production-shaped database test findings

| Check | Production | Development | Result |
|---|---:|---:|---|
| Public base tables | 18 | 49 | Confirmed |
| Public routines | 6 | 74 | Confirmed |
| Applied migrations | 18 | 81 | Confirmed |
| Latest migration | 20261215205605 | 20261216072912 | Separate histories; do not replay |
| Checked shared columns | 15 missing | 15 present | Production foundation still required |
| Notification type CHECK | only new_match | only new_match | Must widen before event producers |
| Storage buckets | avatars, moments | plus chat-media, profile-media, verification-selfies | Bucket creation and policies required |

Production row counts for seven key tables: profiles 1; messages 0; moments 0; notifications 0; member_reports 0; membership_payments 0; membership_subscriptions 0. Development counts: profiles 1; messages 0; moments 0; notifications 0; member_reports 0; membership_payments 1; membership_subscriptions 1. Neither live database provides a representative multi-member integration dataset. Do not use the lone production profile or the development payment row as a destructive test fixture.

Read-only checks passed for migration history, table/routine counts, all 15 shared columns, notification CHECK definitions, report FK definitions, storage bucket IDs/privacy/limits and key-table row counts.

**Test conclusion:** catalog/preflight validation is complete for the current baseline. Production-shaped migration integration tests, RLS actor-matrix tests, storage ownership tests, disposable-account deletion tests, webhook replay tests and rollback/forward-fix tests are NOT passed. They require an isolated database with the production baseline and synthetic test actors/data. Development is not a valid substitute because its schema is already ahead of production. No paid staging branch was created and no staging cost was incurred.

### Final migration dependency order (release sequence)

This is the ordered build sequence for production-specific migrations. Each wave may contain multiple small timestamped migrations; it is not permission to replay development migration files.

1. **P00 — Freeze and verify production baseline.** Back up, snapshot DDL/catalog, record data counts, policies, grants, triggers, storage and Realtime state. Confirm restore/forward-fix procedure.
2. **P05 — Shared-table compatibility foundation.** Add profile verification/incognito fields, message metadata/read receipt fields, Moment expiry, priority-like flag, report reviewer fields and notification event columns. Apply data-preserving backfills and checks. Widen the notification type CHECK before installing any event producer. Add event FKs only after target tables exist.
3. **P10 — Authorization root.** Create the empty admin registry, is_amora_admin() and least-privilege staff authorization primitives. Provision the owner admin separately after out-of-band UUID verification; never copy the development admin identity.
4. **P15 — Shared member/profile foundations.** Add match profiles, public profile details, discovery locations, safety settings, message and notification preferences, date plans, profile gallery and entitlement usage. Add username/discovery helper RPCs only after exact client signatures and privacy predicates are verified.
5. **P20 — Core communication and verification.** Add message reactions and private chat-media storage/policies after match/block helpers are present. Add verification requests and private verification-selfies storage after profiles.is_verified, admin authorization and member-update protection are in place.
6. **P25 — Social feature data foundations.** Add communities, group dates, events, music shares, boosts, priority/super likes and Speed Dating tables in separate feature slices. Add each slice's constraints/indexes before its RPCs and Realtime policies. Keep every feature disabled until its complete server/client contract passes.
7. **P30 — Safety, reports and moderation.** Add risk flags, report moderation RPCs, block cleanup and unmatch behavior after the admin root and shared report columns exist. Apply the owner-approved report anonymization/deletion retention behavior only after disposable-account tests.
8. **P35 — Notifications and push data.** Add notification event foreign keys after all target tables exist; add preference-aware event triggers only after the type CHECK, preference tables, helper functions and event tables exist. Add push subscriptions separately after ownership grants/RLS are tested.
9. **P40 — Membership and payment entitlements.** Reconcile production plan/subscription rows and Paystack contract first; add entitlement RPCs and usage enforcement. Harden payment records and preserve payment audit rows on account deletion. Do not infer production settlement from development test-mode success.
10. **P45 — Admin/support/reporting surfaces.** Add support tickets, activity/audit logs, staff permission audit and admin reporting after authorization primitives and all referenced tables exist. No development admin UUID or data is copied.
11. **P50 — Final feature/maintenance and privacy enforcement.** Apply final feature gates, maintenance restrictions, incognito predicates and policy consolidation only after all relevant tables, RPCs, storage buckets and source policies exist. Confirm restrictive policies do not block administrator cleanup or unrelated avatar/profile/verification flows.
12. **P60 — Account deletion and external services.** Install the service-role-only storage inventory RPC, test member and service-created object enumeration, then deploy account deletion only after report anonymization/payment retention and failure-safe cleanup pass. Deploy push/TURN functions only after credentials and auth boundaries are verified.
13. **P70 — Final hardening and release.** Add only justified FK indexes for tables that exist; reconcile all grants, SECURITY DEFINER EXECUTE rights, RLS/storage/Realtime policies; regenerate DB contract types; run the complete actor and client compatibility matrix; then deploy the matching client and run live smoke tests.

**Ordering validation:** the dependency sequence is explicit and ordered by prerequisites. It remains a reviewed build order, not an integration-test pass: source objects still need object-by-object production reconciliation and the full sequence must be executed against an isolated production-shaped database before production approval.

### Production deployment verification

- GitHub main currently points to 9800b325219eeff4353e979ca9c84e0df504f08d.
- Pages workflow run 49644364821 for that exact main commit completed successfully. Both build and deploy jobs completed successfully on 2026-12-15.
- The production release branch is separate and currently points to 15776899ca277ea94707d4bc9f6d9e9cbf2884ab; no push-triggered workflow run was found for that release-branch commit.
- The release branch is therefore NOT deployed to production. The successful Pages workflow proves the existing main commit was built and deployed; it does not prove the newer release branch, database migrations or Edge Functions are live.
- A direct live-site smoke fetch was not available through the current verification channel. Browser-level signup, login, member flows and production database smoke tests remain outstanding.

**Deployment conclusion:** existing production deployment pipeline status is verified successful for the current main SHA. New release deployment is not verified and must not be claimed as complete.


## Additional production routine reconciliation findings — 2026-12-16

The production baseline contains existing routines whose definitions differ materially from the final development source. These are included in the release plan even though they are not missing by name:

- **Auth signup trigger:** `private.handle_new_amora_user()` is already attached to `auth.users`, but its current DOB regex fails a valid ISO date. The final source corrects the regex to `^[0-9]{4}-[0-9]{2}-[0-9]{2}$` and maps the lower(username) unique-index conflict to a clean username-taken error. A PostgreSQL expression test confirmed the legacy regex fails and the corrected regex passes. Apply only after disposable signup tests.
- **Public settings:** production `get_amora_public_settings()` is SECURITY DEFINER, and `amora_global_settings` currently has RLS enabled with no policies. The final source uses a SECURITY INVOKER view over an eight-key allowlist, column grants and a matching RLS policy. Install the allowlisted view/policy before replacing the function.
- **Block checks:** production `public.are_users_blocked(uuid,uuid)` is SECURITY DEFINER. The final source uses a SECURITY INVOKER public wrapper over a private SECURITY DEFINER helper that verifies the caller is one of the supplied users. The production private schema needs narrowly scoped authenticated USAGE and helper EXECUTE grants.
- **Match notifications:** production's existing private match trigger helper does not respect notification preferences. Replace its body only after the preference table/helper exists; retain one canonical match trigger.
- **Profile membership labels:** production's existing `get_amora_visible_profile_memberships(uuid[])` lacks the final incognito visibility logic. Replace only after the incognito column and final visibility dependencies are present.
- **Payment settlement:** production's existing `process_amora_membership_payment(text,timestamptz)` matches source semantics for KES plan amount validation, row locking, idempotent successful status and subscription period update. Preserve its production implementation and service_role-only ACL unless later semantic review identifies a real difference.

New draft files:
- `supabase/production/drafts/20261216_security_definer_search_path_hardening_DRAFT.sql`
- `supabase/production/drafts/20261216_existing_routine_reconciliation_DRAFT.sql`
- `supabase/production/drafts/20261216_auth_signup_trigger_correction_DRAFT.sql`

All remain unexecuted. The source mapping and function metadata review are improved, but no draft is marked production-ready until it has passed preflight and behavior tests on an isolated production-shaped database.


## Final RLS, grants, Storage and Realtime packaging additions — 2026-12-16

The read-only production/development catalog comparison adds these explicit release items to the dependency sequence:

- **After P10/P15 and before client cutover:** apply `20261216_shared_rls_policy_reconciliation_DRAFT.sql`. This replaces old permissive profile/message/Moment/payment policies and removes direct authenticated INSERT on `profile_likes` so likes must pass through the quota/block/incognito-aware RPC. Do not add direct profile_passes DELETE grants/policies: both live catalogs grant authenticated SELECT/INSERT only. Development implements pass undo through the SECURITY DEFINER `undo_last_amora_pass()` RPC; production lacks that RPC and the current release UI does not expose the undo control.
- **After P20 messaging and P10 admin authorization:** apply `20261216_storage_buckets_and_owner_policies_DRAFT.sql`. Creates private `chat-media` (20 MiB), public `profile-media` (10 MiB), and private `verification-selfies` (5 MiB) with exact MIME allowlists and owner/matched/admin policies. Preserve the existing production `avatars` and `moments` bucket settings. The profile-media bucket is referenced by current client code and exists in dev, but has no bucket-creation migration in the checked-in source chain, so this production-specific migration explicitly creates it.
- **After notification schema, event type constraint, and notification RLS:** apply `20261216_realtime_notifications_publication_DRAFT.sql`. Production currently publishes only messages, while the client also subscribes to user-filtered notifications. Add `public.notifications` to `supabase_realtime`.
- **Final grants hardening before P70:** apply `20261216_public_table_acl_default_privilege_hardening_DRAFT.sql`. It removes stale anon/authenticated/service_role TRUNCATE/REFERENCES/TRIGGER/MAINTAIN privileges on existing public tables and updates the `postgres` owner's default privileges so future public tables do not silently inherit those special privileges. Preserve ordinary CRUD rights required by authenticated clients and service_role Edge Functions.

The final source drops the earlier broad Moments/maintenance restrictive Storage policies in `20261215213029_tighten_media_storage_policies.sql`; do not restore those superseded Storage gates.

The dev catalog has ten RLS-enabled internal tables without member policies and no anon/authenticated table grants. Keep those server-only; do not add blanket policies. Test their service-role/definer RPC paths individually.

All four new SQL files are drafts and must pass the production-shaped staging actor matrix, Storage object lifecycle tests, notification Realtime smoke tests, and Edge Function ACL regression tests before production approval.


### Notification CHECK must be widened before event triggers

A fresh catalog check confirmed both live projects still constrain `notifications.type` to only `new_match`, while the source event triggers write eight types (`new_match`, `new_message`, `moment_like`, `moment_comment`, `community_post`, `event_rsvp`, `event_cancelled`, `music_share`). This means the later trigger source can fail writes unless the CHECK is widened first.

Add `supabase/production/drafts/20261216_notification_type_constraint_compatibility_DRAFT.sql` to **P05**, before P35 notification event triggers. It rejects unexpected legacy values before replacing the constraint. This correction is needed in both source/dev and production; it is not yet applied to either live project.


### Direct-write feature/maintenance gates

The client still writes directly to messages, profile_passes, moments, moment_comments and moment_likes. The final source drops broad restrictive feature/maintenance policies, so add the narrow draft `20261216_direct_write_feature_maintenance_gates_DRAFT.sql` after the relevant base policies and helper functions are installed, before client release. It gates message inserts by maintenance, pass inserts by maintenance + Discover, Moment/comment/like inserts by maintenance + Moments, and private/profile/Moment media uploads by maintenance (Moment media also by the Moments flag). It intentionally leaves owner deletes and safety/report/block actions available. This is a proposed additional production hardening layer; staging must verify admin bypass and all non-feature safety/billing exceptions.


### Account deletion Storage enumeration fallback

Before deploying `delete-account`, apply and test `20261216_storage_account_deletion_inventory_DRAFT.sql` after all required buckets exist. It preserves the service-role-only RPC and adds path-based enumeration for app-owned object layouts when Storage owner metadata is absent (avatars/Moments/profile-media/verification-selfies use first path segment; chat-media uses second). This is required for fail-closed account deletion to avoid leaving orphaned media. Test with disposable synthetic objects only.


### Production owner-admin provisioning is a separate manual release gate

The production database currently has no `amora_admins` table, and the development owner UUID must never be copied. After the admin schema and authorization functions pass staging, provision the verified production owner Auth UUID manually using `AMORA_PRODUCTION_ADMIN_BOOTSTRAP_RUNBOOK.md`. This is deliberately not embedded in a migration because the production Auth UUID must be verified at release time. No production admin has been provisioned.


### Client/database contract audit — 2026-12-16

A read-only comparison of current client and payment Edge Function table usage found 33 distinct public tables referenced; all 33 exist in development, while 18 are absent from production. All 18 are included in the 31-table candidate bundle coverage, but still require isolated execution and client/RLS testing.

The same audit compared the six existing production public routines with development. The important behavior changes are:
- `enforce_profile_skin_membership`: newer development logic enforces subscription validity periods, current skin catalogue and successful one-off skin purchase entitlement. Candidate source includes this newer definition.
- `get_amora_public_settings`: production still uses a SECURITY DEFINER lookup of `amora_global_settings`; development uses the public feature-flags invoker view. Candidate source includes the view/function reconciliation.
- `get_amora_visible_profile_memberships`: production lacks the current maintenance/incognito visibility checks; candidate source includes the newer definition.
- `are_users_blocked`: implementation differs, but both production and development enforce that the caller must be one of the two users. Keep this participant-scope guarantee.
- `process_amora_membership_payment`: reviewed logic matches; retain service_role-only EXECUTE and prove webhook idempotency in staging.
- `create_match_after_profile_like`: exact definition match.

The client RPC scan found 41 explicit argument-object call sites; supplied argument names matched development catalog signatures. This is not a full return-shape or runtime validation.

See `AMORA_GROUP_1_CLIENT_DATABASE_CONTRACT_AUDIT.md` for table names, effective privilege differences, routine details and remaining tests. In particular, verify the member_reports API grant contract, keep profile_likes and profile_skin_selections writes RPC-only, and preserve the intentional direct pass/message/Moment writes with their narrow policies.


### Routine body comparison — 2026-12-16

Compared all 68 development routine bodies against the candidate source. Sixty-six have direct body matches. Two apparent differences are intentionally applied by `20261215212822_add_incognito_profile_privacy.sql` in bundle 5: that guarded, idempotent dynamic patch injects the current incognito exclusion into `get_amora_recommendations` and `send_amora_like` after their latest definitions are installed. Both expected replacement predicates are present in the preceding function definitions, and the patch checks for an existing incognito predicate before modifying. This resolves the static body comparison; it does not prove the migration executes successfully or that behavior passes actor tests.


### Private routine source coverage — 2026-12-16

A separate body-level audit found all 10 private routines present in development have matching source definitions in the candidate bundles (10/10 exact normalized body matches). The extra development-only `private.are_users_blocked` helper is not recreated in the candidate chain; production retains its existing public `are_users_blocked` implementation, which enforces the same caller-participant boundary. Do not loosen that boundary. The existing-routine reconciliation should preserve this compatibility unless isolated tests establish a need to migrate the private helper.


### Execution boundary for the notification CHECK fix

The notification compatibility draft must be executed **before candidate bundle 02 is run as a whole**. Bundle 02 contains both the notification schema/preference work and the event-trigger producer migrations; its source sections are not a single safe place to insert an out-of-band fix after the fact. Production already has `public.notifications` and the current `notifications_type_check`, so the compatibility draft's preflight can run after the P00 baseline and before bundle 02. If the migration operator instead splits bundle 02 into individual source sections, apply the CHECK widening after the notifications table/required columns are ready but before the first event-trigger producer section. Never apply the trigger sections first and widen the CHECK afterward.



### Static execution-harness preflight — 2026-12-16
- Live migration history rechecked: production has 18 applied migrations through `20261215205605`; development has 81 through `20261216072912`. The seven candidate bundles cover 80 post-baseline source migrations; the development core schema snapshot is intentionally excluded and must be reconciled against production rather than replayed.
- Rechecked all seven candidate SQL bundles: no `CREATE INDEX CONCURRENTLY`, `REFRESH MATERIALIZED VIEW CONCURRENTLY`, `VACUUM`, `CREATE DATABASE`, `ALTER SYSTEM`, Auth-user writes, or migration-history writes were found. DROP statements are limited to reviewed policies/triggers in the scan; they are not blanket table/column drops.
- Bundles 01–05 contain explicit transaction blocks; bundles 06–07 contain no explicit BEGIN/COMMIT wrappers. Before execution, the migration runner's transaction behavior must be established, or bundles 06–07 must be split into individually transactional source migrations. Do not assume the runner provides atomicity.
- Corrected the notification compatibility draft's header: it runs after notification schema readiness but before any event producer trigger is installed/enabled, and before candidate bundle 02 as a whole. This resolves the prior contradictory header wording.
- This is static source/harness analysis only. No SQL was executed against a database; no isolated production-shaped PostgreSQL instance exists in the current free organization. A new Supabase branch was quoted at $0.01344/hour and was not created.

### Live Edge Function deployment parity — 2026-12-16

Read-only deployment inventory found development has six active Edge Functions while production has only two. Production's `initialize-paystack-payment` and `paystack-webhook` files were compared byte-for-byte with both development's deployed source and the current `amora-prelaunch` GitHub files; both match exactly. Production is missing `delete-account`, `manage-push-subscription`, `amora-turn-credentials` and `send-push-notification`. These remain explicit release gates; deploy only after DB prerequisites, secret presence (without reading secret values), and disposable integration tests are verified.

The deployed payment initializer also supports a KSh 70 `obsidian-diamond` purchase. Confirm whether this one-off skin purchase remains in product scope before cutover.


## Five-area follow-up review — 2026-12-16

### 1. SECURITY DEFINER search_path
- The 14 public routines with development `search_path=public, auth` match the 14 public routines in `20261216_security_definer_search_path_hardening_DRAFT.sql` exactly.
- The draft additionally hardens `public.amora_list_owned_storage_objects(uuid)`; this function is created by the separate P60 storage-inventory draft, so the hardening draft must run after that function exists.
- The private `private.handle_new_amora_user()` trigger function already exists in production and is attached to `auth.users`; candidate bundle 07 updates its body. Its direct EXECUTE revocation is appropriate only after verifying the trigger remains attached and signup works on isolated staging.
- No function hardening SQL has been executed. Preserve the current function signatures and ACL contract, then verify signup and every changed RPC under member/admin/service-role actors.

### 2. Candidate bundle dependency order
- Candidate bundle 01 creates the identity/admin authorization root before its later admin-only routines and feature foundations.
- Candidate bundle 02 creates social feature tables and notification preferences before its notification event-producer sections. Production already has `public.notifications`, so run the separate notification CHECK compatibility draft after P00 and before bundle 02 as a whole; do not install event triggers before widening the CHECK.
- Bundles 03–07 continue support/settings, feature enforcement, incognito/discovery, speed-dating and signup corrections. They remain source-order snapshots, not executable production migrations. Split into dependency-ordered, CLI-generated production migrations and stage every section.

### 3. member_reports and profile_passes grants
- Read-only production catalog confirms `member_reports` has own-report SELECT and authenticated reporter-bound INSERT RLS policies, but no table privileges for authenticated. The safety draft correctly grants only SELECT/INSERT to authenticated; anon remains revoked. The admin queue/review uses guarded SECURITY DEFINER RPCs.
- Both live catalogs grant authenticated SELECT/INSERT only on `profile_passes`; neither grants UPDATE/DELETE. The current client uses `upsert(... ignoreDuplicates: true)`. Do not add DELETE privilege or an undo policy until a pass-undo feature is explicitly implemented.
- The current release client was corrected to call `send_amora_like(p_to_user_id)` and `select_amora_profile_skin(p_skin_id)`; the matching RLS draft revokes direct writes to those two tables. Validate both RPCs in browser tests after staging.

### 4. Storage paths and cleanup
- Release app upload paths for avatars and Moments are `{auth.uid()}/...`; the account-deletion inventory's first-segment fallback matches both. Moments remain private and are served by signed URLs; avatars remain public.
- Development client upload paths match the draft conventions: profile-media uses `{user_id}/...`; chat-media uses `{conversation_id}/{user_id}/...`; verification-selfies uses `{user_id}/...`. The storage draft's bucket privacy, size and MIME allowlists match those client upload contracts.
- Added an owner-only DELETE policy for verification selfies so failed uploads can be cleaned up. A rejected verification resubmission can still leave its previous selfie object orphaned until account deletion; stage a cleanup of the old `selfie_path` before enabling the resubmission flow.
- No bucket, object or Storage policy has been changed in either live project.

### 5. Final grants/RLS and direct-write gates
- Production report RLS is already reporter-scoped; the missing API grant is the immediate report-submit blocker. Preserve the narrow authenticated SELECT/INSERT grant from the safety draft.
- Direct client INSERTs for messages, passes, Moments, Moment comments and Moment likes remain intentional and must keep their row predicates plus the restrictive maintenance/feature gates. Safety reporting/blocking must not be gated.
- Current release client direct profile-like and skin-selection writes were removed in favor of their guarded RPCs. No direct writes remain for those two tables in the updated release `app.js`.
- Read-only verification only. No live SQL, Storage, Edge Function or production deployment changes were made.


### Supabase security-advisor snapshot — 2026-12-16
- Production advisor reports one INFO item: `amora_global_settings` has RLS enabled with no policies (intended server-only access must remain covered by explicit grants/RPC/view).
- Production advisor reports three SECURITY DEFINER API warnings: `get_amora_public_settings()` callable by anon/authenticated, `are_users_blocked(uuid,uuid)` callable by authenticated, and `get_amora_visible_profile_memberships(uuid[])` callable by authenticated. The first is replaced by the invoker-view contract in the candidate chain; the latter two require preserving their caller-scope/visible-ID checks and testing them as adversarial actors, not blindly revoking the app's required calls.
- Both projects report leaked-password protection disabled. This is an Auth dashboard setting, not a SQL migration; enable only after confirming the intended signup/password policy.
- Development advisor reports many expected authenticated SECURITY DEFINER RPCs (including member/admin APIs); each must keep explicit internal authorization and narrow grants. Do not treat the advisor warning count as proof of exploitability.


## Live reconciliation additions — 2026-12-17

The following production-specific drafts and design reviews were added after a fresh read-only catalog recheck. They are not applied migrations and do not supersede the staging gate.

### Proposed dependency order

1. **P00 — Admin and feature-flag helper foundation**
   - `drafts/20261217_feature_flag_admin_helper_foundation_DRAFT.sql`
   - Production currently lacks `amora_admins`, `amora_public_feature_flags`, `is_amora_admin()`, `is_amora_feature_enabled(text)` and `is_amora_app_available()`.
   - This wave creates the empty admin roster, installs the three helpers, narrows the public settings view and replaces the anon-callable SECURITY DEFINER public settings RPC with the invoker-safe view contract.
   - It intentionally does not seed an owner. A verified owner Auth user must be provisioned through a separate trusted bootstrap after identity confirmation.

2. **P10 — Shared columns and Moment expiry**
   - `drafts/20261217_shared_column_and_moment_expiry_DRAFT.sql`
   - Adds verification/incognito flags, message type/media/read-receipt fields, report review metadata and the Moment expiry backfill/check. Priority Like metadata is deferred to its own atomic migration with server-side entitlement/quota enforcement.
   - Replaces Moment, comment, like and media read policies with active-expiry-aware predicates.
   - Incognito, message media, read receipts and priority likes remain disabled until their full RPC, Storage, visibility and quota contracts are installed.

3. **P20 — Notification compatibility before producers**
   - `drafts/20261216_notifications_schema_compatibility_DRAFT.sql`
   - Makes `match_id` nullable and expands the CHECK to the eight source-emitted notification types.
   - Live recheck confirms the development project also still has the old `new_match`-only CHECK; development is not a passing notification integration baseline.
   - Create the event target tables, nullable event columns/FKs and matching partial unique indexes before installing their triggers.

4. **P30 — Account deletion retention and Storage upload lock**
   - `drafts/20261216_account_deletion_payment_retention_DRAFT.sql`
   - `drafts/20261216_storage_account_deletion_inventory_DRAFT.sql`
   - Payment and paid-skin purchase links become nullable/SET NULL; reports are anonymized by the Auth BEFORE DELETE trigger, clearing both participant IDs and free text while preserving category/status/timestamps.
   - The Storage draft provides service-role inventory and a single-flight upload lock with a renewable 30-minute lease. The Edge Function renews before each inventory page and each 100-object removal batch.
   - Both SQL drafts passed disposable PostgreSQL 17.12 CI assertions in run `49810993362`; full Supabase Auth/Storage integration and replay against a full production baseline remain open.
   - Late successful payments with NULL `user_id` must be recorded as captured-unapplied and must never create or restore entitlements.

5. **P40 — TURN authorization**
   - `drafts/20261217_turn_credential_rate_limit_DRAFT.sql`
   - Adds service-role-only issuance metadata and a serialized reservation RPC that verifies conversation or active Speed Date participants, checks both block directions and rate-limits credential issuance.
   - Requires the conversation/Speed Date schema and the matching Edge Function/client request contract.

6. **P50 — Feature and maintenance gates**
   - Existing `drafts/20261216_feature_maintenance_gate_repair_DRAFT.sql`
   - Run only after P00 helpers and every target table/permissive owner/member policy exist. The live catalog confirms its helper prerequisites are currently absent in production.
   - Keep existing match/message history reads, owner/admin behavior and private Storage rules intact.

### Additional release gates from the live recheck

- Production has nine missing feature tables in the currently checked social/interaction subset; communities, events, group dates, music shares and super-likes must be created before their feature-gate policies or notification FKs are installed.
- Production `moments` has no `expires_at`; the current production SELECT/storage policies therefore do not enforce 24-hour expiry.
- Production Storage has only public `avatars` and private `moments`. The source creates public `profile-media`, but the gallery metadata RLS cannot protect bytes in a public bucket. Resolve the public-vs-private/signed-URL design before creating that bucket.
- Production `membership_payments.user_id`, `profile_skin_purchases.user_id`, `member_reports.reporter_id` and `member_reports.reported_user_id` are NOT NULL and use ON DELETE CASCADE. The retention draft is not safe to ship until NULL-aware RPC/webhook/admin behavior is tested.
- The four additional Edge Function source files are now tracked under `supabase/functions/`; they remain source snapshots, not production deployments. TURN authorization/rate limiting is not yet implemented in the deployed function.

### Validation status

All new items above are static source/catolog reconciliation and draft preparation only. No DDL, Storage, Auth, Edge Function or migration-history changes were applied to production or development. Runtime validation remains blocked until an isolated production-baseline staging database is available. Do not use the current development database as a substitute.

## Superseding dependency order — 2026-12-24

The earlier proposed P30 account-deletion / P40 TURN sequence above is superseded. Account-deletion retention must not precede the membership/payment foundation: it changes payment owner links to nullable and depends on the verified late-payment no-entitlement path, the payment status lifecycle and report moderation compatibility. Use this corrected high-level order when assembling the production release bundle; do not execute the drafts as one batch.

1. **P00 — Production baseline and recovery gate.** Fresh encrypted schema/catalog snapshot, row-count and object inventory, recovery/restore proof, and owner confirmation of rollback path. No DDL.
2. **P05 — Shared schema compatibility.** Shared columns, notification type/target compatibility and other cross-feature columns required by later RPCs/triggers. Widen notification CHECK constraints before installing producers.
3. **P10 — Trusted admin authorization root.** Empty owner registry, is_amora_admin(), staff primitives and verified owner bootstrap as a separate trusted action. Never copy a development owner identity.
4. **P15 — Member/profile foundations.** Preferences, profile visibility and member helper contracts required by later feature policies.
5. **P20 — Messaging, verification and private media foundations.** Install match/block helpers before private media policies; complete upload bucket inventory and actor tests.
6. **P25 — Social feature data foundations.** Create referenced community, group-date, event, music and other target tables before notification FKs or feature-gate policies.
7. **P30 — Safety and report moderation.** Report metadata, moderator queue/review RPCs and admin report permissions. Keep reporter-facing RLS separate from internal review notes/audit.
8. **P35 — Notifications and push.** Only after target tables, event columns/FKs, indexes, CHECK compatibility, preferences and notification RLS are in place.
9. **P40 — Membership, payment lifecycle and entitlements.** Renewal/expiry processing, one-pending-checkout safeguards, server-side entitlement enforcement, payment callback state handling, and member-scoped get_amora_membership_payment_status(text). Install the payment ledger ACL draft only after its RPC and matching client are ready. Preserve service_role server access and keep payment processing functions inaccessible to browser roles.
10. **P45 — Owner analytics and staff operations.** Apply staff-role and aggregate reporting drafts only after P10 authorization and all referenced payment, activity, match, like and message tables exist. Support scope bridge follows staff role creation. Audit actor/target links must be nullable/SET NULL for account deletion compatibility.
11. **P50 — Feature and maintenance gates.** Apply only after all referenced tables, helper functions and member/owner policies exist; reconcile existing public feature flags before enabling unavailable features.
12. **P60 — Account deletion, payment/report retention and Storage cleanup.** Apply after P30 moderation and P40 payment safeguards. Payment and skin purchase audit rows become nullable/SET NULL; reports are anonymized; late verified payment for a NULL/deleted owner is recorded as captured_unapplied and must never create membership or skin entitlements. Include staff audit actor/target FK handling and the renewable Storage upload lock. Run disposable deletion tests across payments, reports, staff audit, support content, profiles, Storage and delayed callbacks.
13. **P70 — Final hardening and release.** Reconcile grants/RLS/Storage/Realtime, regenerate DB contract types, run full actor/client compatibility matrix, deploy matching client and Edge Functions as a compatible set, then run controlled production smoke checks.

**Current specific sequencing constraints:**
- The 20261224_group_5_membership_payment_grants_DRAFT.sql must follow installation of get_amora_membership_payment_status(text) and a client build that calls it; do not revoke browser ledger access first.
- 20261216_group_5_renewal_expiry_DRAFT.sql and 20261216_group_5_payment_attempt_safeguards_DRAFT.sql must be validated before account-deletion retention. The renewal routine now explicitly rejects pending payments whose user_id is NULL.
- 20261216_account_deletion_payment_retention_DRAFT.sql follows report moderation metadata/RPCs because it replaces the report-list routine with a NULL-aware anonymized queue.
- 20261224_admin_staff_management_DRAFT.sql now uses SET NULL for staff grantor and audit actor/target references; its disposable test verifies that staff membership is removed while audit history survives account deletion.
- The old six-item order above is retained as historical context only; this section is authoritative for future release assembly.

All items remain drafts/source until the full production-shaped Supabase baseline, migration replay, Auth/Storage integration and owner approval gates pass. No production changes are authorized by this documentation update.

## Production baseline refresh — 2026-12-24 (read-only Supabase inspection)

Live Supabase inspection supersedes earlier baseline counts in this plan:
- Project `jxhisqoyacqxpgcadsom` is ACTIVE_HEALTHY on PostgreSQL 17.12.
- Supabase migration history has 22 applied rows (first `20261212074634`, latest `20261224072218`), not the previously recorded 18.
- Public schema has 20 tables with RLS enabled, including `amora_admins`, `amora_global_settings`, and `member_report_reviews`.
- Applied migration history includes `20261224072204` `amora_admin_helper_foundation` and `20261224072218` `amora_admin_dashboard_core`. Their exact migration SQL files are absent from the repo's main migration directory; do not replay the similarly named drafts. Reconcile live catalog definitions and treat these as already applied.
- `amora_admin_staff` and `is_amora_staff(text)` are not yet present; the new staff-management layer remains a candidate step after the live admin root/dashboard.
- Production payment renewal, member-scoped payment-status RPC, payment ledger grants, and account-deletion retention are still pending. The live payment processor retains the early-renewal reset defect and lacks a NULL-owner guard.
- The current live app source on `main` still reads `membership_payments` directly; the release branch app calls the member-scoped RPC. The production initializer/webhook are versions 7/6 and are older than the current hardened release source.

### Updated order from the actual live baseline
1. P00 — Complete a schema/catalog + Auth/Storage/Realtime inventory and recovery proof. Read-only MCP inventory is now available; continue filling the gaps without changing production.
2. P05 — Apply only missing shared compatibility changes after checking the live catalog; do not reapply the already-applied admin helper/dashboard migrations.
3. P10 — Admin root/dashboard are already in migration history. Verify owner roster and live RPC definitions; then apply the owner-managed staff-role layer as a separate reviewed step.
4. P15–P35 — Complete member, messaging, social, safety and notification foundations in dependency order, only where absent from the live schema.
5. P40 — Install validated payment renewal/expiry and pending-attempt safeguards, then member-scoped payment-status RPC, then least-privilege payment grants. Keep app and Edge Function source aligned with these changes.
6. P45 — Install staff scope bridge, owner analytics/activity, and staff operations after all dependencies exist. The dashboard core is already live; avoid duplicate CREATE/REPLACE assumptions without verifying signatures.
7. P60 — Install account deletion/payment/report retention after payment safeguards, staff roles and report-review dependencies. The retention draft must clear private review-note text from both report tables and preserve moderator queue access.
8. P70 — Reconcile ACLs/RLS/Storage/Realtime, remove verified duplicate indexes, regenerate types, run full actor matrix, then owner-approved matching app/Edge Function deployment.

Production changes remain blocked on faithful replay/actor validation and explicit owner approval. Read-only inspection is not authorization to apply DDL, deploy functions or run live payments.