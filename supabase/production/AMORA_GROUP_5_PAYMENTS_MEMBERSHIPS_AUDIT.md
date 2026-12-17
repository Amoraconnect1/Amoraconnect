# AmoraConnect — Group 5 Payments and Memberships Audit

**Date:** 2026-12-16  
**Branch reviewed:** `production-release-2026-12-16`  
**Production Supabase project:** `jxhisqoyacqxpgcadsom`  
**Scope:** Read-only source/catalog review only. No live payment, webhook, SQL write, secret retrieval, or production configuration change was performed.

## Executive status

Group 5 is **partially reviewed, not production-ready**. Production contains the Paystack initialization and webhook functions, and their source-level safeguards are present. However, live-mode/settlement readiness and secret presence are unverified; production payment/subscription tables currently contain no rows; renewal expiry behavior needs correction; the current public terms/pricing copy conflicts with the intended non-refundable paid-membership policy; and admin payment reporting was not found in the release client.

## Verified production components

### Paystack Edge Functions

- `initialize-paystack-payment`: ACTIVE, version 5, `verify_jwt=false`.
- `paystack-webhook`: ACTIVE, version 4, `verify_jwt=false`.
- Both deployed production function sources were re-read on 2026-12-16 and are now preserved as source snapshots in `supabase/functions/initialize-paystack-payment/index.ts` and `supabase/functions/paystack-webhook/index.ts`. These snapshots are version-control baselines, not evidence that the current branch was used to deploy production. The prior audit's byte-for-byte equivalence statement must not be treated as current source provenance.
- The initialization handler independently validates the bearer token with Supabase Auth, accepts only Plus/VIP/Premium plans (plus the separately scoped Obsidian Diamond purchase), creates a pending payment record, uses server-side `PAYSTACK_SECRET_KEY`, and requests a KES checkout.
- The webhook validates the Paystack HMAC-SHA512 signature over the raw request body, verifies the transaction directly with Paystack, checks KES amount and customer email against the pending record, and processes membership payments through `process_amora_membership_payment`.
- The webhook and database RPC contain duplicate-processing guards; the RPC locks the pending payment row with `FOR UPDATE`.
- `process_amora_membership_payment` is SECURITY DEFINER with empty search_path. Its EXECUTE ACL is limited to postgres and service_role.

### Prices

Production initialization source and release `index.html` agree:
- Free: KSh 0
- Plus: KSh 299/month
- VIP: KSh 499/month
- Premium: KSh 799/month

The database payment RPC independently checks the expected Plus/VIP/Premium KES amount. The payment table has plan, amount, currency, provider, unique reference and status checks.

### Production database evidence

Read-only production catalog/data checks found:
- `membership_payments`: 0 rows.
- `membership_subscriptions`: 0 rows.
- `profile_skin_purchases`: 0 rows.
- Authenticated users have SELECT-only access to their own payment and subscription records through owner-scoped RLS policies.
- Service-role access supports the payment workflow; the membership RPC itself runs with its restricted postgres owner privileges.

No member/payment records were modified.

## Blocking findings

### 1. Renewal currently resets rather than extends the paid period

The current `process_amora_membership_payment` function updates an existing active subscription to:
- `current_period_start = paid_at`
- `current_period_end = paid_at + interval '30 days'`

This resets an early renewal to 30 days from the new payment date and does not preserve/extend the unused remainder of the existing paid period. Define the intended renewal rule and prepare a corrected production-specific migration. It must be validated on an isolated production-shaped database before rollout.

### 2. No expiry enforcement was found in production catalog/client checks

The production routine inventory contains `process_amora_membership_payment`, profile-skin membership enforcement and membership display helpers, but no obvious membership-expiry routine or scheduled expiry job was identified in the reviewed public routines. The release client reads subscriptions by `status='active'` and does not filter `current_period_end` in the reviewed dashboard/profile-skin queries. A subscription may therefore remain treated as active after its period end unless another verified mechanism changes its status or guards access.

Required: inspect all expiry/cron mechanisms and enforce entitlement against the period end server-side. Test exact boundary behavior (before, at and after expiry), renewal, plan upgrade/downgrade and expired-account fallback.

### 3. Non-refundable policy is not yet disclosed consistently

The current release `index.html` says paid-plan benefits/prices will be confirmed before payments are enabled and that no payment is collected on the preview website. Its Terms section says the final cancellation/refund policy will be shown before paid memberships launch. This does not yet disclose the owner's approved policy that paid membership purchases are non-refundable, including when a member deletes their account.

Required: replace the preview/future-payment copy with accurate launch-state wording only when payment launch is approved, disclose the no-refund rule before checkout, and ensure deletion retains payment audit history without refunding the membership. Do not silently change the live legal/payment copy before review.

### 4. Live Paystack readiness and settlement are unverified

Source code references `PAYSTACK_SECRET_KEY`, but safe secret-presence/status inventory was not available in the connected tools. Secret values were not accessed. No Paystack dashboard live-mode status, settlement bank/account verification, live KES acceptance, or settlement evidence was available. A configured function and valid source do not prove live settlement readiness.

Required: verify secret presence by name/status only through a safe configuration check; verify Paystack account live-mode activation and settlement destination in the provider dashboard; perform a controlled low-value live transaction only after explicit approval and documented refund/settlement handling.

### 5. Admin payment reporting not verified

The reviewed release `app.js` only queries `membership_payments` for the signed-in member's checkout callback. No admin payment/subscription reporting query or UI was found in the reviewed release `app.js` and `index.html`. The master checklist's Group 6 admin work remains separate and should include least-privilege reporting, totals/status filters, payment reference and subscription period visibility without exposing secrets or allowing payment-row mutation.

## Runtime tests still required

Use disposable test accounts and a non-production Paystack test environment:
- Valid and invalid initialization auth; invalid plan; each agreed amount and KES currency.
- Valid webhook signature; invalid/missing signature; malformed body; ignored event.
- Paystack verification failure, non-success transaction, amount/currency/email mismatch.
- Successful callback, duplicate callback/replay, failed payment and concurrent duplicate callback.
- Payment row and subscription updated atomically; failed processing leaves a recoverable pending state.
- Free/Plus/VIP/Premium entitlement matrix, upgrades/downgrades, early renewal, expiry boundaries and expired access.
- Payment history owner isolation and admin reporting permissions.
- Account deletion retains the payment audit record with user link anonymized per the approved retention policy; no refund is issued.

## Current completion boundary

Completed: production function/source review, source-level signature and transaction-verification review, price cross-check, read-only schema/RLS/data inventory.

Not completed: live-mode/settlement verification, secret presence verification, runtime payment/webhook tests, renewal fix, expiry enforcement validation, non-refundable terms correction, and admin payment reporting.

**Safety:** No production Edge Function was deployed or invoked, no SQL was written, no secrets were read, and no live payment was initiated.


## Follow-up implementation work — 2026-12-16

The following changes were committed to the release branch after the initial audit:

- `app.js`: profile-skin membership lookup and member-dashboard membership lookup now load active subscription periods and select only a period whose start is not in the future and whose end is later than the current time. If none qualifies, the UI falls back to Free.
- `index.html`: the plan-page note and Membership and Payments terms now disclose that completed paid membership purchases are non-refundable, including after account deletion. The preview notice remains: no payment is collected on this preview website and paid benefits must be confirmed before enabling payments.
- Added `supabase/production/drafts/20261216_group_5_renewal_expiry_DRAFT.sql`: renewal processing now anchors the next 30 days to the later of the existing paid-through date and payment timestamp; expired active rows are closed; payment rows are linked to the resulting subscription; the profile-skin database trigger now checks period start/end.

### Additional lifecycle source hardening — 2026-12-17

- `process_amora_membership_payment` now treats `captured_unapplied` as an idempotent no-op, records verified late success for a null owner as `captured_unapplied`, and accepts a provider-verified success from a locally failed row.
- Early renewal preserves a future-dated paid period and extends from the later of existing period start/end/payment time.
- Added an admin-only manual Paystack reconciler, capped at 20 rows per table per invocation, which verifies exact references and leaves transient/unknown provider states pending. It is source-only, requires the Group 5 payment safeguards plus Group 3 admin foundation, and is not deployed.
- The webhook's null-owner path now safely handles both pending and failed rows.

### What these changes do not prove

- The SQL file is a DRAFT and has not been applied to production or development. Its syntax, grants, trigger attachment, transaction behavior, concurrency and renewal cases still require execution in a faithful isolated production-shaped database.
- Client UI checks are not a security boundary. The skin trigger and existing server-side membership RPCs must all be validated; any other premium feature must enforce expiry server-side too.
- No production `pg_cron` extension/job was found. The current approach gates entitlements by timestamps and closes expired rows on the next successful payment; it does not run a scheduled status-expiry job. Decide whether a scheduled expiry job is required for reporting/cleanup.
- Paystack live mode, settlement destination, KES settlement and production secret presence cannot be verified from repository/source/database read access. No secret values were accessed and no payment was attempted.
- No production-shaped isolated test environment is available: Supabase rejected branch creation on the current Free plan. Do not substitute the development project, whose schema is ahead of production.
- Admin payment reporting remains unimplemented/unverified. The reviewed release UI has no admin payment report, and the earlier production audit found no `public.amora_admins` table. Admin reporting must wait for a verified admin authorization model (do not expose payment rows to all authenticated users).

### Updated completion boundary

Source changes committed: early-renewal SQL draft, period-based app entitlement lookups, period-based profile-skin trigger draft, and non-refundable policy copy.

Still blocked: isolated database execution/tests, Paystack dashboard/live settlement checks, safe secret-presence check, admin-role/reporting design and runtime payment/webhook test matrix. Group 5 remains incomplete and is not approved for paid production launch.


## Follow-up verification — additional production mismatches

Read-only checks on 2026-12-16 found further items that must be resolved before release:

- Production does not contain `public.select_amora_profile_skin(text)`, although release `app.js` invokes it. The matching function exists in development but depends on helper functions not present in production. A production-specific replacement has been added to the un-applied draft migration with authenticated-only execution and timestamp-gated plan checks.
- Production's `profile_skin_selections` SELECT policy is owner-only. The release Discover code queried this table for other members, so it could not reliably retrieve other members' selections. A new draft `get_amora_visible_profile_skins(uuid[])` RPC returns only discoverable members' selections while the corresponding membership period or one-time Obsidian purchase remains valid. Release `app.js` now calls this RPC.
- Production's existing skin trigger is attached to INSERT and UPDATE, but its old entitlement function omitted the luxury skin IDs and did not check membership period timestamps. The draft now includes Plus/VIP/Premium tier groups, the one-time Obsidian purchase check, and timestamp validation. App-side labels now reflect Plus/VIP/Premium tier eligibility and fall back to the Free skin when a previously selected paid skin is no longer entitled.
- Production constraints confirm the Obsidian purchase is KSh 70, KES, Paystack-only, and unique per user/skin. The membership-payment table is KES-only and validates Plus/VIP/Premium amounts.
- **Account-deletion retention mismatch:** production `membership_payments.user_id` is NOT NULL and its foreign key uses ON DELETE CASCADE. This conflicts with the previously approved retention approach (keep payment audit history and set user_id to NULL on account deletion). `profile_skin_purchases.user_id` also cascades on deletion. This requires a coordinated account-deletion/schema migration and must be fixed before claiming payment-history retention. No data or schema was changed.
- The current production `get_amora_visible_profile_memberships(uuid[])` helper already filters by subscription start/end timestamps, discoverability and visibility. The new skin lookup draft follows the same visibility boundary.

### Additional draft validation items

- Verify all UI skin IDs against SVG symbol IDs and the database trigger mapping.
- Verify the unique primary key on `profile_skin_selections(user_id)` supports the RPC upsert (confirmed in production catalog).
- Confirm the new selection RPC is SECURITY DEFINER with empty search_path and authenticated-only EXECUTE after migration.
- Confirm the public skin lookup RPC cannot reveal hidden/non-discoverable profiles or expired paid skins.
- Resolve payment and one-time skin purchase retention behavior before account deletion is released.

No production writes, deployments, payment attempts, or secret reads were performed during these checks.


## Paystack source review follow-up

- [x] Re-read active production Edge Function source for initialization (v5) and webhook (v4).
- [x] Confirmed initialization validates the member token independently because gateway JWT verification is disabled; it uses server-side Paystack credentials and server-defined KES prices.
- [x] Confirmed webhook validates HMAC-SHA512 over the raw body, verifies the transaction directly with Paystack, checks KES amount and account email, then invokes the locked payment RPC.
- [x] Added comprehensive test matrix in `AMORA_GROUP_5_PAYMENT_TEST_PLAN.md`.
- [ ] Remediate provider edge cases before runtime tests: failed/cancelled events remain pending; Obsidian retry overwrites the previous reference; membership checkout allows multiple pending attempts; deleted-account pending payments need explicit handling; no pending reconciliation worker exists.
- [ ] Confirm Paystack live-mode and settlement settings in provider dashboard; current connected tools do not expose that dashboard.
- [ ] Verify secret presence by name/status only. The current Supabase toolset does not expose a safe secret inventory action; no secret values were accessed.
- [ ] Execute test-mode requests and replay/concurrency cases in an isolated environment. Production branch creation is unavailable on the Free organization plan.
- [ ] Implement admin payment reporting only after a verified admin identity/authorization model exists.

No production writes, Edge Function deployment, payment requests or secret reads were performed.


### Version-controlled production Edge Function snapshots — 2026-12-16

- [x] Added the exact active production initialization source (v5) to `supabase/functions/initialize-paystack-payment/index.ts`.
- [x] Added the exact active production webhook source (v4) to `supabase/functions/paystack-webhook/index.ts`.
- [x] Marked both files explicitly as production snapshots that have not been deployed from this repository.
- [ ] Review and implement the payment-attempt lifecycle corrections described in `AMORA_GROUP_5_PAYMENT_LIFECYCLE_REMEDIATION.md`.
- [ ] Compile/type-check and run isolated integration tests before considering any deployment.

The source snapshot establishes a reviewable baseline. It does not fix the identified lifecycle defects and does not change the active production functions.


### Deno CI validation — 2026-12-16

- [x] GitHub Actions run `49807752623` completed successfully for commit `da05e24c8f8591a8115685f7822e2a5c62d441b8`.
- [x] The `deno-check` job completed both payment Edge Function type-check steps successfully.
- [ ] SQL migration execution and Paystack integration/concurrency tests remain outstanding; Deno type-check success is not runtime validation.


### Final candidate Deno re-check — 2026-12-16

- [x] After adding exact provider-reference binding to the webhook verification, GitHub Actions run `49808036572` passed on candidate commit `dc2b4b7eacc447c1f378ae58356add695ccead8c`.
- [x] Both Edge Function type-check steps passed.
- [ ] SQL and Paystack runtime/concurrency tests remain open.


## Payment lifecycle candidate validation update — 2026-12-16

- Three source-level defects have candidate fixes on `production-release-2026-12-16`: failed provider-event reconciliation, immutable Obsidian retry attempts, and one-pending-membership-checkout protection.
- The candidate SQL migration passed against a disposable PostgreSQL 17.12 fixture based on production catalog metadata. Assertions covered membership pending uniqueness, retry after failure, immutable skin attempts, idempotent entitlement processing, deleted-account delayed callback handling, and least-privilege access.
- The skin RPC now uses `SECURITY INVOKER`; service-role permissions are explicit and public/authenticated access is denied.
- Both Deno type-checks and the PostgreSQL migration/assertion job passed in [GitHub Actions run 49808857998](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49808857998).
- **Release boundary:** this is candidate-source and isolated-database evidence only. The SQL file remains in `production/drafts`; production Edge Functions remain v5/v4; no production DDL, deployment, Paystack transaction, or secret access was performed.
- Remaining release blockers include Paystack test-mode runtime verification, membership payment retention during account deletion, pending-payment reconciliation policy, admin authorization, and ordered production migration approval.


## Account-deletion integration evidence — 2026-12-16

- Payment retention candidate now preserves membership and legacy skin payment records with `user_id = NULL` after Auth deletion.
- Verified late provider success for a deleted account is recorded as `captured_unapplied`; no membership or skin entitlement is created.
- Report anonymization and moderation queue labeling are included in the deletion-retention candidate, gated on the production admin authorization/moderation foundation.
- Storage inventory is restricted to `service_role` and includes a path fallback only when both owner metadata fields are absent.
- Disposable PostgreSQL 17.12 migration, payment, report, Storage and duplicate-pending preflight tests plus all Deno checks passed in [CI run 49810993362](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49810993362).
- Production remains unchanged: payment-attempt table and admin moderation functions are absent; production Edge Functions remain Paystack initializer v5 and webhook v4. No account deletion function is deployed.
- Remaining release gates: production admin authorization, UI integration, Paystack provider runtime tests, isolated Supabase Auth/Storage end-to-end deletion, and ordered deployment approval.


## Client payment callback follow-up — 2026-12-17

- Fixed the login flow to retain the `data` returned by `signInWithPassword`; the saved-payment-reference path now passes the authenticated user's record to `loadPaymentStatus` instead of referencing an undefined variable.
- Cleared the active in-memory payment reference together with local storage after the payment-status view has confirmed a terminal successful/failed result, preventing a stale reference from shadowing later payment lookups.
- Kept pending references available while provider confirmation is outstanding so the member can refresh payment status without initiating another checkout.
- Updated the app shell to `amora-shell-v78`, `app.js?v=62`, and service-worker registration `?v=50`.

This is a client-side correction only. It does not change Paystack configuration, payment rows, Edge Functions deployed in production, database schema, or live payment state.

## Remaining Group 5 release gates

- Renewal/expiry draft migration still needs isolated production-shaped execution and full boundary/renewal tests.
- Paystack test-mode runtime, webhook replay and concurrency tests remain outstanding.
- Safe live-mode, KES settlement destination and secret-presence checks remain unavailable through the current project connection.
- Admin payment reporting requires a verified admin authorization model and is tracked with the Admin group.
- Group 5 is not approved for paid production launch.


## Admin payment reporting client view — 2026-12-17

- Replaced the raw JSON payment overview with administrator-only summary tiles for all-time and current-month successful KES receipts, successful/pending/failed/refunded counts, and captured-but-unapplied payments.
- Added a recent payment table with date, member label, plan, KES amount, status and provider reference.
- Added local status filtering and search by reference, member label or plan.
- The page loads only after `is_amora_admin()` confirms owner-admin access; support-scoped staff are not sent through the payment overview loader.
- The candidate `admin_get_payment_overview()` RPC now returns a `captured_unapplied_count` metric to make retained post-deletion captures visible.
- No payment-row write controls were added. The report exposes no secrets, card data or customer email addresses.
- Updated shell to `amora-shell-v79`, `app.js?v=63`, `styles.css?v=65`, service-worker registration `?v=51`.

**Release boundary:** This UI depends on the candidate admin/payment RPCs and the verified owner-admin authorization schema. Those objects are not yet in production. Admin payment reporting is implemented in candidate client/source only and is not live.
