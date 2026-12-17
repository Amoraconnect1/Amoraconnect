# AmoraConnect Group 2 — Shared Production Table Reconciliation

**Prepared:** 2026-12-17  
**Evidence:** Read-only production catalog snapshot dated 2026-12-16, candidate bundles 01–07, and current application/Edge Function source.  
**Status:** Initial shared-table delta review. Static findings only; full migration rehearsal remains outstanding.

| Production table | Captured production baseline | Candidate change / reconciliation | Review status |
|---|---|---|---|
| `profiles` | No `is_verified` or `incognito_enabled` columns | Bundle 01 adds `is_verified`; bundle 05 adds `incognito_enabled` and updates profile visibility policy/RPC predicates | No column-name collision found; verify policy composition in rehearsal |
| `messages` | Existing body CHECK requires 1–5,000 characters; existing conversation/created index already exists | Bundle 01 adds media/read fields and media constraints; current client sends empty body for attachment-only media. Bundle 01 now replaces body CHECK to retain 5,000 max and require non-empty body only for text. Existing conversation/created index declaration is a no-op via `IF NOT EXISTS` | Static mismatch fixed; media-only insert and text validation still need rehearsal |
| `member_reports` | Reporter and reported-user FKs cascade on Auth deletion; details max 1,000; no review actor/note columns | Bundle 01 adds `reviewed_by` (SET NULL) and `review_note` (max 500). Separate account-deletion retention draft later makes both participant links nullable/SET NULL and anonymizes free text | Dependency/order must be respected; report anonymization needs disposable Auth deletion test |
| `moments` | No `expires_at`; existing user ownership and media/moderation checks | Bundle 02 backfills expiry from original `created_at`, enforces NOT NULL and max 24-hour window; bundle 07 adds moderator metadata | Deterministic backfill observed; verify old rows and trigger behavior in rehearsal |
| `membership_payments` | `user_id NOT NULL`, FK ON DELETE CASCADE, status allows pending/successful/failed/refunded | Bundle 02 changes owner link to nullable SET NULL, expands status with `captured_unapplied`, and prevents subscription creation for null owners. Account-retention draft independently preflights and repeats this production-specific change before the bundle sequence | Draft corrected; reconcile the duplicate DDL into one ordered production migration and verify late/duplicate callbacks |
| `profile_skin_purchases` | `user_id NOT NULL`, FK ON DELETE CASCADE, unique `(user_id, skin_id)` and unique provider reference; fixed KSh 70 skin purchase | Group 5 payment-safeguards draft adds immutable `profile_skin_payment_attempts` and `captured_unapplied`; account-retention draft makes the legacy summary `user_id` nullable with ON DELETE SET NULL so the paid-skin audit remains after deletion | Preserve the one-purchase summary and attempt ledger without granting entitlement to a deleted account; reconcile both drafts' status/FK changes and admin revenue queries |
| `member_reports` | Reporter and reported-user FKs cascade on Auth deletion; details max 1,000; no review actor/note columns | Bundle 01 adds `reviewed_by` (SET NULL) and `review_note` (max 500). Account-retention draft makes reporter/reported links nullable SET NULL and anonymizes both links plus free-text details/review notes before Auth deletion | Dependency/order must be respected; report anonymization needs disposable Auth deletion test |
| `notifications` | `match_id NOT NULL`; CHECK allows only `new_match`; existing match FK and unique match notice | Bundle 02 makes `match_id` nullable, adds Moment/community/event/music references and partial unique indexes, allows the eight notification types emitted by the candidate producers, and adds `notifications_event_reference_check` so each type must carry exactly its matching parent FK | Static source/production mismatch fixed; verify all producers and RLS behavior |
| `amora_global_settings` | Already exists with eight allowed keys including `maintenance_mode`; `updated_by` nullable with ON DELETE SET NULL | Bundle 03 uses `CREATE TABLE IF NOT EXISTS` with a narrower seven-key/NOT NULL/RESTRICT definition. On the captured production baseline this statement is a no-op: retain the existing eight-key CHECK and SET NULL FK. Its new admin RPC allowlist intentionally manages the seven feature flags, not maintenance mode | Production behavior documented; verify functions do not assume the development table definition |
| `profile_likes` | Unique pair constraint/index and target-user index; no `is_priority` column | Bundle 06 adds `is_priority` with false default and a priority inbox index | No existing-column conflict found; verify quotas and index usefulness in rehearsal |
| `moment_comments` | Existing moderation status and content constraints; no moderator metadata | Bundle 07 adds `moderated_by`, `moderated_at`, and `moderation_note` | No existing-column conflict found; verify admin moderation/audit RPCs |

## Cross-cutting observations

The exact per-table shared constraint decisions are expanded in `AMORA_GROUP_2_SHARED_TABLE_CONSTRAINT_DIFF.md`.

- The candidate source files are not retained as standalone files on this branch; the migration manifest was checked against the embedded source path/SHA headers (80/80 match). The candidate bundles contain 31 source-migration feature tables plus the additional amora_admin_content_moderation_audit table (32 unique new table definitions after deduplication).
- The candidate index scan found 57 distinct signatures, no duplicate definitions across bundles, and one exact overlap with the production catalog: `messages_conversation_created_idx` in bundle 01, safely declared with `IF NOT EXISTS`.
- A static scan parsed 59 `REFERENCES` clauses across the seven candidate bundles; all 59 now specify an explicit `ON DELETE` action (37 CASCADE, 16 SET NULL, 6 RESTRICT). The one previously implicit support-audit actor action was made explicit as RESTRICT in bundle 03 to match the adjacent admin activity audit model.
- A scan of all `CREATE TABLE IF NOT EXISTS public.*` statements found only one collision with an existing production table: `amora_global_settings` in bundle 03. Because production already has that table, the create statement is a no-op; preserve the production eight-key CHECK and `updated_by ON DELETE SET NULL` definition documented above.
- An index-name collision scan also found only the same exact `messages_conversation_created_idx` overlap; no candidate reuses a production index name with a different definition.
- This review does not yet prove all FK actions, unique/check constraints, partial/expression indexes, SQL grants, RLS policies, or trigger order are correct. Those require complete catalog reconciliation and the final isolated rehearsal.

## Final rehearsal assertions to preserve for the last testing phase

1. Insert an attachment-only image/video/voice message with an empty body; it succeeds. Insert a text message with an empty body; it fails. A body over 5,000 characters fails.
2. Insert each supported notification type with exactly its appropriate parent FK; it succeeds. Missing or unrelated parent FKs and unknown notification types fail. Replaying the same event notification does not create a duplicate.
3. Existing `new_match` notifications still satisfy the retained match FK and uniqueness constraint.
4. Existing Moment rows receive `expires_at = created_at + 24 hours`, not migration time plus 24 hours; future inserts receive the same 24-hour rule.
5. Production `amora_global_settings` retains the `maintenance_mode` key and nullable `updated_by` with `ON DELETE SET NULL`; feature-flag RPCs do not accidentally erase or reject that existing setting.
6. A deleted member's late successful membership payment becomes `captured_unapplied`; direct RPC replay returns an idempotent no-op and creates no subscription.
7. Profile incognito and priority-like additions preserve existing profile/like rows and unique pair behavior.

## Safety

No database was modified. This report is not executable SQL and does not authorize applying any candidate bundle.


## FK-supporting index review update — 2026-12-17

A structural prefix scan of 77 production/candidate FK definitions against 156 captured/candidate indexes found no missing supporting index after two bundle 07 additions: amora_risk_flags_member_id_idx and amora_admin_content_moderation_audit_actor_id_idx. The only candidate-to-production prefix overlap identified is profile_likes_priority_inbox_idx beginning with profile_likes_to_user_id_idx; both are retained pending query-plan evidence. Exact index overlap remains limited to the idempotent messages_conversation_created_idx declaration. This static scan does not validate expression/partial index semantics or effective PostgreSQL plans.
