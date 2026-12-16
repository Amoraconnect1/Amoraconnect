# AmoraConnect — Group 5 Payment and Membership Test Plan

**Status:** Test plan prepared; runtime execution blocked until an isolated production-shaped database and Paystack test-mode credentials/dashboard access are available.  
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
| I-10 | Paystack initialize non-success / malformed response | HTTP 502 and pending row marked failed |
| I-11 | Missing Paystack secret | HTTP 503; no provider call |
| I-12 | Unexpected Origin | HTTP 403; pending attempt marked failed |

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


## Added tests for the three lifecycle remediations

### Failed and cancelled provider events
- Valid signed `charge.failed` plus provider-verified `failed` marks the exact pending membership/skin attempt failed.
- A signature mismatch is rejected and changes no row.
- A Paystack verification timeout/error returns retryable failure and changes no row.
- A provider status still marked pending is not locally expired or marked failed.
- A late failure event after a successful payment does not downgrade the successful row or entitlement.
- Unknown Paystack event types are acknowledged without payment-state mutation.

### Obsidian immutable retry attempts
- First checkout creates an immutable attempt with reference A.
- After provider-confirmed failure, retry creates a separate immutable attempt with reference B.
- Reference A remains queryable and is never overwritten by B.
- A delayed success callback for A resolves to A's attempt; the one-time entitlement is granted at most once.
- Two concurrent checkout requests create no more than one pending attempt for the same user/skin.
- A callback for a deleted account is retained as `captured_unapplied` and does not create an entitlement.

### Membership duplicate checkout protection
- A second checkout while a membership attempt is pending returns HTTP 409.
- A different plan cannot start while another plan is pending for the same user.
- Concurrent requests are serialized by the unique partial index: at most one pending membership payment per user.
- A new attempt is permitted after the previous attempt has been confirmed failed.
- A failed webhook cannot change a successful payment.

These are test cases added to the plan, not executed test results.
