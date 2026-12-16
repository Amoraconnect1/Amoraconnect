# AmoraConnect — Paystack Payment Lifecycle Remediation Plan

**Date:** 2026-12-16  
**Scope:** Design and implementation sequence for payment-attempt reliability and account-deletion safety.  
**Status:** Remediation candidate committed to the release branch; SQL remains a draft. No database schema or production Edge Function has been changed.

## Current active source baseline

- `initialize-paystack-payment`: active production version 5; source snapshot at `supabase/functions/initialize-paystack-payment/index.ts`.
- `paystack-webhook`: active production version 4; source snapshot at `supabase/functions/paystack-webhook/index.ts`.
- Both snapshots are copied from production for review. They have not been deployed from this repository.

## Confirmed lifecycle defects

1. Webhook acknowledges every event other than `charge.success` without reconciling its payment record. A failed or abandoned checkout can therefore remain pending.
2. An Obsidian Diamond retry updates the existing purchase row with a new reference. The previous reference is lost, so a delayed successful callback for the earlier attempt can no longer resolve to its attempt row.
3. Membership initialization inserts a new pending payment on every request; there is no single-pending-attempt guard per member/product.
4. No scheduled or on-demand pending-payment reconciliation worker was found.
5. Account deletion can cascade payment rows, while the agreed retention requirement is to retain financial audit history with the account link anonymized. A callback arriving after deletion must never recreate paid access for a deleted account.

## Required target behavior

### A. Immutable provider attempts

Introduce a dedicated payment-attempt ledger (or an equivalently immutable per-attempt structure) with:
- one row per provider checkout attempt;
- unique, immutable Paystack reference;
- nullable member link with `ON DELETE SET NULL` after retention/anonymization rules are approved;
- purchase kind (membership or one-time skin), product/plan, amount in KES, provider, status and timestamps;
- no card details, bank credentials, Paystack secret, or unnecessary customer data.

Keep entitlement records separate from attempt history. Never overwrite a prior reference when retrying. A retry creates a new attempt and retains the prior attempt for reconciliation and audit.

### B. Duplicate checkout protection

Before creating a new membership attempt:
- inspect the member's pending attempt for the same membership purchase;
- reconcile it with Paystack before deciding it is stale;
- return the existing checkout state or a clear conflict while it remains genuinely pending;
- permit a new attempt only after the previous one is confirmed failed/abandoned or safely resolved.

Use a database uniqueness/locking strategy to prevent concurrent requests from creating two active attempts. A client-side disabled button is not sufficient.

### C. Webhook event handling

For every event:
1. Verify the HMAC-SHA512 signature against the exact raw request body.
2. Resolve the immutable attempt by exact provider reference.
3. Verify the transaction directly with Paystack; do not trust event payload status/amount alone.
4. Apply a guarded state transition in a database transaction.
5. Never downgrade a successful payment or entitlement because a late failure event arrives.
6. For a confirmed successful charge, verify amount, currency, reference, expected purchase type, and customer identity before applying an entitlement.
7. If the account was deleted or disabled before the success callback, record the captured payment for manual/refund handling but do not grant membership or a skin to a deleted account.

Failed/abandoned events should only mark a still-pending attempt failed after Paystack verification confirms the terminal state. A transient or inconclusive provider response must leave the attempt pending for later reconciliation.

### D. Pending-payment reconciliation

Add a protected scheduled worker or controlled admin-triggered job that:
- selects pending attempts older than a conservative threshold;
- verifies each exact reference with Paystack;
- marks only provider-confirmed terminal failures as failed;
- processes provider-confirmed success through the same idempotent entitlement path as the webhook;
- leaves unknown/temporary provider states pending and records retry/error metadata;
- is idempotent and rate-limited.

Do not expire pending attempts based only on local age. A delayed provider success must remain recoverable.

### E. Account deletion and financial retention

Coordinate with Group 3 before changing delete-account behavior:
- prevent account deletion from cascading away payment attempt and successful payment history;
- preserve amount, currency, provider, reference, final status, and paid timestamp for the legally required retention period;
- anonymize the member link (set nullable `user_id` to NULL) after any pending attempt has been reconciled or safely detached;
- ensure a late successful callback for a deleted account is recorded but cannot recreate an auth user, subscription, skin entitlement, or other access;
- retain a separate deletion/tombstone signal or equivalent durable state long enough for callbacks and reconciliation to enforce this rule;
- apply the same retention analysis to one-time skin purchases.

The non-refundable membership policy does not remove the need to reconcile captured payments or retain accurate financial records. Refund/chargeback handling must follow applicable law and provider requirements.

## Implementation order

1. Inspect exact production table definitions, constraints, indexes, RLS policies, RPC signatures, and Group 3 account-deletion implementation.
2. Agree the deleted-account/pending-charge behavior with Group 3.
3. Design additive migration for immutable attempts, safe foreign keys, uniqueness/locking, and RPC transitions.
4. Update initializer to create immutable attempts and prevent duplicate live checkouts.
5. Update webhook to reconcile all supported events and use a single idempotent processing path.
6. Add reconciliation worker only after provider rate limits, scheduling capability, retry policy, and observability are verified.
7. Add tests for concurrent checkout, delayed success, late failure after success, duplicate webhook, retry with old/new references, deleted account, provider timeout, and mismatched amount/currency/email.
8. Run tests against an isolated production-shaped database and Paystack test mode.
9. Only after sign-off, plan a controlled deployment with rollback steps.

## Release gates

- No schema migration until it passes isolated production-shaped tests.
- No production Edge Function deployment until source review, compile/type-check, webhook integration tests, and explicit release approval.
- Never read, print, commit, or request secret values. Verify required secret presence by safe name/status metadata only.
- Do not use a development schema as a substitute for the current production schema.
- Group 5 remains incomplete and is not approved for paid production launch.


## Candidate implementation committed — 2026-12-16

The release branch now contains candidate changes for the three requested defects:

- `supabase/functions/paystack-webhook/index.ts`: verifies the exact Paystack transaction before processing failure; marks only a matching still-pending attempt failed; keeps successful rows unchanged; leaves inconclusive provider states pending and returns a retryable response.
- `supabase/functions/initialize-paystack-payment/index.ts`: rejects an existing pending membership checkout and handles unique-index conflicts as HTTP 409; uses a separate immutable Obsidian attempt row per reference and never overwrites an earlier attempt record.
- `supabase/production/drafts/20261216_group_5_payment_attempt_safeguards_DRAFT.sql`: adds a unique one-pending-membership-per-user index, immutable Obsidian attempt ledger, one-pending-skin-attempt index, and service-role-only idempotent skin-payment RPC.

The single `profile_skin_purchases` row remains the entitlement summary. Its current reference may be updated to the latest attempt for compatibility, but the immutable attempt ledger retains every provider reference. A delayed callback resolves against that ledger, not the mutable summary reference.

### Required tests before deployment

- A valid signed `charge.failed` with Paystack verification status `failed` marks only a pending attempt failed.
- Invalid signatures, verification API errors, and provider status `pending` do not mutate payment state.
- A late failed event cannot downgrade a successful membership or skin purchase.
- A failed Obsidian retry creates a new reference while the previous attempt row remains unchanged; callbacks for either reference resolve to the correct attempt.
- Two simultaneous Obsidian initialization requests produce at most one pending attempt.
- Two simultaneous membership initialization requests, including requests for different plans, produce at most one pending payment per user.
- A new checkout is allowed after the previous attempt is confirmed terminally failed.
- A deleted-account Obsidian callback is retained as `captured_unapplied` and cannot grant a skin.

**Validation boundary:** source review and production-schema compatibility review only. The SQL draft has not been executed, and these functions have not been compiled or run in Deno/Paystack test mode. Do not deploy until an isolated production-shaped database and provider test suite pass.
