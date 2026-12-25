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


## Superseding product-scope correction — 2026-12-22

The 2026-12-17 product-scope decision supersedes the earlier standalone Obsidian attempt-ledger design. Obsidian Diamond is Premium-included; new standalone KSh 70 skin checkout is disabled. The corrected Group 5 migration draft therefore no longer creates profile_skin_payment_attempts or process_amora_skin_payment(). The corrected webhook no longer reads or writes that proposed ledger. It retains only narrow compatibility handling for an exact reference already present in the legacy profile_skin_purchases table, because historical in-flight references may still need reconciliation. Do not create new standalone skin payment attempts.

The payment migration assertion file was updated to enforce this scope: no standalone skin ledger/RPC, one pending membership payment per user, captured_unapplied audit states, and service-role access for legacy reconciliation. The earlier assertions that required the standalone skin ledger/RPC are obsolete and must not be used.

The latest validation run 50980231072 (run #280) completed the feature/privacy PostgreSQL job and Deno type-check successfully. Its payment PostgreSQL job failed because it checked out the prior assertion file that still required the now-removed standalone skin ledger/RPC. The assertion file was corrected in subsequent commits; those corrections have not yet been validated by a new run. This failure is a stale-test expectation, not evidence that the corrected migration passed.

A separate pending-checkout recovery gap remains: an ambiguous Paystack initialization outcome must never be marked failed solely from an HTTP/network error. A safe reconciliation process must verify the exact reference with Paystack and only release the pending slot after a provider-confirmed terminal failure. A scheduled worker is not currently part of this candidate. Until one is implemented and tested, unresolved attempts require a protected operator recovery path; never clear pending attempts by age alone.
