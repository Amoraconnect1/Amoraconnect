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
