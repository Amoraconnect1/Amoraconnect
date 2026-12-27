# Group 1 — candidate migration bundle transaction-boundary review

**Status:** Static packaging finding; documentation only.  
**Reviewed branch:** `production-release-2026-12-16`  
**Candidate SQL:** `supabase/production/drafts/20261216_candidate_bundle_01_DRAFT.sql` through `07_DRAFT.sql`  
**Production impact:** None. No SQL was executed and no database object was changed.

## Findings

A line-anchored scan of top-level `BEGIN;` and `COMMIT;` statements found two bundle-boundary anomalies.

### Bundle 04/07

- The bundle opens an outer transaction at line 5.
- The first included source migration (`20261215044703_service_role_public_settings_execute.sql`) contains only a GRANT statement and no matching COMMIT.
- The next source migration (`20261215044803_feature_flag_row_level_enforcement.sql`) starts another transaction at line 17.
- The first COMMIT appears at line 84.

PostgreSQL does not create a nested transaction for a second plain `BEGIN`; it emits a warning that a transaction is already in progress. The first subsequent `COMMIT` closes the active transaction. This is not necessarily a SQL failure, but it makes the intended per-migration atomic boundaries unclear and can hide packaging mistakes.

### Bundle 05/07

- The included source migration `20261215050548_group_date_feature_response_guard.sql` starts a transaction at line 8 and commits at line 38.
- The remainder of the bundle contains statements from later migrations.
- A final `COMMIT` appears at line 748 without a matching outer `BEGIN` in this bundle.

A standalone `COMMIT` while no transaction is active generally produces a warning rather than rolling back or undoing prior statements. It should still be removed or correctly paired in the assembled artifact so the bundle can be executed with predictable, warning-free transaction behavior.

## Required correction and validation

1. Rebuild the candidate bundles from the exact ordered source migration list, preserving each source migration's own transaction boundaries.
2. Do not add a bundle-level `BEGIN` unless every included migration is intentionally flattened into one transaction and all nested transaction markers are normalized.
3. Ensure every top-level `BEGIN` has exactly one matching `COMMIT` or deliberate rollback path, and no unmatched top-level `COMMIT` remains.
4. Execute each source migration individually and each rebuilt bundle on a disposable PostgreSQL 17 database with `ON_ERROR_STOP` enabled.
5. Capture warnings and errors; fail validation on unexpected transaction warnings, SQL errors, or migration-order dependency failures.
6. Compare the resulting schema/catalog from individual ordered migrations with the rebuilt bundle result.
7. Do not apply any bundle to production until the complete sequence has been tested against a production-shaped database and explicitly approved.

## Scope and limitations

This is a static review of candidate bundle text, not a database execution test. The warnings described above are not proof that the migrations fail or that production is affected. The candidate bundles remain drafts and must not be treated as approved production migration artifacts.

**No production SQL, secrets, payments, or live member data were touched.**
