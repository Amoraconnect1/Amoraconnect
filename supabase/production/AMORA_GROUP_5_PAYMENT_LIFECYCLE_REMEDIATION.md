# AmoraConnect — Paystack Payment Lifecycle Remediation Plan

**Date:** 2026-12-16  
**Scope:** Design and implementation sequence for payment-attempt reliability and account-deletion safety.  
**Status:** Release-branch candidate implementation is complete for the three scoped lifecycle defects. Deno and disposable PostgreSQL CI checks pass. Production schema and Edge Functions remain unchanged.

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


## Release-branch implementation and validation — 2026-12-16

The following candidate changes are present on `production-release-2026-12-16`; they are not deployed to production:

1. The webhook handles `charge.failed` and `charge.success`, verifies the signed event and exact Paystack transaction reference, and prevents a failed callback from downgrading a successful payment.
2. Obsidian Diamond retries create immutable rows in `profile_skin_payment_attempts`; the purchase summary remains the entitlement record. The `process_amora_skin_payment` RPC is idempotent and records deleted-account captures as `captured_unapplied`.
3. Membership checkout rejects an existing pending payment and the migration adds a partial unique index to protect against concurrent duplicate attempts.
4. The candidate migration grants the new ledger to `service_role` only and uses a `SECURITY INVOKER` RPC with explicit minimum service-role permissions on the entitlement summary.

**Validation:** Deno checks and the disposable PostgreSQL 17.12 migration/assertion job passed in [GitHub Actions run 49808857998](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49808857998). Production remains unchanged. Paystack test-mode runtime tests, membership-payment deletion retention, pending-payment reconciliation, and final deployment sequencing remain open.


## Account-deletion payment integration — 2026-12-16

- Membership and legacy skin payment audit rows are staged to survive Auth deletion with a null user link; their provider references, plan/skin, amount, currency, status and timestamps remain.
- New Obsidian payment attempts already use `ON DELETE SET NULL`; late verified callbacks become `captured_unapplied` without granting an entitlement.
- Membership and legacy skin late-success callbacks now follow the same no-entitlement rule. The Group 5 migration expands only the required status checks.
- Deno checks and all disposable PostgreSQL payment, account-retention, moderation-queue, Storage inventory and duplicate-pending preflight tests passed in [CI run 49810993362](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49810993362).
- Production remains unchanged. Paystack provider runtime/replay tests and production deployment remain open. Account deletion additionally waits for the missing production admin authorization/moderation foundation and an isolated Supabase Auth/Storage end-to-end test.


## Product scope correction — 2026-12-17

The earlier candidate supported a standalone KSh 70 `obsidian-diamond` skin checkout. This is now disabled to preserve the original membership-tier skin model: Obsidian Diamond is treated as Premium-included, and the membership initializer rejects any standalone skin product request. The release client no longer calls `beginSkinCheckout` or queries paid ownership to unlock the skin; it applies the normal Premium entitlement check. The webhook retains legacy skin-payment reconciliation code only for already-created/in-flight historical references. No new standalone paid-skin checkout should be exposed. This aligns with the prior product decision to pause add-on skin purchases.


## Premium-only Obsidian enforcement correction — 2026-12-27

A second-pass review found that the earlier immutable standalone-skin attempt ledger and processor contradicted the final product decision. The initializer already rejects new standalone skin checkout, but the webhook and migration still allowed a KSh 70 attempt to create a skin entitlement.

The corrected candidate now:
- removes the new `profile_skin_payment_attempts` table and `process_amora_skin_payment` RPC entirely;
- removes the webhook's new-attempt lookup/processing and failed-attempt updates;
- keeps only the legacy `profile_skin_purchases` callback path so references created before the cutover can still be reconciled, including deleted-account captures as `captured_unapplied`;
- preserves historical successful skin purchase rows without creating new standalone purchase paths;
- adds CI source guards and disposable PostgreSQL assertions proving the standalone attempt table/processor are absent and historical successful skin records remain unchanged.

The live production initializer remains active until an approved coordinated deployment. This candidate correction is not deployed. Production remains unchanged.
