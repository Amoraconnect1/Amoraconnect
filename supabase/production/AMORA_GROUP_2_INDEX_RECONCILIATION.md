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
| Distinct candidate index signatures parsed | 57 |
| Duplicate index signatures across candidate bundles | 0 |
| Exact candidate index already present in captured production catalog | 1 |
| Other exact overlaps detected in this pass | 0 |

### Exact production overlap

- Candidate bundle 01 declares `messages_conversation_created_idx` on `public.messages (conversation_id, created_at)`.
- The production snapshot already contains an index with the same name and definition.
- The candidate declaration uses `IF NOT EXISTS`, so the statement is expected to be a no-op on the captured production baseline. Keep it documented as a baseline overlap rather than treating it as a new production index.

## Limitations / remaining checks

1. This static parser does not prove semantic equivalence for expression indexes, operator classes, collations, INCLUDE columns, NULLS ordering, or complex partial predicates.
2. The production snapshot contains 20 table objects, while the candidate set creates/extends additional tables; indexes on newly created tables have no production counterpart by definition.
3. Reconcile FK-supporting indexes against every FK column set, including composite and partial cases.
4. Review the dedicated Group 7 `add_missing_foreign_key_indexes` source migration against the final production catalog to avoid unnecessary duplicate indexes and write amplification.
5. Confirm every candidate index with `pg_catalog.pg_index` / `pg_get_indexdef()` in the isolated production-shaped PostgreSQL rehearsal.

## Safety

No SQL was executed and no database was modified. This report does not authorize applying candidate migrations.
