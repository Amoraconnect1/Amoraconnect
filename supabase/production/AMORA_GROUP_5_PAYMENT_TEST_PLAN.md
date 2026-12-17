# AmoraConnect — Group 5 Payment and Membership Test Plan

**Status:** Earlier candidate SQL/static Edge Function CI checks passed. Additional 2026-12-17 changes (late-success handling, future-period renewal, admin reconciliation worker and runtime hardening) have not yet been re-tested; all final tests remain deferred to the final testing phase. Paystack provider runtime tests, account-deletion retention and production release gates remain open.  
**Date:** 2026-12-16  
**Scope:** Paystack initialization, webhook verification, membership subscription RPC, paid skins, expiry, and account-deletion retention.

## Verified production baseline (read-only)

- Supabase production project is active and on the Free organization tier.
- Production has active Edge Functions `initialize-paystack-payment` (version 5) and `paystack-webhook` (version 4), both with gateway JWT verification disabled; each handler performs its own relevant authentication/signature verification.
- Membership prices are constrained to Plus KSh 299, VIP KSh 499 and Premium KSh 799; currency is KES and provider is Paystack.
- Obsidian Diamond skin purchase is KSh 70, KES, Paystack-only.
- Membership, payment and skin purchase tables currently contain zero rows.
- `process_amora_membership_payment(text,timestamptz)` is SECURITY DEFINER, has an empty search_path and is executable by service_role/postgres/supabase_admin only.
- The production skin-selection trigger is attached BEFORE INSERT and BEFORE UPDATE.
- Production owner-read RLS exists on membership subscriptions and payment rows; no admin payment-reporting authorization model was found.
- The production project has no isolated branch. The organization is on the Free plan and Supabase branching requires Pro. No staging compute is running.

## Test matrix — initialization

| Case | Input/setup | Expected result |
|---|---|---|
| I-01 | Missing Authorization header | HTTP 401; no payment row |
| I-02 | Invalid/expired bearer token | HTTP 401; no payment row |
| I-03 | Authenticated request, unknown plan | HTTP 400; no payment row |
| I-04 | Plus | KES 29900 Paystack minor units; pending payment row; authorization URL |
| I-05 | VIP | KES 49900 Paystack minor units; pending payment row; authorization URL |
| I-06 | Premium | KES 79900 Paystack minor units; pending payment row; authorization URL |
| I-07 | Obsidian Diamond | KES 7000 minor units; one pending purchase per user/skin |
| I-08 | Existing successful Obsidian purchase | HTTP 409; no second purchase |
| I-09 | Existing pending Obsidian purchase | HTTP 409; no second checkout |
| I-10 | Paystack initialize returns a valid non-success/missing authorization response | HTTP 502; attempt marked failed |
| I-10a | Paystack initialize times out or returns malformed/untrusted JSON | Controlled server error; attempt remains pending for Paystack reconciliation (never assume failure) |
| I-11 | Missing Paystack secret | HTTP 503; no provider call |
| I-12 | Unexpected Origin | HTTP 403 before checkout creation; no payment attempt row |

## Test matrix — webhook and database processing

| Case | Input/setup | Expected result |
|---|---|---|
| W-01 | GET or other non-POST | HTTP 405 |
| W-02 | Missing secret | HTTP 503 |
| W-03 | Invalid HMAC signature | HTTP 401; no database mutation |
| W-04 | Malformed JSON with otherwise valid signature | Controlled client error; no mutation |
| W-05 | Non-`charge.success` event | HTTP 200 ignored |
| W-06 | Unknown reference | HTTP 404 |
| W-07 | Paystack verify request fails / transaction not successful | No entitlement; non-success response |
| W-08 | Currency not KES | HTTP 400; no entitlement |
| W-09 | Amount mismatch | HTTP 400; no entitlement |
| W-10 | Customer email mismatch | HTTP 400; no entitlement |
| W-11 | Valid Plus/VIP/Premium payment | Exactly one successful payment and one matching active subscription |
| W-12 | Same webhook replay | HTTP 200 already processed; no duplicate subscription |
| W-13 | Two concurrent callbacks for same reference | Exactly one processing transaction |
| W-14 | Two different paid references for same user concurrently | Serialized; paid periods must not be overwritten or lost |
| W-15 | Database error mid-processing | Payment and subscription changes roll back atomically |
| W-16 | Valid Obsidian purchase | Purchase becomes successful exactly once |
| W-17 | Duplicate Obsidian callback | No duplicate purchase or entitlement mutation |
| W-18 | Verified membership charge arrives after account deletion (`user_id IS NULL`) | Payment becomes `captured_unapplied`; no subscription or entitlement is created |
| W-19 | Duplicate callback or direct RPC replay for `captured_unapplied` | Idempotent no-op; status remains `captured_unapplied`; no subscription is created |

| W-20 | Verified success arrives after an earlier verified failed event for the same reference | Failed row is promoted to successful exactly once; no duplicate subscription |
| W-21 | Direct membership RPC replay for `captured_unapplied` | Returns idempotent false/no-op; never creates a subscription |
| W-22 | Admin reconciliation scans old pending membership/skin attempts | Verifies exact Paystack references; only terminal provider states change local status |
| W-23 | Reconciliation sees provider pending/timeout/malformed reference | Leaves attempt pending and records transient/manual-review count |
| W-24 | Reconciliation sees deleted owner with verified success | Marks captured_unapplied; no membership or skin entitlement |
| W-25 | Non-admin invokes reconciler | HTTP 403; no Paystack verification calls or database changes |

## Test matrix — membership periods and skins

- Free users can select only the six Free skins.
- Plus users can select Plus and Free skins, but not VIP or Premium skins.
- VIP users can select VIP, Plus and Free skins, but not Premium skins.
- Premium users can select all membership-tier skins.
- Obsidian Diamond requires its successful KSh 70 purchase, independent of membership tier.
- A future-dated membership period must not grant paid access before its start.
- At the exact `current_period_end` boundary, paid access must be denied.
- After expiry, Discover must not display a paid skin and the account's own skin selector must fall back to a Free skin.
- Early renewal must add 30 days after the existing paid-through date rather than resetting the period to 30 days from payment.
- New payment processing must not create duplicate active subscriptions for one user.
- Verify all 30 skin IDs against SVG assets, client cards and database enforcement mappings.

## Test matrix — account deletion and retained payment history

**Current production blocker:** `membership_payments.user_id` is NOT NULL and its FK uses ON DELETE CASCADE. The approved policy is to retain financial audit history while removing the user's identifying link. This cannot be claimed as implemented.

Before release:
1. Define how account deletion handles pending Paystack payments. A pending transaction must not later grant membership to a deleted account or silently become an untraceable successful charge.
2. Coordinate schema FK/nullability changes with the `delete-account` Edge Function and its audit behavior.
3. Preserve successful payment amount, currency, provider, reference, status, paid timestamp and subscription relationship as required by the retention policy, while anonymizing the user link.
4. Define retention for Obsidian Diamond purchases and the user's entitlement after account deletion.
5. Test deletion before payment, during pending payment, after successful payment, and after failed payment using disposable users.

## Paystack provider readiness checks (dashboard required)

- Confirm the account is activated for live transactions.
- Confirm KES is enabled for the merchant and settlement currency.
- Confirm the settlement bank/mobile-money destination and settlement schedule.
- Confirm webhook URL points to the production `paystack-webhook` function.
- Confirm the live secret exists in Supabase Edge Function secrets by name/status only; never retrieve, print, commit or share the value.
- Confirm test-mode credentials and webhook simulation are available before runtime test execution.

## Admin reporting security gate

No payment reporting endpoint or admin authorization table was found in the production baseline. Do not expose payment rows to all authenticated users. Build reporting only after the owner/admin identity and least-privilege policy are verified; log access and avoid exposing unnecessary customer/payment details.

## Current limitations and release gate

- The Supabase organization is on Free and branch creation is unavailable without a paid plan. Do not create paid compute without a new explicit cost review.
- No test-mode Paystack account credentials or provider dashboard status are accessible from the current project tools.
- Production payment tables are empty, but this is not proof that live Paystack is configured correctly.
- No live payment, production schema write, migration execution or Edge Function deployment was performed during this audit.

**Release decision:** Not approved for paid production launch until the isolated migration/runtime matrix, Paystack dashboard checks, retention behavior and admin authorization gates pass.


## Additional source-level findings requiring remediation before runtime tests

1. **Failed/cancelled provider events are currently ignored.** The webhook processes only `charge.success`; other event types return HTTP 200 without marking the matching pending payment/purchase failed. A cancelled/failed checkout can therefore remain pending. Add safe event handling after signature verification, with exact reference lookup and guarded pending-to-failed transition. Do not downgrade a previously successful payment.
2. **Obsidian retry overwrites the prior reference.** When an existing Obsidian purchase row is marked failed, initialization updates that same row with a new reference. A delayed successful webhook for the previous reference can no longer find its payment row. Preserve immutable attempt references in a separate payment-attempt table, or create a new attempt row while maintaining one successful entitlement per user/skin.
3. **Membership checkout does not reject an existing pending attempt.** Unlike the Obsidian path, membership initialization inserts a new pending payment row for every request. Add a safe policy for pending attempts (reuse a valid authorization attempt or reject until resolved/expired) and enforce it under a per-user lock to avoid accidental duplicate charges.
4. **Account deletion during pending payment is unresolved.** The webhook later retrieves the owner by the user ID stored on the payment. With current ON DELETE CASCADE, deleting the user removes the payment row; after retention is changed to SET NULL, webhook handling must explicitly stop entitlement processing for deleted owners and reconcile any captured charge safely.
5. **No pending-payment expiry/reconciliation worker was found.** Add a scheduled cleanup/reconciliation strategy only after choosing a provider-safe timeout and ensuring Paystack verification is used before marking a payment failed. Do not simply expire pending rows based only on client callback status.

These findings came from source review only; no webhook was sent and no payment state was changed.


## Static validation result

- [x] Deno type-check workflow passed for both candidate Edge Functions in GitHub Actions run `49807752623`.
- [x] Candidate SQL migration applied successfully to a disposable PostgreSQL 17.12 database shaped from the read-only production catalog; CI assertions passed for pending-membership uniqueness, failed-attempt retry, immutable skin attempts, one-pending-skin guard, RPC idempotency, deleted-account `captured_unapplied` handling, and service-role-only grants.
- [ ] Paystack webhook runtime/replay/concurrency scenarios and real provider verification remain unexecuted.


### Final Deno re-check

- [x] GitHub Actions run `49808036572` passed after the final webhook reference-binding change.
- [ ] SQL migration and live Paystack test-mode scenarios remain unexecuted.


## Disposable migration validation — 2026-12-16

- The release-branch candidate migration was applied only to a disposable PostgreSQL 17.12 CI service; production was not modified.
- The fixture mirrors the production `membership_payments` and `profile_skin_purchases` column types, key constraints, and relevant foreign-key behavior captured through read-only catalog queries.
- The RPC was hardened to `SECURITY INVOKER`; only `service_role` receives execute permission and the minimum `SELECT`/`INSERT`/`UPDATE` rights on the entitlement summary table. Public and authenticated roles are denied access to the new attempt ledger and RPC.
- CI verified first-time success, duplicate callback idempotency, one-pending-attempt constraints, failed membership retry, account deletion with a delayed callback, and privilege boundaries.
- This is strong migration-level validation, not a full Supabase clone or Paystack integration test. The migration remains a draft pending full release sequencing and approval.


## Expanded disposable validation — 2026-12-16

- [x] Candidate Group 5 payment migration applied to disposable PostgreSQL 17.12; verified pending-membership uniqueness, failed-attempt retry, immutable skin attempts, idempotent RPC processing, service-role grants and deleted-owner callback handling.
- [x] Candidate account-deletion retention migration applied after simulated moderation prerequisites; verified membership and legacy skin payment history survives with null user IDs.
- [x] Verified late pending membership and legacy skin payments can be recorded as `captured_unapplied` without an entitlement.
- [x] Verified participant deletion anonymizes both report participants, erases free text and retains report category/status/timestamps; reviewer-only deletion clears reviewer data.
- [x] Verified authenticated moderation queue returns `Deleted member` labels for anonymized reports and is not executable by anon.
- [x] Verified Storage inventory owner metadata and path fallback; a path match cannot override metadata naming a different owner.
- [x] Verified migration refuses to add the one-pending-membership index when duplicate pending rows already exist.
- [x] Both Deno checks and all PostgreSQL jobs passed in [GitHub Actions run 49810993362](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49810993362).
- [ ] Provider-side Paystack test-mode callbacks/replays/concurrency and real Supabase Auth/Storage deletion remain untested.


### Account-deletion upload-lock tests — 2026-12-16
- [x] Verify authenticated uploads are allowed before deletion starts.
- [x] Verify a service-role deletion request acquires a unique lock and a concurrent request is rejected.
- [x] Verify avatar uploads and Moment creation are blocked while the deletion lock exists.
- [x] Verify cancelling the failed deletion request releases only that request's lock and restores uploads.
- [x] Storage inventory, upload-lock and payment/report retention SQL assertions all passed in [CI run 49812119570](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49812119570).
- [ ] Run the equivalent end-to-end upload race test against an isolated Supabase Auth + Storage project.
