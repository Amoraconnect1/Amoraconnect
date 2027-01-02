# AmoraConnect — Safe Account Deletion Implementation Plan

**Date:** 2027-01-02  
**Status:** Engineering plan only — not approved for production deployment.  
**Purpose:** Convert the verified account-deletion blockers into a sequenced implementation with explicit safety gates.

## Non-negotiable safety rules

- Never accept a target user ID from the browser. The server derives the target from the verified JWT.
- Never delete an object unless its ownership is positively established. Do not use path-prefix guesses as ownership proof.
- Never delete the Auth user while Storage cleanup is incomplete or payment attempts are unresolved.
- Never allow deletion of one member to erase another member's conversation or moderation evidence.
- Never let a delayed Paystack callback recreate an entitlement after account deletion.
- Never claim payment, moderation or content retention unless the behavior is proven by tests.
- Keep service-role credentials exclusively server-side.
- No production migration, Edge Function deployment or destructive action without explicit release approval.

## Phase 0 — Freeze and baseline

1. Keep PR #18 and PR #19 unmerged until their contents are reviewed.
2. Capture the exact current production schema, foreign keys, triggers, RLS policies, Storage policies, bucket list, and live Edge Function versions as the baseline.
3. Reconcile all proposed changes against production versions of `initialize-paystack-payment` v8, `paystack-webhook` v7 and the current `process_amora_membership_payment` function.
4. Inventory every bucket and every code path that can write to Storage, including avatars, moments and chat media.
5. Record the current production origins for strict CORS; do not copy old preview/localhost allowlists into production.

**Gate:** Baseline is complete and independently reviewable. No writes occur in this phase.

## Phase 1 — Payment attempt ledger and tombstone

1. Design an append-only payment-attempt table covering membership and Obsidian Diamond purchases.
2. Store the immutable provider reference, user linkage (nullable only under a documented anonymization policy), product/purpose, amount, currency, provider status, timestamps and minimal reconciliation metadata.
3. Ensure every checkout attempt gets a unique immutable reference; retries create new attempts rather than overwriting old references.
4. Make webhook processing resolve against the immutable attempt row, not only mutable subscription or skin summary rows.
5. Add a durable account-deletion tombstone/state that the webhook checks atomically before granting entitlements.
6. A verified late success for a deleted account must be recorded as captured-but-unapplied (or another legally reviewed terminal state), never as a new entitlement.
7. Reconcile pending attempts against Paystack's verified transaction state before deletion. Do not infer failure from age or from an ignored event.
8. Correct renewal arithmetic to extend from the later of the existing paid-through timestamp and verified payment timestamp, with idempotency and concurrency protection.
9. Define retention duration, access restrictions, and anonymization fields with legal/privacy review.

**Gate:** Disposable database tests prove payment evidence survives Auth deletion, every attempt remains uniquely traceable, callbacks are idempotent, and late success cannot recreate access. Only then may FK changes be considered.

## Phase 2 — Shared conversations and moderation evidence

1. Map all cross-member relationships and cascade paths.
2. Choose an explicit policy for authored messages: retain with a neutral deleted-member label, redact body while retaining minimal structure, or another privacy-reviewed approach. Do not silently cascade the conversation.
3. Preserve reports and review history required for moderation and appeals; minimize or anonymize personal identifiers according to the retention policy.
4. Ensure deletion of either reporter or reported member does not accidentally erase the report and its review trail.
5. Update RLS policies so surviving members can access only the content they are entitled to see.
6. Review moments, comments, reactions, blocks, matches, notifications and admin audit records for cross-user effects.

**Gate:** Synthetic-user A/B tests prove deleting A does not erase B's shared conversation or moderation evidence and that B cannot gain access to A's private data.

## Phase 3 — Storage inventory and upload serialization

1. Use `owner_id` as the authoritative supported ownership field.
2. If legacy records have null `owner_id`, handle them only through a separately verified, documented mapping. Do not use deprecated `owner` when it conflicts with `owner_id`.
3. Fail closed on ambiguous ownership or incomplete inventory.
4. Enumerate all active buckets and all upload/update paths.
5. Add a database-backed deletion lease and ensure every upload path checks it before writing.
6. Use a lease token/version so an old request cannot renew or release a newer request's lock.
7. Remove files through the Supabase Storage API in bounded batches and verify completion.
8. If any removal fails, stop before Auth deletion and support safe retry/recovery.

**Gate:** Tests cover mixed ownership metadata, null ownership, pagination, batches, concurrent uploads, expired leases and partial failures. No cross-user object can be selected for deletion.

## Phase 4 — Edge Function

Implement only after Phases 1–3 pass their gates.

Required request flow:
1. Validate method, content type, request size and strict CORS origin.
2. Verify the caller with Supabase Auth; derive the UID from the verified user.
3. Require recent reauthentication and typed confirmation.
4. Atomically create/claim the deletion state and block all supported write paths.
5. Reconcile provider attempts and confirm the account is eligible for deletion.
6. Inventory only positively owned Storage objects and remove them via Storage API.
7. Apply the agreed shared-content and moderation anonymization steps.
8. Verify all required cleanup and retained audit state.
9. Delete the Auth user only after all earlier steps succeed.
10. Return success only after Auth deletion succeeds; otherwise return a safe, truthful recoverable error.

The operation must be idempotent. It must never log access tokens, service-role credentials, full payment secrets or unnecessary personal data.

## Phase 5 — UI and user notice

1. Keep Settings > Account management clearly marked as unavailable until the backend is ready.
2. Before activation, publish a plain-language explanation of what is deleted, what is retained, and why.
3. Require the account email and exact typed confirmation phrase.
4. Require fresh sign-in immediately before the destructive action.
5. Provide a clear pending/failure state and safe retry path.
6. Do not describe account pause/deactivation as permanent deletion.

## Phase 6 — Required test and release gates

The test suite must include all 15 areas in the safety review's disposable test matrix, plus:
- payment retry/reference immutability;
- webhook replay and duplicate/concurrent delivery;
- late success after deletion starts and after tombstone completion;
- renewal before expiry and concurrent renewal;
- deletion racing with upload, message, report and payment initialization;
- CORS and request validation;
- actual Storage API behavior, not only mocked SQL;
- Auth deletion success/failure and retry after partial completion.

Run static/type checks, unit tests, mocked Edge Function tests, database tests and isolated Supabase synthetic-user end-to-end tests. A passing SQL-only test is not sufficient.

**Release approval checklist:**
- [ ] Current production baseline reconciled.
- [ ] Payment ledger, tombstone and webhook tests pass.
- [ ] Shared-content and moderation tests pass.
- [ ] Storage ownership and upload-lock tests pass.
- [ ] Edge Function authorization and idempotency tests pass.
- [ ] Isolated Supabase end-to-end tests pass.
- [ ] Security/RLS review completed.
- [ ] User-facing retention notice reviewed.
- [ ] Explicit production release approval received.

## Current status

No implementation is activated by this document. The production app, production database, production Edge Functions, secrets, payments and user data remain unchanged. PR #18 is a draft review artifact; PR #19 contains a UI-only clarification in a separate draft PR. Account deletion remains unavailable until every gate above is satisfied.
