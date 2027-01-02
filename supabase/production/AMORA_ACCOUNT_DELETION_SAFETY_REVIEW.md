# AmoraConnect — Account Deletion Safety Review

**Date:** 2027-01-02  
**Status:** Read-only production inspection completed; implementation and deployment remain blocked.  
**Scope:** Safe self-service deletion of the authenticated member's own Amora account.

## Verified production findings

The production Supabase project was inspected read-only. No production schema, data, Auth user, Storage object, Edge Function, or secret was changed.

1. Production does not currently have an active `delete-account` Edge Function.
2. The older development project has an active `delete-account` function (version 9). Its source requires the RPC `amora_list_owned_storage_objects(p_user_id)`, then removes listed objects and calls Auth Admin `deleteUser`.
3. The required Storage RPC was not found in the production database. Therefore the development function cannot safely be copied/deployed as-is.
4. Production Storage has 9 objects. Both `owner_id` and the legacy `owner` fields are populated on all 9. No object was removed.
5. `public.membership_payments.user_id` is NOT NULL and its foreign key to `auth.users(id)` uses `ON DELETE CASCADE`. Deleting a user would delete linked payment rows.
6. Production `membership_payments` currently contains 0 rows. This does not remove the need to fix the retention design before launch.
7. Multiple member-related tables cascade on user deletion, including profiles, private user details, subscriptions, profile likes, matches, notifications, messages (sender), moments, reports and skin purchases. The full cross-user impact must be reviewed before relying on cascades.
8. Production has no matching function named `amora_list_owned_storage_objects` or `delete-account` in the database function catalog.

## Required design decisions before implementation

### Storage ownership
- Inventory objects using the supported Storage ownership fields and confirm the ownership semantics against actual upload paths and RLS policies.
- The inventory must return only objects owned by the authenticated target user, across the intended buckets.
- Fail closed if the ownership query cannot complete; do not delete the Auth user while owned objects may remain.
- The privileged inventory/deletion path must not be callable by anon or arbitrary authenticated users for another member's UUID.
- Remove only objects positively proven to belong to the deleting member. Do not infer ownership from a filename prefix alone.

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
