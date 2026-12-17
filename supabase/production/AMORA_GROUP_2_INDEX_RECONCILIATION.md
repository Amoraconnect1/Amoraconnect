# AmoraConnect Group 2 — Candidate Index Reconciliation (Initial Pass)

**Prepared:** 2026-12-17  
**Scope:** Exact/near-exact index-definition comparison between the seven candidate SQL bundles and the read-only production catalog snapshot.  
**Status:** Initial static reconciliation only; not a substitute for PostgreSQL catalog rehearsal.

## Evidence and method

- Production source: `supabase/production/evidence/PRODUCTION_CATALOG_SNAPSHOT_2026-12-16.json` (20 captured public tables).
- Candidate source: `supabase/production/drafts/20261216_candidate_bundle_01_DRAFT.sql` through `..._07_DRAFT.sql`.
- Parsed candidate `CREATE [UNIQUE] INDEX` statements and normalized table, method, indexed expression, and partial-index predicate.
- Compared candidate signatures to captured production index definitions and compared candidate signatures across all seven bundles.

## Findings

| Check | Result |
|---|---:|
| Distinct candidate index signatures parsed | 59 |
| Duplicate index signatures across candidate bundles | 0 |
| Exact candidate index already present in captured production catalog | 1 |
| Other exact overlaps detected in this pass | 0 |

### Exact production overlap

- Candidate bundle 01 declares `messages_conversation_created_idx` on `public.messages (conversation_id, created_at)`.
- The production snapshot already contains an index with the same name and definition.
- The candidate declaration uses `IF NOT EXISTS`, so the statement is expected to be a no-op on the captured production baseline. Keep it documented as a baseline overlap rather than treating it as a new production index.

## Limitations / remaining checks

1. Static constraint inventories now cover all 18 captured public production tables and 32 candidate new table definitions. This index parser still does not prove semantic equivalence for expression indexes, operator classes, collations, INCLUDE columns, NULLS ordering, or complex partial predicates.
2. The production snapshot contains 20 table objects, while the candidate set creates/extends additional tables; indexes on newly created tables have no production counterpart by definition.
3. FK-supporting index scan completed: a structural leading-column scan covered 77 captured/source FK definitions against 156 production/candidate indexes and found no FK lacking a non-partial supporting index after adding amora_risk_flags_member_id_idx and amora_admin_content_moderation_audit_actor_id_idx to bundle 07. The scan treats PK/UNIQUE constraints as indexes; it is static and does not replace PostgreSQL catalog validation.
4. One prefix overlap remains for query-plan review: candidate profile_likes_priority_inbox_idx (to_user_id, is_priority DESC, created_at DESC) begins with the production profile_likes_to_user_id_idx (to_user_id). The older index is retained because other queries may order only by created_at; do not drop it without query-plan evidence.
5. The only exact production overlap remains messages_conversation_created_idx; candidate declarations are idempotent.
6. Review the dedicated Group 7 add_missing_foreign_key_indexes source migration against the final production catalog to avoid unnecessary duplicate indexes and write amplification.
7. Confirm every candidate index with pg_catalog.pg_index / pg_get_indexdef() in the isolated production-shaped PostgreSQL rehearsal.

## Safety

No SQL was executed and no database was modified. This report does not authorize applying candidate migrations.


## FK-supporting index structural scan — 2026-12-17

- Re-parsed all seven candidate bundles and the captured production catalog, including inline primary/unique constraints, table-level constraints and explicit indexes.
- Reviewed 77 captured/source FK definitions against 156 candidate/production indexes. No FK was left without a non-partial index whose leading columns cover the referencing FK columns.
- Two omissions were corrected in candidate bundle 07: amora_risk_flags_member_id_idx supports the cascading member_id FK, and amora_admin_content_moderation_audit_actor_id_idx supports the restrictive actor_id FK.
- The 59 explicit candidate index signatures are all distinct; there are no exact duplicate definitions across bundles. There is one exact production overlap: messages_conversation_created_idx.
- A prefix overlap remains for review: profile_likes_priority_inbox_idx begins with profile_likes_to_user_id_idx. Both are retained pending query-plan evidence.
- Expression/partial-index semantics, operator classes, collations and actual PostgreSQL plans remain final-rehearsal checks.


## Partial and expression index semantic review — 2026-12-17

The seven candidate bundles contain five partial indexes and no expression indexes:

| Index | Predicate | Semantic purpose |
|---|---|---|
| amora_one_open_risk_signal_per_member | status = 'open' | Prevent duplicate active risk signals for the same member and signal code while retaining historical closed rows. |
| notifications_user_moment_type_uidx | moment_id IS NOT NULL | Deduplicate one recipient notification per Moment/type; nullable unrelated parent IDs are excluded. |
| notifications_user_community_type_uidx | community_id IS NOT NULL | Deduplicate one recipient notification per community/type, coalescing repeated community activity. |
| notifications_user_event_type_uidx | event_id IS NOT NULL | Deduplicate one recipient notification per event/type. |
| notifications_user_music_share_type_uidx | music_share_id IS NOT NULL | Deduplicate one recipient notification per music-share/type. |

The production snapshot has one expression index, profiles_username_lower_unique on lower(username), and no captured partial indexes. Candidate declarations do not replace or alter that production expression index. All five partial predicates align with their corresponding notification parent-FK/type checks or open-risk lifecycle. No candidate-to-candidate prefix overlap was found. The one candidate-to-production prefix overlap is profile_likes_priority_inbox_idx versus profile_likes_to_user_id_idx; retain both until query plans establish whether the older index serves created_at-only ordering.

**Remaining:** validate partial predicates and effective index definitions with pg_catalog after replay; inspect actual query plans and write amplification in the final rehearsal.
