# Phase 1 — staging foundation status (updated 2026-12-22)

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

The no-cost preparation is in the repository. The corrected read-only preflight SQL was executed against both connected databases without a SQL error. PR #6 has since been merged and the encrypted schema-only export workflow is available on `main`. The export is currently paused: the latest run stopped in local URI-format parsing before making a database connection. GitHub's safe diagnostic reported a 103-character secret value, `starts_with_postgres=false`, `contains_postgres_word=true`, and `looks_like_psql_command=false`; the secret itself was not printed. The workflow has not exported schema or catalog metadata. The local restore path has not yet been verified end-to-end.

The Supabase organization is on a plan where the earlier staging-branch attempt was unavailable. Do not retry paid branch/project creation without disclosing the actual cost and obtaining explicit approval.

## Owner-only blockers

1. Resume the GitHub secret-scope/format investigation later. Do not ask the owner to keep replacing the same secret or rerunning the workflow before that review.
2. Once the workflow safely connects and uploads the encrypted schema-only artifact, download it to a trusted local machine.
3. Decrypt the artifact using the owner's local age private identity; never upload or share that key.
4. Restore the inspected schema-only dump into a fresh disposable local Supabase stack; never restore over production or the shared development project.
5. Share only non-secret validation output or restore errors. Never share the private age key or database URL.

## Work completed in this phase

- Captured current live catalog counts for production and development.
- Corrected the preflight RPC lookup so only routines in the `public` schema count as present.
- Executed the corrected read-only preflight on production and development; no SQL execution error was returned.
- Strengthened the SECURITY DEFINER actor matrix so same-user and NULL-argument checks explicitly require a non-NULL boolean result.
- Added a loopback-only hostname guard and explicit `psql` restore command to the owner handoff. The restore command has not yet been run because the encrypted export and local machine steps are outstanding.

## Safety and release gates

- No production DDL, Edge Function deployment, production migration or feature-flag activation was performed as part of this phase.
- No production rows, Auth users, Storage object bytes or payment records were exported by the checks above.
- Latest live read-only check found `communities_enabled`, `events_enabled`, `group_dates_enabled` and `music_enabled` are all TRUE despite missing dedicated tables/RPCs in the production inventory; this is a release blocker. No flags were changed.
- Production still has two SECURITY DEFINER warnings requiring actor-context review, and Auth leaked-password protection remains disabled due the current plan limitation.
- The actor matrix and preflight are test assets; they are not staging evidence until executed against the restored isolated database.

## Exit criteria

Phase 1 can be marked complete only after the owner steps above are done, the dump is restored successfully into an isolated local environment, the preflight baseline matches the recorded production catalog, and the staging actor/security test harness executes without setup or syntax errors. Migration waves begin only after that evidence is captured.

## Additional disposable validation evidence (2026-12-22)

GitHub Actions run [50978477325](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/50978477325) completed with overall **success** on commit `51dd5cbc97ca7e5238f35bea35393fcb239c3db0`. All three jobs passed:

- Disposable PostgreSQL feature/privacy/skin/TURN checks: staff permission separation and audit, feature flags, profile verification, message and Moment expiry behavior, direct-write/read/maintenance gates, tier-based skins, TURN authorization/rate limits, Super Like quotas/privacy, and Priority Like entitlements/quotas/privacy.
- Disposable PostgreSQL payment/retention/Storage checks: payment constraints and idempotency, anonymous payment retention and report anonymization, Storage inventory/upload gate/lock lifecycle, and notification compatibility.
- Release browser-client syntax/product-scope check and Deno Edge Function type-check.

These are passing disposable-fixture checks only. They do not prove the production schema has the required objects, do not replace restore-based production-shaped staging, do not exercise live Paystack, and do not authorize production migrations or deployment. The PR remains draft pending the production-shaped baseline and remaining actor/RLS integration tests.

## Fresh production read-only checks (2026-12-22)

A fresh read-only check of production project `jxhisqoyacqxpgcadsom` found an important mismatch that supersedes the earlier note saying these flags remain OFF:

- `communities_enabled=true`
- `events_enabled=true`
- `group_dates_enabled=true`
- `music_enabled=true`
- `premium_memberships_enabled=true`
- `maintenance_mode=false`

The same read-only inventory returned 18 public tables and six public routines. The listed tables cover profiles, memberships/payments, skins, moments, likes/matches, notifications, conversations/messages, reports and blocks; no dedicated communities, events, group-dates or music tables appeared in that inventory. The six public routines were `are_users_blocked`, `create_match_after_profile_like`, `enforce_profile_skin_membership`, `get_amora_public_settings`, `get_amora_visible_profile_memberships`, and `process_amora_membership_payment`; no corresponding feature RPCs appeared.

**Risk/hold:** the four flags are enabled even though the current production catalog inventory does not show the supporting feature tables or RPCs. Do not treat those features as production-ready. Keep this as a release blocker and review client feature exposure. No flag was changed during this check; no production DDL or data was modified.

The current production security issue check also reports three warnings: leaked-password protection is disabled (Free-plan limitation already documented), and authenticated users can execute two SECURITY DEFINER functions: `public.are_users_blocked(uuid,uuid)` and `public.get_amora_visible_profile_memberships(uuid[])`. Their intended actor-context behavior still needs the isolated staging matrix. No permissions or function definitions were changed during this check.
