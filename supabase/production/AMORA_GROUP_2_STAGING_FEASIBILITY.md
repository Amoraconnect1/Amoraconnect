# AmoraConnect Group 2 — No-cost staging feasibility

**Date:** 2026-12-17  
**Branch:** `production-release-2026-12-16`  
**Status:** Investigation complete; isolated staging execution remains blocked.

## Verified environment state

- Supabase organization `Amoraconnect` (`xnhzfjpcydayuqvcfcna`) is on the Free plan.
- The organization currently has two healthy projects: production `jxhisqoyacqxpgcadsom` and development `lirnvuitsjiwpumaugev`.
- Production branch inventory contains only `main`; no staging branch exists.
- The previous staging-branch attempt was rejected because branching requires Pro. No branch or branch compute charge was created.
- No project was created, no plan was upgraded, and no production or development schema/data was changed during this investigation.

## Candidate no-cost route

Use an ephemeral GitHub Actions runner with a disposable PostgreSQL/Supabase-compatible test stack. This avoids persistent Supabase branch compute charges. Supabase's current Local Development documentation confirms the CLI can run a local stack for free and that it is intended for development/testing, not production exposure:
https://supabase.com/docs/guides/local-development/cli-workflows

A valid Group 2 test target must be built from a **fresh, read-only production schema baseline**, not from the development project and not from the development migration chain. The target must contain no copied production member rows, payment records, private media, credentials or secrets. Instead, use synthetic test actors and fixtures.

## Required implementation gates

1. Capture the production public schema using a read-only schema-only export. The Supabase CLI `db dump` defaults to schema-only and excludes Supabase-managed schemas and custom roles; review its exact output and target before use:
   https://supabase.com/docs/reference/cli/global-flags
2. Recreate the required Supabase-managed compatibility surface in the disposable stack (Auth roles/functions and Storage tables/functions/policies) using the local Supabase stack plus reviewed project-specific policy/bucket definitions. Do not assume the default local stack is identical to production.
3. Compare extensions, roles/grants, RLS predicates, triggers, indexes, function signatures/security/search_path/EXECUTE ACLs, Storage bucket configuration and Storage object policies against the recorded production catalog.
4. Seed only synthetic actors and representative synthetic rows, including multiple members, messages, Moments, reports, payment history and subscriptions.
5. Apply the production-specific migration sequence in dependency order. Exclude the development-only core snapshot and do not replay the development migration history.
6. Run preflight, postcondition, idempotency, actor/RLS, Storage, account-deletion retention, payment replay/concurrency and client contract tests.
7. Preserve workflow logs and test evidence. Any unmodelled production object, missing Supabase-managed dependency, or schema mismatch is a hard failure—not a waiver.

## Why this is not yet an approved staging pass

The existing PostgreSQL 17.12 CI jobs are disposable feature-specific compatibility fixtures. They have passed their encoded payment, account-deletion, Storage-inventory and admin-foundation assertions, but they are **not** a faithful production-baseline clone. A generic PostgreSQL fixture or the current development Supabase project cannot prove production migration compatibility.

The schema-only export route also needs a controlled, read-only production connection at CI runtime. No database password, Supabase access token or GitHub secret value was read or added in this investigation. If a CI workflow is later added, credentials must be stored only as GitHub Actions secrets, used only for schema export, never printed, and never used for a production write.

## Decision

- Do not upgrade Supabase or create a paid branch/project automatically.
- Do not apply migrations to production or development as a substitute for staging.
- Continue using the already-passing disposable CI fixtures for the narrow tests they actually cover.
- Group 2 remains open until the production-baseline test environment is reproducible and the complete migration/data-preservation test matrix passes.


## 2026-12-18 no-cost schema export workflow prepared

- [x] Added `.github/workflows/amora-production-schema-export.yml`, a manual-only GitHub Actions workflow with a required boolean confirmation input and read-only contents permission.
- [x] The workflow uses Supabase CLI `db dump --remote=...` with `--schema public`; Supabase documents the default dump as schema-only (no row data or custom roles) and excludes Supabase-managed schemas.
- [x] Added `PRODUCTION_CATALOG_METADATA_READ_ONLY.sql` to capture public RLS/function metadata, API table/column grants, default ACLs, Storage bucket settings/policies, Realtime publication tables and migration history without exporting member rows or Storage objects.
- [x] The workflow refuses to upload if the schema dump contains COPY/INSERT row-data statements and retains the artifact for one day only.
- [ ] Owner must add the database connection string as the GitHub Actions secret `AMORA_PRODUCTION_DB_URL`; use the Supabase Session Pooler connection string because GitHub-hosted runners are IPv4-only and direct database connections may be IPv6-only.
- [ ] Manually run the workflow with `confirm_read_only_export=true`, inspect the schema-only artifact and metadata, then build the disposable local Supabase baseline. The workflow has not been run because the secret has not been supplied.
- [ ] Verify the exported schema restore on local Supabase and compare roles/default ACLs/Storage/Realtime metadata before calling it production-shaped.

**Boundary:** This workflow only performs schema/catalog reads. It does not dump member/payment rows, does not create a Supabase branch/project, does not run migrations against production, and does not deploy anything. Supabase CLI documentation: https://supabase.com/docs/reference/cli/global-flags and https://supabase.com/docs/guides/deployment/ci/backups.
