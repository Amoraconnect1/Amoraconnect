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

## Premium skin checkout removal — 2026-12-17

- Removed the unreachable standalone Obsidian KSh 70 purchase branch from the release Paystack initializer. It now creates membership payment attempts only; non-empty `product` requests are rejected with HTTP 410 and the Premium-included explanation.
- Legacy webhook reconciliation remains in place for any already-created historical skin payment references; no new standalone skin checkout can be initiated by the initializer.
- Release validation run 60 passed the membership-only initializer assertion, Deno type-checks, payment-attempt SQL assertions, account-deletion retention checks and the other release foundation jobs.
- No provider transactions, production deployments, secret reads or live database changes were performed. Paystack live-mode/settlement verification and isolated provider runtime tests remain open.
## Membership non-refund wording alignment — 2026-12-17

The prelaunch Terms now state the non-refundable rule for completed membership purchases and limit the legacy skin-purchase clause to transactions made before standalone skin checkout was paused. The account-deletion acknowledgement continues to make clear that deleting an account does not refund completed purchases. Prelaunch validation run 19 and static checks run 432 passed the updated wording/cache checks.
## Membership tier / skin privacy verification — 2026-12-17

Release validation run 118 passed the expanded disposable tests for Premium Obsidian entitlement and profile-visibility boundaries. Membership-tier and skin lookup RPCs now respect mutual blocks, incognito mode, active Speed Date relationships, and shared community/group-date/event contexts. Those shared-context exceptions stop working when their corresponding feature flag is off. The Premium entitlement period is checked against both `current_period_start` and `current_period_end`; expired Premium access no longer exposes Premium-only skins or membership labels.
Release validation run 140 additionally passed the expanded shared-context tests: Premium membership and skin visibility remain available to legitimate community, accepted group-date and event peers when Discover is off, but disappear when those context features are disabled or a mutual block exists. Moments/Music/social feature read gates passed in the same disposable fixture.

## Payment ledger access hardening follow-up — 2026-12-24

- The checkout-return callback in `app.js` previously queried `membership_payments` directly for the signed-in member's plan and status. This would stop working if authenticated table grants were removed.
- Added `public.get_amora_membership_payment_status(text)` to the un-applied membership-payment grants draft. It is SECURITY DEFINER with an empty search_path, matches both `auth.uid()` and the exact payment reference, and returns only `plan` and `status`.
- The browser callback now uses that RPC. It no longer directly selects from `membership_payments`.
- The grants draft revokes table and column privileges from PUBLIC, anon, authenticated and service_role, then grants service_role only SELECT/INSERT/UPDATE. The member-facing RPC is separately executable by authenticated only.
- Disposable PostgreSQL tests deliberately grant excessive privileges to PUBLIC, anon, authenticated and service_role, apply the draft, then verify direct table access is removed, service_role retains only required operations, the owner can retrieve their own payment status, another member receives no row, and anon cannot execute the RPC.
- GitHub Actions run 728 passed on candidate commit `a1bf98fc8d6c57d8e6a8fbd4d62ccb555030ae62`, including the membership payment grants/RPC assertions, all other payment/retention/Storage checks, admin staff-role tests, and Edge Function type checks.
- **Release boundary:** the SQL remains a DRAFT and has not been applied to production. No live payment was initiated, no production database permissions were changed, and no production Edge Function was deployed. Provider live-mode/settlement verification remains outstanding.


## Admin aggregate payment reporting follow-up — 2026-12-24

- The staging admin analytics draft now reports active paid members, successful membership payments, KSh revenue, and a one-member/one-tier breakdown across Free, Plus, VIP and Premium. It also reports registrations, activity, matches, likes and messages.
- Owner access is full; the Analyst staff role can view analytics only. Moderator and Support roles are scoped to their respective report-review and support-inbox sections.
- The analytics and staff permission drafts passed disposable PostgreSQL privacy/aggregate assertions in GitHub Actions run 704; the expanded role boundary and payment status RPC checks passed in run 728.
- This is aggregate operational reporting, not a transaction-level payment ledger UI. No provider references or payment secrets are exposed in the analytics cards.
- The analytics and staff SQL remain un-applied drafts. No production reporting tables/functions were changed.

## Browser RPC contract reconciliation — 2026-12-24

A final cross-file check found that the browser client calls `get_amora_visible_profile_skins(uuid[])`, while the later tier/privacy draft originally defined `get_amora_visible_profile_skin_selections(uuid[])`. The earlier renewal/expiry draft defined the browser's expected name, but its visibility predicate was weaker than the later reviewed tier/privacy implementation. This would have left the client calling a function with incomplete block/incognito/shared-context protections if the drafts were assembled as-is.

- [x] Updated `20261217_tier_based_skin_entitlements_DRAFT.sql` to define and grant the exact browser RPC name, `get_amora_visible_profile_skins(uuid[])`, while retaining the stronger tier/privacy visibility predicate.
- [x] The secure implementation checks app availability, mutual blocks, Discover visibility, incognito exceptions, active Speed Date peers and feature-gated shared community/group-date/event contexts, and only returns currently entitled skin selections.
- [ ] Confirm migration assembly applies the later secure definition after the earlier renewal/expiry draft, and add an explicit browser-RPC contract assertion to CI if one is not already present.
- [ ] Run the full predicate matrix on isolated production-shaped Supabase before production approval.

This correction is source-only. No production SQL, deployment, account or payment was changed.

## Cross-file RPC and payment-ledger verification — 2026-12-24

- [x] Browser `app.js` calls `get_amora_visible_profile_skins(uuid[])`; the tier/privacy migration and SQL assertions now use that exact function name. The obsolete `get_amora_visible_profile_skin_selections` name is absent from the staging source/test files checked.
- [x] GitHub Actions run `51546301606` completed successfully on commit `7538b04fba0075c081be8f69a57f8ec11059ecdc`; Deno Edge Function type-check, disposable payment/retention/Storage PostgreSQL checks, and disposable feature/privacy/skin/TURN PostgreSQL checks all passed.
- [x] Scanned all 15 JavaScript, TypeScript and HTML files in the staging branch tree. The browser contains no direct `membership_payments` table query and uses `get_amora_membership_payment_status`. Direct membership-ledger reads/writes remain only in the server-side Paystack initializer and webhook handler, as intended.
- [x] Reviewed deleted-account payment callback handling: verified late success on a payment row whose `user_id` is NULL is recorded as `captured_unapplied` and does not grant membership; duplicate already-reconciled callbacks are idempotently acknowledged.
- [ ] The account-deletion retention migration remains a draft and depends on the report moderation foundation and exact production FK inventory. It has not been applied to production.
- [ ] Production Paystack functions remain older deployed versions until the coordinated migration/deployment gate is approved and validated.

All checks above are source/CI checks. They do not constitute production deployment, live Paystack settlement verification, or approval to execute SQL. Production remains unchanged.

## Staff audit retention dependency — 2026-12-24

A cross-domain account-deletion review found that the new owner-managed staff audit table originally had non-null actor/target Auth foreign keys with default restrictive deletion behavior. Deleting a former staff member could therefore fail even after payment/report retention had been fixed.

- [x] Updated `20261224_admin_staff_management_DRAFT.sql`: active staff membership still cascades away with the deleted Auth user; `granted_by`, audit `actor_id`, and audit `target_user_id` are nullable and use `ON DELETE SET NULL`.
- [x] Added a disposable SQL assertion: delete a staff fixture user, verify the live staff row is removed, and verify the audit event remains with its target identity nulled.
- [ ] Await CI validation of the updated migration and assertion.

The older legacy `amora_admin_staff_permission_audit` table stores actor/target UUIDs without Auth foreign keys and is already nullable, so it does not block Auth deletion. The support-ticket member link intentionally cascades, matching deletion of private support content. No production schema was changed.

## Deleted-account payment processing guard — 2026-12-24

Added defense in depth to `process_amora_membership_payment(text,timestamptz)`: after loading a pending payment, the routine explicitly rejects a NULL `user_id` before any subscription mutation. The webhook already records a verified late success as `captured_unapplied`; this SQL guard prevents alternate server-side invocation from creating an unintended entitlement.

- [x] Added a NULL-owner pending payment fixture to the disposable renewal bootstrap.
- [x] Added an assertion that the renewal RPC rejects it and creates no subscription.
- [ ] Await CI on the updated SQL and test.

Source/test only; no production function or payment was changed.

## Report moderation and account-deletion compatibility — 2026-12-24

A deeper review of the final migration order found two retention gaps in the account-deletion draft:
- The retention draft replaced admin_list_member_reports() with an owner-only is_amora_admin() check, which would have silently removed the newer moderator staff role's report queue access after migration.
- Moderator free-text notes are stored in the private member_report_reviews audit table as well as the older member_reports.review_note column. Clearing only the latter would have retained free-text PII in the private audit table.

Corrections:
- [x] Retention queue now uses is_amora_staff('reports'), retains the dashboard's pending-first ordering and 100-row cap, and labels NULL participants as Deleted member.
- [x] Retention preflight requires the private member_report_reviews table and staff authorization helper.
- [x] The Auth BEFORE DELETE trigger clears private review-note text only for reports involving the deleted participant or written by the deleted reviewer; non-identifying review event metadata remains.
- [x] Disposable account-deletion tests now seed both report-review-note locations and assert all free-text notes are erased while report category/status/timestamps and private audit events remain.
- [x] Release CI static assertions check that moderator access and private note erasure cannot regress.
- [x] Moderator authorization and account-retention note-erasure tests passed all three CI jobs in run `51548541780` on commit `5b017255ad51d9110edfe0897574ac4b833a8e19`.
- [x] Additional assertions confirm the non-identifying review audit events survive anonymization, reviewer links are nulled, and free-text notes are erased; all three CI jobs passed in run `51548651523` on commit `4416a0ec4e99fc3696f4e6f55033cc604d049b32`.

No production schema, account or payment was changed.

## Direct read-only production reconciliation — 2026-12-24

Read-only Supabase MCP inspection of project `jxhisqoyacqxpgcadsom` confirms the live database is ACTIVE_HEALTHY on PostgreSQL 17.12. This is the current source of truth and supersedes the older baseline count recorded earlier in this document.

### Live migration/schema state
- [x] Supabase migration history contains 22 applied entries; latest is `20261224072218` (`amora_admin_dashboard_core`). The prior 18-migration count is stale.
- [x] Public schema inventory currently contains 20 tables, all with RLS enabled. The live database includes `amora_admins`, `amora_global_settings`, and `member_report_reviews`.
- [x] Migration history includes `20261224072204` (`amora_admin_helper_foundation`) and `20261224072218` (`amora_admin_dashboard_core`). These were already present before this read-only inspection; no production migration was applied during this session.
- [ ] The exact SQL files corresponding to those two applied migration-history rows are not present in the repository migration directory. Preserve the live definitions as the baseline; do not replay the drafts or recreate these migrations.
- [ ] Owner-managed `amora_admin_staff` registry / `is_amora_staff(text)` role layer is not present in the live database; it remains a candidate migration.

### Live payment and retention state
- [x] `membership_payments.user_id` is NOT NULL with `ON DELETE CASCADE`; its status CHECK does not include `captured_unapplied`.
- [x] `profile_skin_purchases.user_id` is NOT NULL with `ON DELETE CASCADE`.
- [x] `member_reports.reporter_id` and `reported_user_id` are NOT NULL with `ON DELETE CASCADE`.
- [x] `member_report_reviews.reviewer_id` is nullable with `ON DELETE SET NULL`; `report_id` cascades with report deletion.
- [x] `process_amora_membership_payment(text,timestamptz)` is still the older live implementation: it resets the active period to paid_at + 30 days, has no NULL-owner guard, and does not preserve unused time on early renewal.
- [x] `get_amora_membership_payment_status(text)` is absent from production.
- [x] `admin_list_member_reports()` is SECURITY DEFINER with empty search_path and authenticated-only EXECUTE, but its current authorization check is owner-only `is_amora_admin()` rather than the planned staff reports permission.
- [ ] The account-retention draft must follow payment safeguards and staff-role installation; it must replace the report queue with the staff-aware, anonymized version and clear free-text notes from BOTH member_reports.review_note and member_report_reviews.review_note.

### Live application / Edge Function mismatch
- [x] Main-branch `app.js` still contains one direct browser query to `membership_payments` and does not yet call the member-scoped payment-status RPC.
- [x] Production Edge Function inventory reports `initialize-paystack-payment` version 7 and `paystack-webhook` version 6.
- [x] The deployed initializer still accepts standalone Obsidian checkout; the current release source has paused that flow because Obsidian is Premium-included.
- [x] The deployed webhook only processes `charge.success`; the current release source includes the hardened success/failure and deleted-account handling path. Do not treat the deployed function versions as matching the current release source.
- [ ] Deploy the member-scoped RPC, payment grants and matching app/Edge Function versions only as one owner-approved compatible release after production-shaped validation.

### Live ACL / advisor findings
- [x] `authenticated` currently has SELECT on `membership_payments` (with own-row RLS); `service_role` has SELECT/INSERT/UPDATE plus excess REFERENCES/TRIGGER/TRUNCATE privileges.
- [x] `anon` and `authenticated` retain REFERENCES/TRIGGER/TRUNCATE on `member_reports`; `anon` and `authenticated` retain excess REFERENCES/TRIGGER/TRUNCATE on `profile_skin_purchases`; authenticated also has SELECT on skin purchase rows under RLS.
- [x] Supabase advisor reports duplicate indexes `member_reports_admin_queue_idx` and `member_reports_status_created_idx`; remove one only through a separately reviewed migration after checking both definitions and dependencies.
- [x] Supabase advisor reports nine authenticated-callable SECURITY DEFINER functions. These are not automatically vulnerabilities: each has internal authorization or scoped visibility checks, but the actor matrix and least-privilege EXECUTE grants remain release gates.
- [x] Leaked-password protection remains disabled on the current plan; previously deferred and not changed.

No production DDL, data, Edge Function, payment setting, secret or deployment was changed during this read-only reconciliation.

### Live Storage, Realtime and scheduler inventory
- [x] Storage has only `avatars` (public, 5 MiB, JPEG/PNG/WebP) and `moments` (private, 50 MiB, images/GIF/video). No `chat-media` or `profile-media` bucket exists in production.
- [x] Storage policies currently cover owner-scoped avatar uploads/updates/deletes and owner-scoped moment uploads/deletes plus approved-or-own moment reads.
- [x] `supabase_realtime` currently publishes only `public.messages`; other planned realtime features are not published.
- [x] `cron.job` is absent; no database cron scheduler is installed/configured for membership expiry or other Amora cleanup.
- [ ] Before client cutover, create and actor-test private `chat-media` and `profile-media` buckets/policies, and add only the required Realtime tables after their schema/RLS are installed.
- [ ] Decide whether expiry requires a scheduled cleanup job or whether period-end timestamp gating is sufficient for launch. Do not assume a cron job exists.

## Duplicate report index cleanup candidate — 2026-12-24

Read-only catalog inspection confirmed `member_reports_admin_queue_idx` and `member_reports_status_created_idx` are identical B-tree indexes on `(status, created_at DESC)`. At inspection, the retained candidate `member_reports_admin_queue_idx` had recorded scans while `member_reports_status_created_idx` had zero scans.

- [x] Added `20261224_duplicate_member_report_index_cleanup_DRAFT.sql`; it checks both exact live index definitions and refuses to drop if they differ.
- [x] Added disposable PostgreSQL setup/assertions and release CI coverage.
- [ ] Await CI validation. This draft is not applied to production.

## Moderator RPC cutover gap closed in candidate staff draft — 2026-12-24

Because the live admin dashboard core was applied before the new staff roles, its existing `admin_list_member_reports()` and `admin_review_member_report()` functions still checked only `is_amora_admin()`. Merely adding `is_amora_staff()` would not have given moderators real report access.

- [x] The staff-management draft now replaces both report RPC authorization checks with `is_amora_staff('reports')`, preserving the existing return contract, queue ordering/limit and private review audit writes.
- [x] Staff tests now prove analysts cannot list reports and moderators can list and resolve a pending report through the actual RPCs, with the review event recorded in `member_report_reviews`.
- [x] Moderator RPC tests and static assertions passed all three CI jobs in run `51548541780` on commit `5b017255ad51d9110edfe0897574ac4b833a8e19`.
- [ ] Account-retention draft later redefines the list RPC again, preserving the same moderator authorization and adding anonymized member labels.

## Member navigation cleanup — 2026-12-24

The staging PWA had retained a generic member `Dashboard` page alongside the separate owner/staff Admin area. The generic page conflicted with the agreed navigation model (post-login Discover, no regular-user dashboard).
- [x] Removed the member Dashboard page and its main-nav link; the separate permission-gated Admin page remains.
- [x] Replaced the member dashboard refresh routine with a small membership-badge refresh on the profile, avoiding unused match/notification summary queries.
- [x] Updated the PWA service-worker cache to `amora-auth-v68` and app asset to `app.js?v=55`.
- [x] Added safe navigation fallback so users with an old saved `dashboard` route land on Discover after sign-in instead of seeing a blank page.
- [ ] Await CI for the UI/navigation assertions; current preview deployment still points to an earlier documentation-only commit, so it does not yet show this UI change.

### Live feature-flag / missing-table mismatch
- [x] Read-only query confirmed `communities_enabled`, `group_dates_enabled`, `events_enabled`, and `music_enabled` are currently TRUE in production.
- [x] The current 20-table public schema does not include the corresponding community, group-date, event or music feature tables. The new UI must not expose those features against the incomplete production schema.
- [x] `discover_enabled`, `moments_enabled`, and `premium_memberships_enabled` are TRUE; `maintenance_mode` is FALSE.
- [ ] Before client cutover, either install and validate each complete feature schema/RPC/RLS/Storage/notification contract, or owner-approve disabling the four unavailable feature flags. No live flags were changed.

### Member navigation CI result
- [x] Member dashboard removal, old saved-route fallback, PWA cache alignment and release static checks passed all three CI jobs in run `51549133325` on commit `725169a55e304dadeb19ac819fcc3e09bef12d1d`.
- [ ] Fresh Vercel preview remains blocked by the Vercel API deployment quota; latest READY preview is older than the navigation change.