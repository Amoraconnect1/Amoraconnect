# AmoraConnect — Live Account-Deletion Retention Reconciliation

**Date:** 2026-12-17  
**Production project:** `jxhisqoyacqxpgcadsom`  
**Method:** Read-only inspection of live foreign-key definitions and column nullability.  
**Status:** Design reconciliation only. No production or development DDL/data changes.

## 1. Confirmed live production constraints

The live production catalog currently has:

| Table / column | Current nullability | Current FK behavior |
|---|---|---|
| `membership_payments.user_id` | NOT NULL | `auth.users(id) ON DELETE CASCADE` |
| `profile_skin_purchases.user_id` | NOT NULL | `auth.users(id) ON DELETE CASCADE` |
| `member_reports.reporter_id` | NOT NULL | `auth.users(id) ON DELETE CASCADE` |
| `member_reports.reported_user_id` | NOT NULL | `auth.users(id) ON DELETE CASCADE` |
| `member_reports.reviewed_by` | nullable (per shared-column contract) | source contract: auth.users ON DELETE SET NULL |

This means the current production database does **not** preserve payment or report rows when an Auth user is deleted. A simple FK replacement to `ON DELETE SET NULL` would fail because all four listed columns are currently NOT NULL.

## 2. Required retention behavior

The release requirement is to retain financial audit history without retaining the deleted member's direct account link. For each retained payment record, preserve:
- immutable provider reference;
- amount and currency;
- provider and product/plan/skin;
- terminal status and paid timestamp;
- creation timestamp and any reconciliation metadata already part of the attempt ledger.

The member link must be nullable and anonymized on deletion. A late provider success for a deleted account must be recorded as captured/unapplied (or equivalent), and must never recreate membership, skin entitlement, or an Auth account.

For moderation reports, retain the moderation record and its status/history while allowing reporter and reported-member references to be anonymized. Admin review must continue to work after either account is deleted.

## 3. Migration design requirements (not executable SQL)

A production-specific retention migration must be built after the complete table/policy/function review:

1. Make `membership_payments.user_id` nullable.
2. Replace `membership_payments_user_id_fkey` with `ON DELETE SET NULL`.
3. Make `profile_skin_purchases.user_id` nullable.
4. Replace `profile_skin_purchases_user_id_fkey` with `ON DELETE SET NULL`.
5. Make `member_reports.reporter_id` and `reported_user_id` nullable.
6. Replace both report Auth FKs with `ON DELETE SET NULL`.
7. Preserve the existing `reviewed_by` SET NULL behavior and admin audit metadata.
8. Update all relevant RLS policies, admin list/review RPCs, payment reporting, skin entitlement lookup and account-deletion queries to handle NULL user links.
9. Ensure service-role webhook processing never grants an entitlement when the payment attempt has a NULL/deleted-account link.
10. Add a durable deleted-account/tombstone state sufficient for pending and delayed provider callbacks; define retention duration and cleanup rules before implementation.
11. Ensure pending checkout attempts are reconciled or safely detached before Auth deletion. Do not assume age alone means a payment is abandoned.
12. Preserve idempotency and ensure retries/late callbacks cannot attach an old payment to a new account.

## 4. Required isolated tests

- Delete a member with no payment history; deletion completes and no dependent row is unexpectedly lost.
- Delete a member with successful membership payments; all payment audit rows remain with NULL user link and exact immutable financial fields.
- Delete a member with pending membership payment; later provider success is recorded but grants no entitlement.
- Delete a member with a paid skin; purchase audit row remains, while the deleted member cannot retain or transfer the entitlement.
- Delete a member who filed a report; report remains and reporter reference becomes NULL.
- Delete a member who was reported; report remains and reported-member reference becomes NULL.
- Delete both parties to a report at different times; the report remains reviewable.
- Admin reporting and moderation queues continue to work with NULL user references.
- Duplicate webhook, late failure after success, and late success after deletion remain idempotent and do not restore access.
- Verify RLS prevents ordinary members from reading anonymized payment/report rows.

## 5. Release gate

The Group 5 candidate implementation and CI checks are useful source evidence, but they do not override the live production catalog. The live production constraints above remain the authoritative baseline. Account deletion must not be deployed until this retention migration and its dependent webhook/account-deletion tests pass on an isolated production-shaped database.

No production schema or data was changed during this reconciliation.


## Existing tested migration pair — 2026-12-17

The canonical drafts are the existing Group 5 files, not the superseded duplicate drafts created during this recheck:
- `drafts/20261216_account_deletion_payment_retention_DRAFT.sql` — payment/skin purchase SET NULL retention and Auth BEFORE DELETE report anonymization trigger. It preserves report category/status/timestamps, clears BOTH participant links and free-text/reviewer notes, and labels anonymized participants in the admin queue.
- `drafts/20261216_storage_account_deletion_inventory_DRAFT.sql` — service-role Storage inventory, owner metadata/path fallback, single-flight deletion lock, upload gate and begin/cancel RPCs.

Both SQL drafts and their test fixtures passed GitHub Actions run [49810993362](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49810993362) and the follow-up [49812119570](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49812119570) on disposable PostgreSQL 17.12. The lock-aware `delete-account` Edge Function source was also included in the successful Deno type-check in run 49812119570. These tests are strong disposable-fixture evidence, not a full isolated Supabase project replay; production still lacks the prerequisites and has not been changed.
