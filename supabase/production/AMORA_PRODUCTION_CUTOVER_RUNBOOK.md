# AmoraConnect — Production Cutover Runbook

**Status:** Execution plan only. This document does not authorize production SQL, feature-flag changes, Edge Function deployment, payment changes, PR merge, or production deployment.

**Working branch:** `production-shaped-staging-harness`  
**Production Supabase project:** `jxhisqoyacqxpgcadsom`  
**Production app:** `https://amoraconnect.vercel.app`

## Release strategy change

Do not replay the 80 development migrations or run the seven copied candidate bundles against production. Production has its own migration history and a smaller, different schema. Build a minimal production-specific sequence from the verified live catalog. Keep already-applied production migrations intact; in particular, do not replay the admin helper or admin dashboard core migrations.

Do not repeat successful disposable CI suites unless the SQL or code they validate changes. The latest recorded staging validation passed all three jobs on commit `73e8138cdc76592a3d3f673de61108e5ddd2ddb0`; this is not equivalent to a full production-baseline restore.

## Release blockers, in execution order

### Gate 1 — Freeze and reconcile the production baseline
- [x] Read-only inventory recorded: PostgreSQL 17.12, 22 applied migration rows through `20261224072218`, 20 public tables, RLS enabled on all 20.
- [x] Confirmed production already contains the admin helper and admin dashboard core. Preserve live definitions; do not replay old drafts.
- [ ] Re-run only the read-only catalog checks needed immediately before the first approved migration.
- [ ] Build an isolated test fixture from the current production catalog for each migration in the cutover sequence. Do not claim full production-shaped validation until the fixture faithfully covers the relevant production schema, grants, policies, and dependencies.

### Gate 2 — Install shared moderation and staff foundations
1. Apply the production-specific report moderation foundation (adds nullable reviewer metadata and bounded review note; preserves existing report rows).
2. Apply owner-controlled staff permission registry and audit foundation.
3. Install the support-scope bridge and support inbox only if the support inbox is included in the launch scope.
4. Replace report-list/review RPC authorization with the staff permission check while preserving owner access and audit behavior.
5. Verify owner, moderator, analyst, and support actor permissions independently.

Dependencies: moderation foundation precedes staff/report RPCs; admin dashboard core already exists and must not be replayed.

### Gate 3 — Secure payments and membership lifecycle
1. Apply the member-scoped payment-status RPC and least-privilege payment-ledger grants.
2. Apply early-renewal extension, idempotency, subscription linkage, expiry and skin-entitlement rules.
3. Apply account-deletion payment/report retention only after its moderation, staff, and payment prerequisites pass.
4. Update the Paystack initializer and webhook as a matched release, including deleted-account captured-payment handling and reconciliation behavior.
5. Verify using synthetic provider fixtures only. No live charge, refund, settlement change, or secret read is part of validation.

The production browser app must not be switched to the new payment-status RPC until that RPC exists in production. Do not deploy the account-deletion function before its retention migration.

### Gate 4 — Resolve launch feature scope
Production currently has the flags `communities_enabled`, `group_dates_enabled`, `events_enabled`, and `music_enabled` set to true, but the corresponding complete production feature schemas are absent.

Choose one launch-safe path:
- **Path A:** complete and validate all four feature modules, including tables, RPCs, RLS, grants, storage/realtime and notification dependencies; or
- **Path B:** obtain explicit owner approval to disable those four flags before client cutover, and verify the app hides/blocks those features server-side.

Do not ship a client that advertises enabled features whose backend contracts do not exist.

### Gate 5 — Complete shared production dependencies
- Reconcile Storage buckets and object policies. Production currently has `avatars` and `moments`; newer client contracts also expect `profile-media` and `chat-media`.
- Reconcile Realtime publication and authorization. Production currently publishes `messages`; notification realtime behavior is not yet enabled.
- Add and verify subscription expiry scheduling, or document and test the timestamp-gated fallback if scheduling is intentionally deferred.
- Reconcile remaining ACL hardening and actor-level SECURITY DEFINER checks.
- Confirm feature and maintenance gates apply server-side, not only in navigation.

### Gate 6 — Matched application and function cutover
- Deploy the production database sequence first, only after its isolated tests and explicit owner approval.
- Deploy matching Edge Functions and app source as a coordinated release.
- Confirm the canonical production hostname is the only client allowed to initialize live Supabase.
- Confirm preview deployments remain read-only and cannot initiate payments.
- Re-check Vercel deployment capacity before creating a new preview. The last recorded deployment attempts were rate-limited; do not burn more attempts while the quota is blocked.

### Gate 7 — Release verification
- Sign-in/sign-out and profile/discovery flows.
- Likes, matches, messaging, media permissions and notifications.
- Admin analytics and owner/staff permission separation.
- Membership purchase-return status, renewals, expiry and skin entitlements using synthetic fixtures.
- Account deletion and retained/anonymized audit records.
- Storage and Realtime actor matrix.
- PWA install/update/cache behavior on Android and desktop.
- Confirm logs, rollback artifact and production deployment health.

## Approval boundaries

The current authorization covers planning and staging work only. Explicit approval is still required before:
- executing any production DDL or changing production data;
- changing production feature flags;
- deploying production Edge Functions or app code;
- merging a release PR or initiating a production deployment;
- making payment-provider or live-payment changes.

Never request the user to rotate or re-enter the database password/URL as a routine workaround. Never expose secret values in logs or reports.

## Definition of ready to launch

Amora is not declared released until all applicable gates above pass against the actual production project, the matched app/functions are deployed, and the canonical production URL is verified. Passing disposable CI alone is not a launch sign-off.


## Latest read-only verification — 2026-12-24

- [x] Re-read the live migration ledger: 22 applied migrations, latest `20261224072218`.
- [x] Re-read the live public table catalog: 20 public tables; all 20 have RLS enabled.
- [x] Moderation foundation preflight matches the live baseline: report and private review tables exist; `reviewed_at` is timestamptz; both participant foreign keys still cascade; `reviewed_by` and report-level `review_note` are absent and can be added by the reviewed additive draft.
- [x] Confirmed `is_amora_staff(text)` and `get_amora_membership_payment_status(text)` are still absent.
- [x] Confirmed all four social feature flags remain enabled, only two of the four relevant storage buckets exist, and notifications are not in the Realtime publication.
- [x] Rechecked CI run `51586021929`: all three jobs completed successfully. The feature/admin job passed moderation and staff actor checks; the payment/retention/Storage job passed grants, renewal, retention, Storage, Moment, safety, profile-media and messaging fixture checks; the Deno/browser job passed.
- [ ] These checks remain read-only against production. Disposable CI success does not authorize or prove production migration application.
