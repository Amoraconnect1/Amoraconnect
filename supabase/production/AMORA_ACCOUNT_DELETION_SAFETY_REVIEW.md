# AmoraConnect — Account Deletion Safety Review

**Date:** 2027-01-02  
**Status:** Read-only production inspection completed; implementation and deployment remain blocked.  
**Scope:** Safe self-service deletion of the authenticated member's own Amora account.

## Verified production findings

The production Supabase project was inspected read-only. No production schema, data, Auth user, Storage object, Edge Function, or secret was changed.

1. Production does not currently have an active `delete-account` Edge Function.
2. The older development project has an active `delete-account` function (version 9). Its source requires the RPC `amora_list_owned_storage_objects(p_user_id)`, then removes listed objects and calls Auth Admin `deleteUser`.
3. The required Storage RPC was not found in the production database. Therefore the development function cannot safely be copied/deployed as-is.
4. Production Storage has 9 objects: 8 in `avatars`, 1 in `moments`. All 9 have a non-null `owner_id`, and in this current sample the owner matches the first folder segment of the object path. No object was removed.
5. Supabase's current Storage documentation identifies `owner_id` as the supported ownership field and `owner` as deprecated. The deletion inventory should use `owner_id`, not infer ownership from path names. See [Supabase Storage ownership](https://supabase.com/docs/guides/storage/security/ownership).
6. `public.membership_payments.user_id` is NOT NULL and its foreign key to `auth.users(id)` uses `ON DELETE CASCADE`. Deleting a user would delete linked payment rows.
7. Production `membership_payments` currently contains 0 rows. This does not remove the need to fix the retention design before launch.
8. Multiple member-related tables cascade on user deletion, including profiles, private user details, subscriptions, profile likes, matches, notifications, messages (sender), moments, reports and skin purchases. The full cross-user impact must be reviewed before relying on cascades.
9. Production has no matching function named `amora_list_owned_storage_objects` or `delete-account` in the database function catalog.
10. Existing Storage RLS policies use path-folder ownership checks for avatars and moments, while Supabase's current ownership guidance uses `owner_id`. Any new deletion service must be designed around verified `owner_id` and tested against the actual policies and upload flows; do not assume the folder and owner remain equivalent for all historical/future uploads.
11. Existing `member_reports` policies allow a reporter to view their own submitted reports. Existing `messages` read policy depends on the match and conversation still existing. Deletion behavior must be designed with these visibility and shared-record effects in mind.
12. The production security advisor currently reports two RLS-enabled tables without policies (`amora_admins`, `member_report_reviews`), nine SECURITY DEFINER functions executable by authenticated users, and leaked-password protection disabled. These are separate security review items; none was changed as part of this task.

## Required design decisions before implementation

### Storage ownership
- Inventory objects using the supported Storage `owner_id` field and confirm ownership semantics against actual upload paths and RLS policies.
- The inventory must return only objects owned by the authenticated target user, across the intended buckets.
- Fail closed if the ownership query cannot complete; do not delete the Auth user while owned objects may remain.
- The privileged inventory/deletion path must not be callable by anon or arbitrary authenticated users for another member's UUID.
- Remove only objects positively proven to belong to the deleting member. Do not infer ownership from a filename prefix alone.
- Delete objects through the Storage API, not direct SQL against `storage.objects`; Supabase warns that direct SQL deletion can leave underlying files behind. See [Supabase Storage schema](https://supabase.com/docs/guides/storage/schema/design).

### Payment and purchase retention
- Coordinate with the existing Group 5 payment lifecycle remediation plan.
- Do not simply change the payment FK to SET NULL without a complete late-webhook and pending-payment design.
- Preserve the necessary financial fields and immutable provider references for the applicable retention period; anonymize personal links only after pending provider attempts are safely reconciled/detached.
- Apply equivalent review to `profile_skin_purchases`.
- A late successful provider callback must not recreate membership or skin entitlements for a deleted account.

### Messages, reports and shared content
- Review all cross-user records and their foreign keys, including conversations/messages, member reports and report reviews.
- Deletion must not silently erase another member's evidence or shared conversation history where retention is required.
- Define whether content is deleted, anonymized, or tombstoned; make the user-facing privacy notice consistent with the actual behavior.
- Preserve moderation/audit evidence only where necessary, with access restricted and identifying data minimized.

### Edge Function requirements
- Require a valid JWT and independently verify the caller using Supabase Auth.
- Derive the target UID only from the verified caller; never accept an arbitrary target UID from request JSON.
- Require recent reauthentication, explicit typed confirmation, and a clear explanation of irreversible effects.
- Keep service-role credentials server-side only.
- Use strict CORS allowlisting and safe error messages.
- Make the operation idempotent and fail closed on incomplete Storage cleanup or unresolved payment state.
- Account deletion must not be advertised as complete until the Auth deletion call succeeds.

### UI requirements
- Add a clearly labelled permanent-delete action under Settings > Account management.
- Explain what data is removed and what financial/moderation records may be retained.
- Require typed phrase and account email confirmation; require fresh sign-in before the destructive request.
- Never expose an admin key or service-role credential in browser code.

## Validation plan

1. Complete read-only review of all affected production schemas, RLS policies, storage policies, triggers and current payment webhook logic.
2. Implement database prerequisites and Edge Function in a separate branch only after the data-retention model is settled.
3. Run static/type checks and unit tests for authorization, CORS, confirmation, Storage ownership, partial failures and idempotency.
4. Test with disposable accounts and synthetic data in an isolated production-shaped environment. The current Supabase Free setup has no production branch/staging environment; do not substitute live members for test users.
5. Test deletion before, during and after pending/failed/successful payment attempts, plus users with messages, reports and Storage uploads.
6. Review Supabase security advisors and verify no cross-account deletion is possible.
7. Obtain explicit release approval before production migration or Edge Function deployment.

## Current release decision

**Not ready for production deployment.** The existing development Edge Function depends on a missing production RPC, and the financial-retention and cross-user data rules are not yet fully implemented or tested. No production change has been made.


## Follow-up read-only audit — 2027-01-02

A second inspection was completed after the initial review. It did not change production.

### Current live payment functions (newly verified)

The active production Edge Function versions are now:
- `initialize-paystack-payment`: **version 8**
- `paystack-webhook`: **version 7**

This supersedes the older version numbers recorded in the Group 5 design baseline. The current live source was retrieved read-only and confirms that Group 5 issues still require correction:

- The webhook processes only `charge.success`; other signed events are acknowledged as ignored, so failed/abandoned attempts are not reconciled.
- Obsidian Diamond retries update the same `profile_skin_purchases` row with a new reference, overwriting the previous reference. There is no immutable per-attempt ledger in the current production source.
- Membership initialization inserts a new pending `membership_payments` row for each request without a server-side single-pending-attempt guard.
- The webhook verifies successful transactions with Paystack, but resolves them only through the current mutable membership/skin rows. There is no durable deleted-account tombstone or late-success handling for a deleted account.
- The live webhook's membership success path calls `process_amora_membership_payment`; that function is SECURITY DEFINER and its current ACL is limited to postgres and service_role. It is therefore not directly executable by anon/authenticated, but its body and full transition behavior still require review.

### Exact cross-table deletion effects

A fresh production FK inspection confirmed the following cascade paths:
- Deleting an Auth user cascades their profile, private details, subscription, membership payment rows, skin selections and purchases, moments, likes/comments, profile likes/passes, matches, notifications, messages authored by that user, reports where they are reporter or reported user, blocks, and admin membership.
- Deleting a match cascades its conversation; deleting a conversation cascades all messages in it. Thus deleting one member can erase the other matched member's shared conversation history.
- Deleting a member report cascades its review history. Deleting either the reporter or reported member currently cascades the report itself, potentially removing moderation evidence.
- `membership_payments.user_id` is currently NOT NULL and ON DELETE CASCADE. `profile_skin_purchases.user_id` also cascades. The Group 5 retention design is therefore not implemented in production.

The live RLS inspection also confirmed that messages are readable only through a still-existing match/conversation and that reports are readable by their reporter. A safe deletion design must preserve or deliberately anonymize shared content and moderation history, and then revise access policies to match.

### Payment source and migration status

The Group 5 remediation document and SQL draft are design candidates only. No production migration was applied during this review. Current live versions 8/7 differ from the historical source versions referenced by the original Group 5 baseline, so the candidate patch must be reconciled against the exact current production source before it can be considered deployable.

### Decision

Account deletion remains **blocked from implementation/deployment** until the payment attempt ledger and tombstone behavior are implemented and tested, shared messages/reports have a defined retention model, and a safe isolated test environment is available. The Settings account-management UI remains a placeholder; no working delete action is being advertised or exposed.


### Isolated test environment check

The Supabase project list currently reports the older development project `lirnvuitsjiwpumaugev` as **INACTIVE**. Its database schema could not be inspected because the database endpoint returned an accessibility error. The project control plane still lists the development `delete-account` Edge Function, but that does not establish that its database dependencies work or that the project is a usable test environment. No attempt was made to restore/reactivate it, and no test account was created. The active production project remains untouched.


### Review of the pre-existing deletion candidate — 2027-01-02

The older development branch `amora/remaining-work-2026-12-16` contains a candidate `supabase/functions/delete-account/index.ts` and a draft Storage inventory/upload-lock migration. These are useful starting points, not production-ready components.

Static source review found the following blockers:

1. **Payment-retention claim is not implemented by the deletion candidate itself.** The function calls `auth.admin.deleteUser(user.id, false)`, then reports that payment audit records were retained without an account link. In the production schema inspected above, payment rows have cascading Auth-user foreign keys. The companion Storage draft does not alter those payment constraints or create a tombstone/immutable payment-attempt ledger. Therefore the success response is not currently justified; deletion can erase the very payment history the response claims to retain.
2. **Storage ownership predicate can over-match.** The draft inventory accepts `owner_id = target` OR deprecated `owner = target`. If metadata is inconsistent (owner_id identifies another user while legacy owner identifies the target), this can include another user's object. Current Supabase ownership guidance treats `owner_id` as authoritative and `owner` as deprecated. The legacy fallback must be limited to rows with no current owner_id and explicitly tested.
3. **Path-prefix fallback is not a safe ownership authority.** For objects with both owner fields null, the draft infers ownership from bucket path conventions. That is not proof of ownership and risks deleting a different user's object if paths are malformed or legacy data is shared. Missing ownership metadata should fail closed or be handled through a separately verified mapping.
4. **Upload lock coverage is incomplete.** The draft gates avatar and Moment uploads/updates and Moment row insertion. It does not demonstrate equivalent serialization for every bucket and upload path, notably chat media. A member could upload new content while the function is inventorying/removing objects unless all relevant write paths participate in the same lock.
5. **No dedicated account-deletion automated test file was found in PR #1's changed-file list.** The broader disposable payment/Storage suite is useful, but it is not evidence that this function's auth-time, email/phrase confirmation, cross-account inventory isolation, partial Storage failure, lock lease recovery, payment retention, shared-message preservation and idempotency behavior have been tested together.
6. **The candidate branch is heavily diverged and draft-only.** PR #1 is marked draft and non-mergeable, with a warning in its own discussion that it requires clean integration against live main. It must not be merged or deployed as a unit.

### Next implementation boundary

Do not copy the old candidate directly into the live branch. First reconcile payment retention with the current production webhook and FK schema; then replace the Storage ownership query with a fail-closed owner_id-first design; enumerate every active bucket/write policy and lock path; and add a dedicated disposable account-deletion test suite. The function's final success message must only state retention behavior that has been verified by database tests.


### Required dedicated disposable test matrix

Before any account-deletion code can be considered validated, the CI suite must exercise at least these cases with synthetic users A and B:

| Area | Required assertion |
|---|---|
| Authentication | Missing, expired, malformed and wrong-user JWTs are rejected; no deletion occurs. |
| Reauthentication | Missing, stale and future `auth_time` values are rejected. |
| Confirmation | Wrong phrase, wrong email and malformed body are rejected without starting the upload lock. |
| Authorization | A caller cannot supply or delete a target UID other than the verified caller. |
| Storage owner isolation | User A's inventory includes only A-owned objects; B-owned objects are excluded even with deliberately inconsistent legacy metadata. |
| Missing ownership metadata | Null owner metadata does not cause path-prefix guessing to delete another user's object. |
| Pagination/batching | More than 500 owned objects and more than 100 objects per bucket are completely processed without duplicates or omissions. |
| Partial failure | Inventory or Storage API failure stops before Auth deletion; the account remains active and lock release/recovery is verified. |
| Upload serialization | Avatar, Moment, chat-media and every other active upload path reject writes while the deletion lease is held. |
| Lease recovery | Expired lease can be reclaimed; an older request cannot renew or cancel a newer request's lock. |
| Payment retention | Pending, failed, successful and late-success provider attempts remain in the immutable ledger/tombstone; deleting the Auth user does not cascade financial evidence. |
| Entitlement safety | A late successful callback after deletion cannot recreate membership or skin entitlements. |
| Shared content | Deleting A does not erase B's conversation history or moderation evidence; defined anonymization/tombstone rules are enforced. |
| Idempotency | Retry after partial failure is safe; repeated completed request does not delete unrelated data or report success prematurely. |
| Final response | Success is returned only after all required cleanup and Auth deletion succeed; retention wording matches tested database state. |

A passing disposable PostgreSQL test alone is insufficient for Storage/Auth integration. The final suite also needs mocked Edge Function tests for request/response behavior and an isolated Supabase project or equivalent environment for a real synthetic-user end-to-end run.


### Current production payment RPC review — 2027-01-02

The live `process_amora_membership_payment` function was inspected directly from the production catalog (read-only). Its current behavior confirms another material mismatch with the Group 5 draft:

- It locks the payment row by reference, rejects non-pending states, checks the stored KES amount against the plan, and updates the payment and subscription in one database transaction. These are useful safeguards.
- When an active subscription is found, it sets `current_period_start = paid_at` and `current_period_end = paid_at + 30 days`. It does **not** extend from the existing paid-through date. An early renewal therefore resets the period and can discard remaining paid time.
- The function checks an active subscription using `current_period_end > paid_at`, but then resets the period from `paid_at`; this is not the renewal rule described in the older un-applied Group 5 draft.
- It inserts a new subscription when no qualifying active row is found. The production function body does not itself check a deleted-account tombstone, and current payment FKs still cascade on Auth deletion.

The current live schema inventory reconfirmed `membership_payments` fields (one mutable row per checkout reference) and `profile_skin_purchases` (one mutable summary row per user/skin). Neither table provides a separate immutable per-attempt ledger. `membership_payments.user_id` is required and cascades on Auth deletion; `profile_skin_purchases.user_id` also cascades.

### Reconciliation decision

The older Group 5 candidate SQL/function patch is **not compatible evidence for the current live deployment**: its baseline referred to older function versions and its proposed behavior has not been applied or tested. The current production versions 8/7 and current RPC body must be treated as the authoritative baseline.

A safe future design must be additive and coordinated with deletion:
1. Create an immutable row for every Paystack attempt, including membership and Obsidian Diamond, with a unique immutable provider reference and minimal financial fields.
2. Keep mutable subscription/skin rows as entitlement summaries only; never use them as the sole lookup for delayed callbacks.
3. Add a durable deletion/tombstone record and an atomic, guarded transition path so verified late payments can be retained as captured-but-unapplied without recreating access.
4. Reconcile pending attempts with Paystack before allowing retry or account deletion. Never mark an attempt failed merely because it is old or because a non-success event arrived; verify terminal provider state first.
5. Change Auth-user FK behavior only after the attempt ledger, anonymization policy, tombstone, webhook and reconciliation logic are tested together. Do not make a standalone `ON DELETE SET NULL` change.
6. Correct renewal processing to extend from the later of the existing paid-through timestamp and verified payment timestamp, while preserving idempotency and preventing duplicate concurrent subscriptions.
7. Build a production-shaped disposable environment and test concurrency, delayed success, late failure after success, retry references, deletion races, renewal boundaries, and shared-data preservation before any production migration or function deployment.

**No production writes or deployments were performed.** PR #18 remains a review/documentation branch; it is not a production change.
