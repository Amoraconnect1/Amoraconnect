# Group 1 — Candidate Migration Bundle Static Review

Date: 2026-12-17
Branch: production-release-2026-12-16
Scope: static inspection of the seven ordered candidate SQL bundles. No SQL was executed.

## Bundle inventory

| Bundle | Source migrations | Bytes | BEGIN/COMMIT pairs | Tables created | Functions defined | Policies created | Triggers created |
|---|---:|---:|---:|---:|---:|---:|---:|
| 01 | 01–12 | 54,478 | 14 / 14 | 12 | 18 | 35 | 3 |
| 02 | 13–24 | 78,578 | 10 / 10 | 12 | 42 | 14 | 8 |
| 03 | 25–36 | 36,281 | 12 / 12 | 7 | 16 | 15 | 2 |
| 04 | 37–48 | 89,315 | 10 / 10 | 0 | 54 | 6 | 0 |
| 05 | 49–60 | 34,267 | 1 / 1 | 0 | 9 | 13 | 0 |
| 06 | 61–72 | 47,972 | 1 / 1 | 2 | 16 | 5 | 0 |
| 07 | 73–80 | 25,847 | 1 / 1 | 0 | 6 | 5 | 0 |

Counts are static pattern matches and can include repeated CREATE OR REPLACE definitions. They are not a substitute for PostgreSQL parsing or execution.

## Static safety scan

- No standalone DROP TABLE, DROP COLUMN, DROP SCHEMA, or TRUNCATE TABLE statement was found in any of the seven bundles.
- No migration-history writes were introduced by the candidate bundle source.
- DROP POLICY and DROP TRIGGER statements are replacement operations and must be reviewed against the exact production policy/trigger names and predicates before execution.
- DELETE statements found by the scan are inside function bodies for member-requested operations, queue cleanup, membership leave, music-share deletion, pass undo/unmatch and staff permission revocation. No standalone top-level table-clearing DELETE migration was found.
- Bundles 01–07 now contain one explicit outer BEGIN/COMMIT transaction wrapper each. The missing wrappers on bundles 06 and 07 were added after checking for transaction-incompatible operations.
- The static scan of bundles 06 and 07 found no CREATE INDEX CONCURRENTLY, VACUUM, ALTER SYSTEM or CREATE DATABASE statements. This is a source-level check only; PostgreSQL replay is still required.

## Important production-baseline gates

1. The bundles are source-ordered candidates, not final production-specific migrations. The production catalog must be reconciled object-by-object before execution.
2. Existing production functions and triggers must be compared with each CREATE OR REPLACE or trigger replacement. Preserve production-specific behavior unless the source change is intentional and tested.
3. Existing production RLS policies must be reconciled by predicate, not just name. A matching policy name does not prove equivalent security.
4. Existing table constraints and grants must be reviewed before applying source ALTER, DROP POLICY, REVOKE or GRANT statements.
5. Data backfills, nullable-to-NOT-NULL changes, unique indexes, notification type expansion and event-specific foreign keys require preflight queries and explicit collision/orphan handling.
6. Preserve the production payment history retention decision: membership_payments.user_id must not cascade-delete historical financial records. Resolve the related skin-purchase and pending-payment deletion lifecycle before rollout.
7. The notification CHECK expansion must occur before installing producers that emit the new notification types. Event foreign keys must wait until their target tables exist.
8. Feature/maintenance gates must preserve safety/report/block and existing-session drain behavior while preventing new gated actions.

## Source map verification

The existing source map documents:
- 31 missing production tables and their source migration definitions;
- 68 missing public routine names and their source migration definitions;
- 32 table CREATE definitions and 83 public/private function CREATE definitions across the candidate set;
- the seven source-ordered candidate bundles;
- dynamic client RPC dispatch sites and the relevant production baseline conflicts.

The master checklist's source-definition/dependency mapping item is now marked complete on this branch. Production-specific migration construction and isolated execution remain open.

## Current safe conclusion

The static scan found no obvious top-level table/column destruction or truncate operation, but this does not establish execution safety. The bundles still contain security-sensitive policy/trigger replacements, function redefinitions, data backfills and non-transaction-wrapped tails. They remain DRAFT / STAGING ONLY.

No database, migration ledger, policy, grant, trigger, function, Storage object, or production data was changed.


## Transaction-wrapper correction — 2026-12-17

- Added explicit outer BEGIN/COMMIT wrappers to candidate bundles 06 and 07 so all seven ordered candidate bundles have consistent atomic execution boundaries.
- Rechecked the two bundles for CREATE INDEX CONCURRENTLY, VACUUM, ALTER SYSTEM and CREATE DATABASE; none were found.
- Bundle sizes and wrapper counts above reflect the updated files. No SQL was executed; all bundles remain DRAFT / STAGING ONLY.
