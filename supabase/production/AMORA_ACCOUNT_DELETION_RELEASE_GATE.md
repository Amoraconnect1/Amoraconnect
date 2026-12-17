# AmoraConnect — Account Deletion Release Gate

**Status:** Candidate implementation and disposable PostgreSQL assertions are staged on `production-release-2026-12-16`. Not deployed. No production DDL or Auth deletion has been executed.

## Confirmed production baseline (read-only catalog checks, 2026-12-16)

- `membership_payments.user_id` currently references `auth.users(id)` with `ON DELETE CASCADE`.
- `profile_skin_purchases.user_id` currently references `auth.users(id)` with `ON DELETE CASCADE`.
- Both participant references in `member_reports` currently cascade on Auth deletion.
- The production `member_reports` table does not yet have `review_note` or `reviewed_by`.
- Production currently has no `public.is_amora_admin()` or `public.admin_list_member_reports()`; therefore report anonymization is deliberately blocked by migration preflight until the trusted moderation/admin foundation is installed.
- Other inspected user-linked public foreign keys are cascading or `ON DELETE SET NULL`; `amora_global_settings.updated_by` is already `SET NULL`.
- Current production Storage buckets are `avatars` (public) and `moments` (private). The read-only object inventory showed 8 avatar objects and 1 Moment object; all currently have owner metadata.

## Candidate behavior

1. The `delete-account` Edge Function verifies the caller's JWT with Auth, requires a recent authentication event (10-minute window), and requires the signed-in email plus the exact phrase `DELETE MY AMORA ACCOUNT`.
2. It enumerates owned Storage objects through a service-role-only RPC, deletes files through the Storage API in batches, and only then hard-deletes the Auth user. Any failure returns an error rather than claiming deletion succeeded.
3. The payment-retention draft changes membership and legacy skin purchase foreign keys to `ON DELETE SET NULL`, retaining provider reference, plan/skin, amount, currency, status and timestamps without a direct account link.
4. A verified late Paystack success for a deleted account is recorded as `captured_unapplied`; it must not create a membership or skin entitlement.
5. The report-retention trigger anonymizes both participants and erases free-text details/moderator notes when either participant deletes their account. Reviewer-only deletion clears reviewer linkage and reviewer-authored notes while preserving the report participants.
6. The moderation queue RPC labels anonymized participants as `Deleted member`, without restoring or exposing their identity.

## Required deployment order

1. Install and validate the shared member-report moderation foundation, including `review_note`, `reviewed_by`, and the reviewed admin authorization contract. Do not invent an admin allowlist to bypass this dependency.
2. Apply the Group 5 payment-attempt safeguards migration, including `captured_unapplied` statuses.
3. Apply the account-deletion payment/report-retention draft only after all preflight checks pass.
4. Apply the Storage inventory RPC draft.
5. Deploy `delete-account` with JWT verification enabled and server-only service-role secrets configured. Never place the service-role key in browser code.
6. Integrate the account-deletion UI only after the backend is deployed and verified.
7. Test with a dedicated disposable account in an isolated Supabase project: profile data, both Storage buckets, successful and pending membership payments, successful and pending skin purchases, reports where the user is reporter/reported/reviewer, stale auth, wrong confirmation, storage failure, and Auth deletion failure.
8. Verify the moderation queue still displays anonymized reports correctly and that no deleted identity can be recovered from retained fields.

## Current blockers / limits

- The production admin authorization/report moderation foundation is absent, so the account-deletion payment/report-retention migration preflight must fail on current production. This is intentional fail-closed behavior.
- The account-deletion UI is not yet integrated into `app.js` / `index.html`.
- Disposable PostgreSQL CI does not emulate Supabase Auth or Storage APIs. A disposable Supabase project is still required for end-to-end deletion tests.
- OAuth/provider reauthentication behavior, email-confirmation edge cases, and the exact deployed origin must be checked before enabling the UI.
- Storage inventory pagination and Storage API batch cleanup are implemented in the candidate, but large-volume end-to-end testing remains open.
- No production Edge Function deployment, production migration, member deletion, Storage deletion, Paystack transaction, or secret access has been performed.

## CI coverage

The release workflow applies the candidate payment migration, account-deletion retention migration and Storage inventory migration to disposable PostgreSQL, then asserts payment retention, report anonymization, moderator queue labels, service-role-only Storage inventory, and ownership/path fallback behavior. The duplicate-pending membership preflight is also tested on a separate disposable database.


## Upload race protection — 2026-12-16

- The Storage migration now creates a private `account_deletion_locks` table and service-role-only begin/cancel RPCs bound to a unique request ID.
- Avatar uploads, avatar updates and Moment media uploads call a security-definer gate that acquires a transaction advisory lock shared with account deletion. This serializes deletion against in-flight uploads and blocks new uploads while deletion is active.
- Moment row creation is blocked during the same window. If cleanup fails, the Edge Function cancels only its own request-scoped lock; a concurrent deletion cannot clear another request's lock.
- CI verifies uploads work before the lock, a second deletion attempt is rejected, avatar/Moment uploads fail while locked, and uploads resume after safe cancellation.
- The complete disposable migration/assertion suite passed in [GitHub Actions run 49812119570](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49812119570). The final JSON-body validation change also passed Deno and PostgreSQL CI.


## Exact prerequisite artifacts

- Shared profile foundation: must add the production-compatible `profiles.is_verified` contract required by the identity-verification draft.
- `supabase/production/drafts/20261216_identity_verification_private_storage_admin_DRAFT.sql`: creates the owner-only `amora_admins` registry and `is_amora_admin()` helper, plus verification foundations. It deliberately contains no owner UUID.
- `supabase/production/AMORA_PRODUCTION_ADMIN_BOOTSTRAP_RUNBOOK.md`: after the admin table exists, verify the intended production Auth user UUID out-of-band and have the owner explicitly confirm before provisioning the first admin row.
- `supabase/production/drafts/20261216_safety_moderation_blocking_DRAFT.sql`: adds moderation review fields and admin report RPCs; account-retention preflight requires these fields and the admin report-list function.
- `supabase/production/drafts/20261216_group_5_payment_attempt_safeguards_DRAFT.sql`: creates immutable skin attempts and the no-entitlement late-callback states.
- `supabase/production/drafts/20261216_account_deletion_payment_retention_DRAFT.sql`: retains payment records and anonymizes report evidence after the prerequisites above exist.
- `supabase/production/drafts/20261216_storage_account_deletion_inventory_DRAFT.sql`: creates the service-role inventory, request-scoped deletion lock and upload-policy gates.

Do not seed an admin UUID from development or guess the owner account. The manual bootstrap step must be performed only after the owner account is verified in the production Auth user list.


## Lease recovery and production-origin corrections — 2026-12-17

- Added a 30-minute request-scoped lease to `account_deletion_locks`.
- Added service-role-only `amora_renew_account_deletion(user_id, request_id)`; the Edge Function renews before each inventory page and each Storage removal batch.
- `amora_begin_account_deletion` can reclaim an expired lock but cannot replace an unexpired lock owned by another request.
- The member upload gate removes an expired lock while holding the same per-user advisory lock, so uploads recover after a crashed Edge Function instead of remaining blocked forever.
- Renewal requires the same user/request ID and an unexpired lease; an old worker cannot renew or cancel a newer request's lock.
- Added the production Vercel origin `https://amoraconnect.vercel.app` to the Edge Function CORS allowlist. Previously, only the GitHub Pages and preview origins were allowed, which could block browser preflight from the production Vercel domain.

These changes are branch-only and require final disposable Supabase Auth/Storage tests. No production function was deployed.
