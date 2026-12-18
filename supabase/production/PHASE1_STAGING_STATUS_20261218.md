# Phase 1 — staging foundation status (2026-12-18)

## Current verified environment

Live, read-only checks were run against the connected Supabase projects.

| Catalog item | Production | Development |
|---|---:|---:|
| Public base tables | 18 | 49 |
| Public routines | 6 | 74 |
| Public columns | 106 | 339 |
| Public RLS policies | 37 | 70 |
| Storage buckets | 2 | 5 |
| Storage policies | 7 | 16 |
| Migration history rows | 20 | 81 |

Both projects report PostgreSQL 17.12 and ACTIVE_HEALTHY. The production project's branch listing contains only its default `main` branch; there is no separate staging branch.

These counts confirm a substantial schema delta. They are catalog counts, not proof that all development objects should be copied to production. Each migration still requires dependency, ownership, grants, RLS, client-callsite and data-lifecycle review.

## Staging status

**NOT READY — no production-shaped staging database exists yet.**

The no-cost preparation is in the repository. The corrected read-only preflight SQL was executed against both connected databases without a SQL error. The encrypted production schema export has not been run, decrypted or restored. The local restore path has not yet been verified end-to-end.

The Supabase organization is on a plan where the earlier staging-branch attempt was unavailable. Do not retry paid branch/project creation without disclosing the actual cost and obtaining explicit approval.

## Owner-only blockers

1. Generate an `age` key pair on a trusted local machine; keep the private key offline.
2. Add only the public `age1...` recipient as the GitHub Actions variable `AMORA_EXPORT_AGE_RECIPIENT`.
3. Review and merge PR #6, which contains the manual, confirmation-gated, schema-only, encrypted export workflow.
4. Manually run that workflow with its confirmation input enabled.
5. Download the encrypted artifact and decrypt it locally.
6. Restore the inspected schema-only dump into a fresh disposable local Supabase stack; never restore over production or the shared development project.
7. Share the resulting non-secret validation output or report the restore errors. Never share the private age key or database URL.

## Work completed in this phase

- Captured current live catalog counts for production and development.
- Corrected the preflight RPC lookup so only routines in the `public` schema count as present.
- Executed the corrected read-only preflight on production and development; no SQL execution error was returned.
- Strengthened the SECURITY DEFINER actor matrix so same-user and NULL-argument checks explicitly require a non-NULL boolean result.
- Added a loopback-only hostname guard and explicit `psql` restore command to the owner handoff. The restore command has not yet been run because the encrypted export and local machine steps are outstanding.

## Safety and release gates

- No production DDL, Edge Function deployment, release merge or feature-flag activation was performed as part of this phase.
- No production rows, Auth users, Storage object bytes or payment records were exported by the checks above.
- Feature flags `communities_enabled`, `events_enabled`, `group_dates_enabled` and `music_enabled` remain OFF.
- Production still has two SECURITY DEFINER warnings requiring actor-context review, and Auth leaked-password protection remains disabled due the current plan limitation.
- The actor matrix and preflight are test assets; they are not staging evidence until executed against the restored isolated database.

## Exit criteria

Phase 1 can be marked complete only after the owner steps above are done, the dump is restored successfully into an isolated local environment, the preflight baseline matches the recorded production catalog, and the staging actor/security test harness executes without setup or syntax errors. Migration waves begin only after that evidence is captured.
