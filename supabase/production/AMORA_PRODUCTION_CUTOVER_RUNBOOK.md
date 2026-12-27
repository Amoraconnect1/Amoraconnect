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

After all four social schemas and their RLS policies are installed, apply the content-report target foundation. It depends on the staff report permission/review RPCs and all four content tables. It adds a separate moderator content queue while keeping the existing member-report queue and anonymized account-retention behavior.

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

### First production-specific wave — exact files and verified state

The current live catalog was rechecked after this runbook was created:

- `is_amora_admin()`, `admin_list_amora_settings()`, `admin_update_amora_setting(text,boolean)`, `admin_list_member_reports()`, and `admin_review_member_report(uuid,text,text)` already exist.
- `amora_admin_staff`, `amora_admin_staff_audit`, `is_amora_staff(text)`, `admin_get_amora_analytics(integer)`, and `amora_member_activity` do not exist.
- `amora_admin_staff_permissions` and the support inbox tables do not exist.
- The four base analytics tables (`matches`, `profile_likes`, `messages`, `membership_subscriptions`) and `membership_payments` exist.
- The report moderation columns `reviewed_by` and `review_note` are absent; the additive moderation foundation preflight matches the current live foreign keys and timestamp column.

**Wave 1A — report moderation and staff permission boundary**
1. `20261224_member_report_moderation_foundation_DRAFT.sql`
2. `20261224_admin_staff_management_DRAFT.sql` — creates staff roles/audit and replaces the live report queue/review RPCs to use `is_amora_staff('reports')`; owner remains included.
3. `20261224_admin_staff_scope_bridge_DRAFT.sql` — only needed when the support inbox is installed; it preserves any legacy scope registry if present and maps the new support role to the support scope.

Do **not** apply `20261224_admin_dashboard_core_DRAFT.sql`: its core settings and report-audit objects already exist in production. It is a test-fixture bootstrap candidate, not a production migration for this live baseline.

**Wave 1B — owner analytics**
4. `20261224_admin_analytics_DRAFT.sql` — creates the activity heartbeat and analytics RPC after the staff permission function exists. Before applying, verify all referenced analytics columns and ensure the app heartbeat call is present and rate-limited.

**Wave 2 — payment/member lifecycle**
5. `20261224_group_5_membership_payment_grants_DRAFT.sql` — removes browser access to the payment ledger and installs the caller-scoped status RPC.
6. `20261216_group_5_payment_attempt_safeguards_DRAFT.sql` — adds the captured-unapplied status and single-pending-payment guard; preflight must reject duplicate pending attempts without modifying them.
7. `20261216_group_5_renewal_expiry_DRAFT.sql` — renewal extension, idempotency, expiry and Premium skin entitlements.
8. `20261216_account_deletion_payment_retention_DRAFT.sql` — last, after moderation/staff/payment prerequisites, to preserve non-identifying audit rows on account deletion.

The staff/moderation and payment SQL above has passed the relevant disposable CI suites, but not a faithful restored production-baseline run. No item in this manifest is production-applied.

### Support inbox production-specific draft added

- [x] Added `20261224_support_inbox_DRAFT.sql`, with a live-baseline preflight, private member-owned ticket RLS, owner/support-only inbox RPCs, bounded reply/status validation, private audit rows, and nullable audit actor identity on account deletion.
- [x] Added `tests/sql/admin-foundation/support-inbox-assertions.sql` covering member row isolation, analyst denial, support list/reply access, member visibility of replies, and audit/ACL privacy.
- [x] Wired the draft and actor tests into the release-validation workflow.
- [x] Run `51587357386` passed all three CI jobs, including the new support inbox test step and the existing staff, analytics, payment, retention, Storage, messaging and Edge Function checks.
- [ ] The support inbox draft is still not production-applied. It must be applied only after the moderation/staff foundations and explicit owner approval.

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


- [x] Analytics compatibility check: the live `matches.created_at`, `profile_likes.created_at`, `messages.created_at`, membership subscription fields, and payment amount/status/timestamp fields referenced by the analytics draft exist with the expected types.
- [x] Release client already calls `record_amora_member_activity` once on authenticated startup and then every 60 seconds; the matching RPC/table are absent in production, so analytics activity remains unavailable until Wave 1B is applied.
- [x] Release client already calls `admin_get_amora_analytics`; production does not yet have this RPC. The UI has a clear unavailable-state message instead of pretending metrics are populated.


## Additional validation — support inbox production draft

CI run [#877](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/51587357386) completed successfully on commit `63eccbd91548636ab20cf44609f608905ae0b57a`. All three jobs passed:
- Deno type-check and browser release assertions.
- Disposable feature/privacy/admin foundation, including report moderation, staff role boundaries, support inbox member privacy and support staff RPC behavior, and analytics.
- Disposable payment/retention/Storage foundations, including renewal, expiry, account deletion, media and messaging checks.

This is disposable-database validation only. No production schema, data, flags, functions, payment settings, or deployment were changed.


## Payment preview-origin hardening — 2026-12-24

The staging Paystack initializer previously accepted a named branch-preview origin in its CORS allowlist. That origin has now been removed, and the release-validation workflow asserts it stays absent. The canonical production Vercel origin and legacy GitHub Pages origin remain as currently configured. This is source-only hardening; the production Edge Function remains unchanged. Validation run `51587592526` is checking this assertion with the full release suite.


- [x] Payment-origin hardening validation run `51587592526` completed with all three jobs successful, including the static assertion that the named branch-preview origin is absent from the payment initializer.
- [x] Added the member-facing support request form and own-ticket history UI to the staging client; the browser writes only a member-owned support ticket and reads through the table's owner-scoped RLS policy. It displays staff replies without exposing other members' tickets.
- [ ] Member support UI and its cache/version assertions are awaiting the next CI run; the UI must not be deployed until the support inbox migration is applied in production.


## Payment attempt preflight — latest read-only check

- [x] No member currently has more than one pending membership payment; the pending-payment unique-index preflight currently has zero duplicate groups.
- [x] Live payment status constraint currently allows only `pending`, `successful`, `failed`, and `refunded`; it does not yet allow `captured_unapplied`.
- [x] Live `membership_payments.user_id` remains NOT NULL, the pending unique index is absent, and the member-scoped status RPC is absent.
- [x] Live `profile_skin_purchases` status constraint does not yet allow `captured_unapplied`; `user_id` is also NOT NULL.
- [ ] Apply payment-attempt safeguards only after payment grants and renewal ordering is reconciled, then apply account-retention FK changes after the moderation prerequisites. The zero-duplicate preflight is a point-in-time check and must be repeated immediately before any approved DDL.


## Member support UI validation — 2026-12-24

- [x] Added the member-facing support request form in Settings with category, subject and message validation.
- [x] Connected submission to `amora_support_tickets` using the signed-in user's ID; the database policy independently enforces ownership.
- [x] Added own-ticket history, status display and support reply display; no cross-member lookup is exposed.
- [x] Added a sign-in/sign-out refresh path and bumped app/service-worker cache to `app.js?v=57` / `amora-auth-v70`.
- [x] Updated static release assertions for the member form, own-ticket data access and PWA cache.
- [x] CI run [#898](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/51588043863) passed all three jobs, including browser syntax/static release checks, support inbox actor/privacy SQL tests, analytics, payment, retention, Storage and messaging tests.
- [ ] The UI and support database draft remain staging-only. They must be deployed together after the support schema and RPC are approved and applied to production.


## Group Dates production-specific foundation — validated on 2026-12-24

- [x] Added `20261224_group_dates_foundation_DRAFT.sql` against the verified live prerequisites: `matches`, `user_blocks`, `profiles`, block helper, app-availability helper and feature-flag helper.
- [x] Group Dates writes use authenticated SECURITY DEFINER RPCs with empty search paths; direct client writes are revoked.
- [x] Creation is limited to 1–5 existing matches; blocked host/invitee pairs and blocked pairs among invitees are rejected.
- [x] RLS limits group-date reads to participants; blocked members are hidden from the roster and cannot accept into a group containing someone who blocked them.
- [x] Host-only cancellation, invitation responses, roster RPC, maintenance and feature-disable gates are covered by actor tests.
- [x] Added `20261224_group_date_notifications_DRAFT.sql`: match notification IDs become nullable for non-match notices; invitations notify invitees, responses notify the host, and cancellation notifies participants. Existing match notices remain supported.
- [x] Added member-facing Group Dates page, matched-member picker, create form, invitation response controls, host cancellation and participant roster view.
- [x] CI run [#950](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/51589841238) passed all three jobs. The Group Dates isolated fixture applied both production drafts and passed the complete actor/feature/notification assertions; browser syntax, PWA cache and all existing payment/admin/media tests also passed.
- [ ] These are staging drafts and staging client changes only. The production feature flag remains enabled, but neither Group Dates schema nor its notifications are production-applied. Do not deploy the Group Dates client before the two database drafts are approved and applied together.


## Social feature foundations — validated on 2026-12-24

The four social feature flags are still enabled in production, while the feature tables were absent. The following production-specific drafts and member pages are now implemented on the staging branch:

1. **Group Dates**
   - `20261224_group_dates_foundation_DRAFT.sql`
   - `20261224_group_date_notifications_DRAFT.sql`
   - Member page supports match selection, create, invitation accept/decline, host cancellation and participant roster.
   - Match-only invitations, block-aware group composition/rosters, participant RLS and host-only cancellation are tested. Invite, response and cancellation notices respect block state.

2. **Communities**
   - `20261224_communities_foundation_DRAFT.sql`
   - `20261224_community_notifications_DRAFT.sql`
   - Member page supports starter communities, create, join/leave, member counts and posts.
   - Posts are member-only, blocked authors are hidden, join checks the creator and existing members for blocks, and post notices go only to unblocked members.

3. **Events**
   - `20261224_events_foundation_DRAFT.sql`
   - `20261224_event_notifications_DRAFT.sql`
   - Member page supports event creation, upcoming-event list, RSVP, leave and host cancellation.
   - RSVP capacity is serialized by locking the event row; blocked hosts/attendees are rejected; event RSVP/cancellation notices respect block state.

4. **Music Discovery**
   - `20261224_music_discovery_foundation_DRAFT.sql`
   - Member page supports song/artist link sharing and owner deletion.
   - Shares are visible only when the author is discoverable and unblocked. Links are HTTPS-only and restricted to Spotify, YouTube, Apple Music, SoundCloud, Deezer or Tidal; arbitrary HTTPS hosts are rejected.

- [x] Added responsive member pages and navigation for all four features; client asset versions are `app.js?v=61`, `styles.css?v=54`, service-worker cache `amora-auth-v75`.
- [x] Added isolated production-baseline fixtures and actor/privacy/feature/notification tests for the social modules.
- [x] CI run [#1036](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/51592255599) passed all three jobs: browser syntax and Edge Function type checks, all social/admin/privacy/feature tests, and payment/retention/Storage/messaging tests.
- [ ] These drafts and pages remain staging-only. No social feature schema, notification trigger or app client change has been applied/deployed to production.
- [ ] Before release, add moderation/report paths for community content and events, reconcile notification Realtime delivery, and verify Storage/Realtime policies against the final feature clients.


## Social Realtime and safe demo preview — 2026-12-24

- [x] Added `20261224_social_realtime_publication_DRAFT.sql`. After all feature schemas exist, it adds `notifications`, `amora_group_dates`, `amora_communities`, `amora_community_posts`, `amora_events` and `amora_music_shares` to the existing `supabase_realtime` publication. It preserves the existing `messages` publication entry and requires RLS plus a member-scoped notification SELECT policy.
- [x] Added an ordered isolated fixture applying the social migrations and notification chain before the publication draft; it verifies all seven expected publication entries, RLS, notification policy and idempotent re-application.
- [x] CI run #1066 (`51593757040`) passed all three jobs, including the complete social Realtime fixture and all prior payment, retention, Storage, messaging, admin and Edge Function checks.
- [ ] Production Realtime remains unchanged: only `public.messages` is currently in `supabase_realtime`. The publication draft is not production-applied.
- [x] Added a preview-only sample-data mode in staging source. It opens the member navigation and sample Discover, Group Dates, Communities, Events, Music, Moments, Messages and Notifications cards without initializing Supabase. All forms and non-navigation actions are disabled; the synthetic preview identity cannot sign in, post, RSVP, message, change accounts or pay.
- [x] Preview source assets are now `app.js?v=63`, `styles.css?v=54`, service-worker cache `amora-auth-v77`, registration URL `service-worker.js?v=28`.
- [ ] A new preview deployment for the latest branch was attempted but Vercel returned `api-deployments-free-per-day` (more than 100 deployments; retry after 24 hours). Do not retry until the quota window resets.
- [ ] Existing READY preview `https://amoraconnect-9dl69diys-amoraconnect.vercel.app` is HTTP 200 but predates the new demo mode; it remains browse-only and does not expose the latest sample member pages. No sign-in, signup or payment on it.


## Paystack captured-but-unapplied status reconciliation — 2026-12-24

- [x] Read-only production inspection confirmed the live `membership_payments_status_check` allows `pending`, `successful`, `failed`, `refunded` only; the live `profile_skin_purchases_status_check` allows `pending`, `successful`, `failed` only.
- [x] The staging Paystack webhook already handles a provider-confirmed payment when the associated Auth account has been deleted by recording `captured_unapplied` rather than granting a membership or skin entitlement. Without the status constraint, that update would fail.
- [x] Added a baseline preflight to `20261216_group_5_payment_attempt_safeguards_DRAFT.sql`; it extends both payment-ledger status constraints to include `captured_unapplied` while preserving the existing statuses.
- [x] Updated `20261224_group_5_membership_payment_grants_DRAFT.sql` to require the payment-attempt safeguards first; it no longer duplicates the status constraint alteration.
- [x] Added disposable assertions that both membership and legacy skin payment ledgers accept and retain `captured_unapplied` without converting it to `successful`.
- [x] CI run #1092 (`51595436332`) passed all three jobs, including the captured-unapplied payment assertions, full payment/retention/Storage suite, social features/Realtime suite, and Deno/browser checks.
- [ ] These payment status changes remain DRAFT ONLY. Production constraints are unchanged; no real payment was initiated and no Paystack secret/configuration was read or changed.


## Social content reporting and moderator queue — 2026-12-24

- [x] Added `20261224_content_reports_foundation_DRAFT.sql` with optional content targets on `member_reports` for community posts, events, group dates and music shares.
- [x] Added a validating `submit_amora_content_report` RPC. It checks the feature flag, content visibility/membership, owner identity, blocks, reason and detail length; a partial unique index prevents duplicate reports.
- [x] Restricted the existing direct member-report INSERT policy to rows with no content target, preserving the existing member-report client contract while preventing forged content target IDs.
- [x] Added staff-only `admin_list_content_reports` and `admin_get_reported_content` RPCs. The ordinary member-report queue now excludes content-target rows; anonymized labels from account retention are preserved.
- [x] Added Report actions to Group Dates, Community posts, Events and Music shares, plus an admin content-report queue with the existing staff-authorized review RPC and private audit trail.
- [x] Extended account-deletion retention so it dynamically clears optional content target references when either report participant deletes their account. The retention trigger remains compatible if the content-target columns are installed later.
- [x] Added isolated tests for all four content target types, duplicate reporting, block enforcement, direct target-write rejection, ordinary member-report compatibility, moderator access, analyst denial, owner access, content detail privacy and review audit.
- [x] CI run #1141 (`51597983716`) passed the content moderation test and all three jobs: feature/privacy/skin/TURN/social Realtime, payment/retention/Storage/messaging, and Deno/browser checks.
- [ ] Content report schema/RPCs and UI remain staging-only. They have not been applied or deployed to production.


## Group 1 closeout checkpoint — 2026-12-25

- [x] Latest Group 1 staging validation run #1189 completed successfully on commit `0dccf6f941f567f2f70f4413189a676a904c0bd1`: all three jobs passed (payment/retention/Storage, feature/privacy/skin/TURN, and Deno Edge Function type-check).
- [x] Payment reconciliation and account-deletion retention assertions now scope their checks to the intended synthetic payment references rather than incorrectly assuming the global owner queue contains no other legitimate records.
- [x] Re-ran a read-only production catalog checkpoint after the staging pass. Production remains at 22 migrations through `20261224072218`, 20/20 public tables with RLS enabled.
- [x] Reconfirmed production payment cutover prerequisites are not installed: member payment user references remain non-nullable; captured_unapplied status and pending-payment unique guard are absent; member-scoped payment-status RPC is absent.
- [x] Reconfirmed production staff/analytics RPCs are absent; the four social feature tables are absent; only `avatars` and `moments` storage buckets exist; Realtime publishes only `messages`.
- [x] Reconfirmed social feature flags remain enabled and maintenance mode remains disabled. No production flags were changed.
- [ ] Group 1 staging validation is green, but production cutover is not complete. The remaining work is a faithful restored-production-baseline migration test, final migration ordering/preflight, Paystack configuration and webhook review without reading secrets or initiating live payments, and explicit owner approval before production DDL/function/app deployment.
- [ ] Do not merge PR #7 or deploy the release as part of this checkpoint. PR #7 remains a draft and production remains untouched.

This checkpoint records read-only observations and disposable CI results only; it is not a production release approval.


## Latest preview deployment verification — 2026-12-25

- [x] Vercel reports the branch deployment for commit `68397c5edf5e70345d1bbe50d16b758df3ce6cbd` as READY: `https://amoraconnect-4aoawm2ue-amoraconnect.vercel.app`.
- [x] Fetched the deployed HTML successfully (HTTP 200); it contains the explicit sample-only preview notice.
- [x] Fetched the deployed `app.js?v=67` and verified the preview guard runs before the Supabase client import/initialization, assigns only a synthetic preview identity, hides login/signup controls, disables forms and write controls, navigates to Discover, renders static sample content, and returns before the live-client code.
- [x] Confirmed the deployed browser bundle no longer directly queries `membership_payments`; payment status is routed through the member-scoped RPC in the production-only code path.
- [ ] This is a safe read-only preview, not production. Do not use real credentials or attempt sign-in, posting, messaging, RSVPs, account changes or payments on this preview.
- [ ] Canonical production deployment remains unchanged; PR #7 remains draft/unmerged. No production schema, flags, Edge Functions or payment settings were changed.
