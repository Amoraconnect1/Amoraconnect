# AmoraConnect Group 2 — Schema Conventions and Foreign-Key Decisions

**Prepared:** 2026-12-17  
**Status:** Design decisions for production-specific reconciliation; no database changes performed.

## 1. Conventions confirmed from reviewed source SQL

These conventions are evidenced by the existing production catalog and reviewed candidate migration SQL. They are not a mandate to rename existing production columns or rewrite established contracts.

| Concern | Existing convention | Rule for new/reconciled objects |
|---|---|---|
| Identifiers | snake_case table, column, index, constraint and function names | Continue snake_case; preserve established public RPC names and signatures |
| Primary keys | UUID primary keys with `gen_random_uuid()` defaults on feature tables | Use UUID unless a reviewed relationship or provider contract requires another type |
| Member ownership | UUID references to `auth.users(id)` | Use explicit FK and intentional ON DELETE behavior for every member-owned row |
| Time values | `timestamptz` with `now()` defaults for event timestamps | Store instants as timestamptz; use `date` for calendar dates and `time` for local clock preferences |
| Creation/update fields | `created_at`, `updated_at`; updated-at triggers where applicable | Keep existing names; do not add redundant timestamps without a lifecycle need |
| State fields | text with explicit CHECK allowlists (e.g. pending/approved/rejected) | Prefer documented state transitions and CHECK constraints over unconstrained free text |
| Boolean flags | `NOT NULL DEFAULT false/true` where semantics are unambiguous | Choose explicit default and prevent NULL ambiguity |
| Function security | reviewed SECURITY DEFINER routines use fixed `search_path`, often empty | New SECURITY DEFINER functions must schema-qualify references, fix search_path, and have narrow EXECUTE grants |
| RLS | enabled on member-facing public tables | Every new exposed table gets RLS and a per-operation policy review |
| Storage | bucket privacy, MIME and size limits are explicit | Keep verification and chat media private; policies must verify owner path and resource relationship |
| Idempotency | unique keys, provider references and RPC guards are used for repeatable operations | Payment, webhook and quota-consuming actions must be safe on retries |

## 2. Status and timestamp semantics

- Keep state names stable where the client already depends on them.
- Each stateful feature must document allowed transitions, actor permissions, terminal states and timestamps.
- Use `created_at` for creation time, `updated_at` for mutable-record update time, and domain-specific names such as `reviewed_at`, `read_at`, `expires_at`, `starts_at` and `ends_at` when they represent distinct lifecycle events.
- Do not use a migration-time default to fabricate event age. Moment expiry is calculated from the row's original `created_at` and constrained to no more than 24 hours after creation.
- Store quiet-hour timezone as an IANA timezone identifier; invalid timezone values must fall back safely rather than break notification delivery.
- Do not convert existing timestamp columns or rename status values as part of unrelated migrations.

## 3. Foreign-key decision record

### ADR-DB-001 — `amora_global_settings.updated_by`

**Observed difference:** Production uses `ON DELETE SET NULL`; the development source uses `ON DELETE RESTRICT`.

**Decision:** Retain production's `ON DELETE SET NULL` behavior for the production-specific reconciliation.

**Reasoning:** A global settings row is platform configuration, not a personal record that should prevent deletion of an administrator identity. Nulling the attribution preserves the setting and allows account deletion to proceed. Audit history should retain the actor attribution in the dedicated append-only audit log where policy permits.

**Migration impact:** Do not silently change this FK to RESTRICT. Verify the exact FK name/column and ensure the admin audit table is independently retained and protected.

**Status:** Proposed production reconciliation decision; no SQL applied.

### ADR-DB-002 — `membership_payments.user_id`

**Observed difference:** Production currently uses `ON DELETE CASCADE`; the development source uses `ON DELETE SET NULL`.

**Decision:** Reconcile production to `ON DELETE SET NULL`, preserving payment audit rows after member account deletion.

**Reasoning:** The product owner has approved retention of payment audit records after account deletion. Deleting the Auth user must not erase financial transaction history or webhook evidence. Personal linkage is nulled as part of the deletion workflow, while the transaction/provider reference and financial audit fields remain.

**Migration impact:** The production snapshot confirms `membership_payments.user_id` is currently `NOT NULL` and its FK is `ON DELETE CASCADE`. The production-specific account-retention draft alone drops `NOT NULL`, replaces `membership_payments_user_id_fkey`, and applies `ON DELETE SET NULL`. Candidate bundle 02 no longer repeats that FK DDL.

**Dependent-function finding and resolution:** The Paystack webhook already has an explicit `user_id IS NULL` branch: it records a provider-verified late charge as `captured_unapplied` and does not call the subscription RPC. The SQL RPC was separately hardened in candidate bundle 02 (commit `92de466`): it now locks the payment, validates amount/currency, and when the owner is null changes only a pending row to `captured_unapplied`, records `paid_at`, and returns without creating or updating a subscription. A replay of either `successful` or `captured_unapplied` now returns `false` without mutating the payment or subscription (commit `10ad796`). This protects trusted server-side retries/direct RPC invocation as well as the Edge Function path.

**Ordering dependency:** Bundle 02 now installs the `captured_unapplied` membership-payment status allowlist immediately before defining the RPC, so the function and webhook terminal state are valid within the same ordered bundle. Group 5's payment-safeguards draft adds the captured_unapplied state to the separate profile_skin_purchases status allowlist and creates the immutable skin-attempt ledger. Bundle 02 owns the membership_payments status allowlist; the migration manifest must not place any webhook deployment ahead of the relevant schema. Rehearsal must cover a delayed successful callback after account deletion plus duplicate callback replay.

**Status:** Null-owner behavior is implemented in the draft SQL and already present in the webhook. Runtime behavior remains unverified until the ordered staging rehearsal; no database was changed.

### ADR-DB-003 — Production message-body constraint compatibility

**Observed difference:** The production `messages_body_check` requires a non-empty body for every message. The current client intentionally sends `body = ''` for attachment-only image, video and voice messages, while setting `message_type` and `media_path`.

**Decision:** Preserve the existing 5,000-character maximum, but require a non-empty body only for `message_type = 'text'`. Media messages may have an empty body, with attachment presence/type validated by the separate `messages_media_path_type_check`.

**Migration impact:** Candidate bundle 01 now replaces the legacy check with a compatible expression after the final message-type allowlist is installed (commit `4040610`). Existing text rows remain valid; attachment-only messages no longer fail solely because their body is empty.

**Status:** Static source/client contract mismatch identified and corrected in the DRAFT migration. Runtime insert behavior remains unverified until the isolated PostgreSQL rehearsal.

### ADR-DB-004 — Production notification schema compatibility

**Observed difference:** Production `notifications.match_id` is `NOT NULL`, and `notifications_type_check` permits only `new_match`. Candidate social-event producers create Moment, community, event and music notifications with their own nullable event FK and omit `match_id`.

**Decision:** Make `match_id` nullable while retaining its existing FK and match uniqueness rule. Expand the notification type allowlist to the complete producer set found in the seven candidate bundles: `new_match`, `new_message`, `moment_like`, `moment_comment`, `community_post`, `event_rsvp`, `event_cancelled`, and `music_share`. Keep the event-specific partial unique indexes to provide idempotent fan-out. Candidate bundle 02 also adds `notifications_event_reference_check`, requiring each type to carry exactly its corresponding parent FK (match, Moment, community, event, or music share) and no unrelated event FK.

**Migration impact:** Candidate bundle 02 now changes nullability and the type CHECK before adding event columns or installing producers (commit `2a2c48f`). Existing match notifications remain valid; social-event notifications can use their own FK without a fabricated match ID.

**Status:** Production/client/source incompatibility identified and corrected in the DRAFT migration. Verify every producer, unique conflict target, and RLS read path in isolated rehearsal.

### ADR-DB-007 — Paid skin purchase audit retention

**Observed difference:** Production currently makes profile_skin_purchases.user_id NOT NULL with ON DELETE CASCADE. The legacy skin purchase summary contains a unique (user_id, skin_id) key and a unique provider reference; Group 5 adds a separate immutable attempt ledger.

**Decision:** Preserve the legacy purchase summary after account deletion by making user_id nullable and changing the Auth FK to ON DELETE SET NULL. Keep the provider reference, skin identifier, amount, currency, provider, status and timestamps. Do not preserve the deleted member's profile or entitlement; the profile-skin entitlement check must still require a live owner.

**Migration impact:** 20261216_account_deletion_payment_retention_DRAFT.sql performs the nullable SET NULL change after the Group 5 payment-safeguards and report-moderation foundations. Reconcile this with bundle 02 and the payment-safeguards draft so the status/FK DDL is applied once in a deterministic order.

**Status:** Product retention intent is recorded in the account-deletion draft; exact migration ordering and deleted-account entitlement behavior require isolated rehearsal.

### ADR-DB-008 — Member report anonymization

**Observed difference:** Production member_reports.reporter_id and reported_user_id are NOT NULL and both Auth FKs cascade. The table has free-text details and, after bundle 01, reviewer notes.

**Decision:** Retain safety trend/audit fields (reason, status, created/reviewed timestamps) but unlink both member identities and clear free-text details/review notes before Auth deletion. Make both participant references nullable with ON DELETE SET NULL. Do not retain usernames, email, phone, profile snapshots or reversible identifiers.

**Migration impact:** 20261216_account_deletion_payment_retention_DRAFT.sql adds a BEFORE DELETE Auth trigger to anonymize reports, after the report review columns and trusted admin foundation exist. Admin queues must tolerate null reporter/reported IDs and label the record as anonymized.

**Status:** Product retention policy is documented in the draft; verify trigger ordering, anonymized queue behavior and FK semantics in the final isolated rehearsal.

### ADR-DB-005 — Feature-owned member rows

**Decision rule:** Use `ON DELETE CASCADE` only for data whose lifecycle is strictly subordinate to the member and which is safe to erase (for example, ephemeral queue rows or private preferences). Use `SET NULL` where a durable audit/financial record must survive while personal linkage is removed. Use `RESTRICT` only where deleting the parent would violate an explicit business invariant.

**Additional explicit decision:** The new `amora_support_ticket_audit.actor_id` FK is `ON DELETE RESTRICT` (bundle 03, commit `4ffce1c8`), matching `amora_admin_activity_log.actor_id` and preserving the staff actor identity for append-only support audit rows. This replaces an implicit PostgreSQL NO ACTION behavior with an explicit, reviewed action.

**Status:** Apply per FK after checking the exact source definition and retention requirements; do not mass-rewrite FK actions.

## 4. Migration packaging convention

- Production migrations must be a production-specific ordered sequence, not a replay of the development migration history.
- Keep each release migration transactional where PostgreSQL permits and where no non-transactional operation is required.
- Each migration header must state: purpose, source migration(s), production-specific differences, prerequisites, expected object changes, rollback/forward-fix strategy, and staging-only status until approved.
- Prefer additive changes first. Backfills must be deterministic, bounded, and safe for existing rows before NOT NULL/check constraints are applied.
- Use `IF EXISTS` / `IF NOT EXISTS` only where it makes retries safe; do not use them to hide unexpected schema drift.
- Do not rewrite Supabase's migration ledger to claim development migrations were applied to production.
- Keep candidate bundles clearly labelled DRAFT/STAGING ONLY; split them further if review shows unrelated ownership, privilege or rollback boundaries.

## 5. Remaining schema conventions to verify

The static source and production baseline inventories now cover the captured 18 public tables, the 32 candidate new table definitions, shared-table constraint deltas, and 59 explicit candidate indexes. Remaining checks are:
- Confirm timestamp defaults and server-supplied timestamps against final migration definitions.
- Confirm exact public RPC argument names, defaults, return types and overloads against the final function dependency map.
- Confirm each feature table's Data API exposure and effective table/column grants against the Group 3 security contract.
- Confirm FK actions, uniqueness/check constraints and index definitions against the final replayed PostgreSQL catalog.
- Confirm partial-index plans and the retained profile_likes recipient-index overlap using EXPLAIN evidence.


## 6. Group 2 completion gates

The exact production baseline object definitions for all 18 public tables are indexed in `AMORA_GROUP_2_PRODUCTION_CONSTRAINT_INDEX_INVENTORY.md`. Auxiliary drafts and their ordering/overlap risks are indexed in `AMORA_GROUP_2_AUXILIARY_DRAFT_DEPENDENCIES.md`.


- [x] Logical database domains and dependency layers documented.
- [x] Machine-readable dependency map created for 31 source-migration tables, one additional admin moderation audit table and known shared-table deltas.
- [x] Known production/development FK conflicts recorded with explicit decisions.
- [x] Existing naming, identifier, timestamp, status, security and RLS conventions documented from reviewed SQL.
- [x] Record production-specific shared-table compatibility decisions for payment retention, attachment-only messages and social notification events.
- [x] Initial static candidate-index overlap scan documented in `AMORA_GROUP_2_INDEX_RECONCILIATION.md`.
- [x] Complete static per-object FK/unique/check/index comparison for the 18 production public tables and 32 candidate new table definitions.
- [ ] Confirm the static comparison against the final replayed PostgreSQL catalog and query plans.
- [x] Production-specific migration manifest path/SHA headers matched all seven candidate bundles (80/80 source headers; see `source_manifest_validation` in `AMORA_GROUP_2_MIGRATION_SOURCE_MANIFEST.json`).
- [ ] Validate the full production-specific migration sequence, including auxiliary-draft ordering, against the isolated production-shaped rehearsal.
- [x] Select no-cost GitHub Actions PostgreSQL 17.12 + schema-only production-baseline reconstruction harness; fidelity limits are documented in `AMORA_GROUP_2_DATABASE_ARCHITECTURE.md`.
- [ ] Prove the full seven-bundle plus auxiliary-draft sequence against the reconstructed baseline during final testing; separately cover managed Auth, Storage lifecycle, Realtime and provider runtime limits.
- [x] Group 2 architecture handoff reviewed for Group 3 implementation; the full migration replay and end-to-end verification remain reserved for final testing.

## 7. Safety boundary

No live or development database was modified. This document is not executable SQL and does not authorize migration deployment, role changes, storage provisioning, or production release.


### ADR-DB-006 — FK-supporting indexes and prefix overlap

A static structural scan of 77 production/candidate FK definitions against 156 captured/candidate indexes found no missing non-partial leading-column index after bundle 07 added indexes for amora_risk_flags.member_id and amora_admin_content_moderation_audit.actor_id. The candidate index set has 59 distinct explicit signatures, no duplicates, and one exact overlap with production (messages_conversation_created_idx, guarded by IF NOT EXISTS). A non-exact prefix overlap remains: profile_likes_priority_inbox_idx begins with the existing profile_likes_to_user_id_idx. Both remain until query-plan evidence justifies removing the older index. All five candidate partial-index predicates have been reviewed statically; the production lower(username) expression index is preserved. Live catalog confirmation and actual query-plan evidence remain open.
