# AmoraConnect Group 1 — Production-Shaped Test Evidence

**Date:** 2026-12-16  
**Scope:** Read-only live catalog validation and release deployment evidence.  
**Projects:** production jxhisqoyacqxpgcadsom; development lirnvuitsjiwpumaugev.  
**Safety:** No SQL writes, schema changes, test-account creation, storage mutations, production secrets access, branch merge or deployment was performed.

## 1. Read-only baseline checks

| Check | Production | Development | Outcome |
|---|---:|---:|---|
| Public base tables | 18 | 49 | PASS — inventory matches |
| Public routines | 6 | 74 | PASS — inventory matches |
| Migration records | 18 | 81 | PASS — separate histories confirmed |
| Latest migration | 20261215205605 | 20261216072912 | PASS — production-specific migration history required |
| Required shared columns | 15 absent | 15 present | BLOCKER — shared foundation not yet deployed |
| Notification type CHECK | only new_match | only new_match | BLOCKER — event types must be reconciled before triggers |
| Storage buckets | avatars, moments | plus chat-media, profile-media, verification-selfies | BLOCKER — production bucket/policy work required |

### Key-table row counts

| Table | Production | Development |
|---|---:|---:|
| profiles | 1 | 1 |
| messages | 0 | 0 |
| moments | 0 | 0 |
| notifications | 0 | 0 |
| member_reports | 0 | 0 |
| membership_payments | 0 | 1 |
| membership_subscriptions | 0 | 1 |

The production dataset is not representative of member-to-member workflows. Development has only one payment/subscription row and does not share the production schema baseline. Neither database is a substitute for an isolated production-shaped test target.

## 2. Schema assertions observed

- All 15 expected shared columns are absent in production and present in development.
- Production notification CHECK is type = 'new_match'; development currently has the same CHECK, despite later source event producers. This is a source-side defect to resolve before event triggers are installed.
- Production report participant FKs both use ON DELETE CASCADE; development adds reviewer FK ON DELETE SET NULL. Owner-approved anonymization must replace participant deletion behavior, not merely add nullable columns.
- Production Storage contains public avatars (5 MiB) and private moments (50 MiB). Development additionally has private chat-media (20 MiB), public profile-media (10 MiB), and private verification-selfies (5 MiB).

## 3. Tests completed

- [x] Read-only migration-history comparison.
- [x] Read-only public table/routine counts.
- [x] Read-only required shared-column comparison.
- [x] Read-only notification constraint comparison.
- [x] Read-only report FK comparison.
- [x] Read-only Storage bucket privacy/limit comparison.
- [x] Read-only key-table row counts.
- [x] Existing GitHub Pages build and deploy job verification for production main SHA 9800b325219eeff4353e979ca9c84e0df504f08d.

## 4. Tests not run / still blocked

These are NOT passed and must not be reported as complete:

- [ ] Execute all production-specific migration waves in order against an isolated database cloned from the production schema baseline.
- [ ] Seed synthetic multi-member actors and realistic messages, reports, Moments, payment history and subscriptions.
- [ ] Validate migration preconditions, postconditions, idempotency and rollback/forward-fix behavior.
- [ ] RLS matrix: anon, owner, other member, matched member, blocked member, admin, scoped staff and service role.
- [ ] Storage matrix: owner, other member, matched participant, admin and service role across each bucket.
- [ ] Test report anonymization when reporter, reported member or reviewer deletes their account.
- [ ] Test account deletion object enumeration for member-uploaded and service-role-created objects.
- [ ] Test payment webhook replay/idempotency and preserve existing payment/subscription rows.
- [ ] Test feature-off and maintenance gates without blocking admin cleanup or unrelated media.
- [ ] Run matching client browser smoke tests against the migrated schema.
- [ ] Obtain explicit production rollout approval, then deploy and verify the matching client/database release.

## 5. Why the integration tests remain blocked

There is no isolated production-shaped database available. The existing development project already has 31 additional public tables and 68 additional public routines, so running production migrations against it would not validate production preconditions. The user has not approved a paid Supabase staging branch; none was created and no charge was incurred. No real production member/payment data may be used as disposable test fixtures.

**Status:** read-only baseline checks passed; production-shaped integration tests remain blocked pending an isolated test database. This is a deliberate safety hold, not a test failure.


## 6. Supabase staging attempt and current blocker — 2026-12-16

- Owner explicitly approved the quoted USD 0.01344/hour branch compute cost.
- Supabase cost confirmation was obtained, but branch creation returned `Branching is supported only on the Pro plan or above` because the organization is on the Free plan.
- A fresh branch inventory confirms only production `main` exists. No staging branch was created and no branch compute charge started.
- Production and development were not modified.
- A no-cost CI/local Supabase alternative may be evaluated, but it must reconstruct the actual production schema baseline and run the complete ordered migration and actor/data-integrity tests. A generic PostgreSQL smoke test is not sufficient.

**Status:** cost approval complete; staging creation blocked by Supabase plan requirement; migration execution and production-data-preservation verification remain NOT RUN.


## 7. Disposable CI fixture validation — 2026-12-18

- [x] GitHub Actions run `50216044414` on commit `dc46d8619b3f01f925d999da1d5f4443f717b84f` completed successfully across all three jobs:
  - Deno type-check for the release Edge Functions.
  - Disposable PostgreSQL feature/privacy/skin/TURN checks.
  - Disposable PostgreSQL payment/account-deletion/Storage checks.
- [x] Corrected cross-suite fixture contamination: Super Like quota tests now use dedicated synthetic actors; the skin-expiry suite restores the Premium fixture before Priority Like tests; Priority Like blocked-pair tests use the same isolated actor/block row.
- [x] No production member rows, payment records, Storage objects or secrets were copied or used by these jobs.

**Boundary:** These are feature-specific disposable PostgreSQL 17.12 tests. They do not reconstruct the complete live production schema, Supabase Auth/Storage behavior, all production ACLs or the complete migration chain. They are useful regression evidence, not a production-shaped staging pass and not approval to apply the remaining migration bundles.


## 8. Latest release-validation and preview evidence — 2026-12-25

- [x] Group 1 CI run #1189 (51748172516) completed successfully across all three jobs on commit 0dccf6f941f567f2f70f4413189a676a904c0bd1.
- [x] Follow-up full release-validation run (51748647907) completed successfully across all three jobs on commit 53508c070f0ec86e4884444d223616cb5529a444: disposable PostgreSQL feature/privacy/skin/TURN checks; disposable PostgreSQL payment/retention/Storage checks; Deno Edge Function type-check.
- [x] Latest deployed branch preview at https://amoraconnect-4aoawm2ue-amoraconnect.vercel.app returned the preview app and app.js?v=67. Static inspection verified that the non-production hostname exits before importing/initializing Supabase, uses only a synthetic preview identity, hides login/signup, disables write/payment controls and renders sample-only content.
- [x] Deployed preview bundle no longer directly queries membership_payments; the production-only code path uses the member-scoped RPC contract.
- [ ] These disposable CI checks do not replay the complete live Supabase schema and migration chain. The preview is not a production smoke test and must not be used with real credentials or payments.
- [ ] A faithful isolated production baseline remains unavailable: Supabase branching is blocked on the Free plan, and the schema-only export workflow still requires a usable protected database URL secret. No secret value was read or exposed.
- [ ] Production migrations, feature flags, Edge Functions, payment settings and canonical deployment remain unchanged. No production rollout approval has been requested or inferred.


## 9. Expanded live catalog snapshot — 2026-12-25

A fresh read-only catalog query was executed against production after the CI/preview checkpoint. It returned PostgreSQL 17.12, 22 rows in `supabase_migrations.schema_migrations`, latest migration `20261224072218`, and the following schema-level object counts:

| Schema | Tables | Views | Routines |
|---|---:|---:|---:|
| auth | 27 | 0 | 4 |
| extensions | 0 | 2 | 55 |
| graphql | 0 | 0 | 0 |
| graphql_public | 0 | 0 | 1 |
| private | 0 | 0 | 3 |
| public | 20 | 1 | 13 |
| realtime | 10 | 0 | 19 |
| storage | 10 | 0 | 24 |
| supabase_migrations | 1 | 0 | 0 |
| vault | 1 | 1 | 5 |

All 20 public base tables currently have RLS enabled. None currently has FORCE ROW LEVEL SECURITY. Public table policy counts range from zero to three; in particular, the live admin root table `amora_admins` and `member_report_reviews` have zero table policies and therefore require their existing RPC/privilege boundary to remain intact during any migration work. The live public schema also contains one view.

**Boundary:** This is a live catalog count snapshot only. It does not constitute a schema dump, restore test, complete ACL/policy/function-definition export, or isolated production baseline. It does not remove the need to obtain and restore the encrypted schema-only export before Group 1 can be marked production-shaped complete. No production object was changed.


## 10. Schema export authentication root cause — 2026-12-25

The workflow run on main commit `f8f73ac104c798f5dac9a55250a5cc689c3c68a2` is run #22, ID `51023641846`. Its job completed the secret-presence check and URI parsing, then failed at the first `pg_dump` connection with PostgreSQL password-authentication failure. The job log shows that the environment received a literal placeholder string as the password value, not an actual database password. The exact value is intentionally not repeated here.

This corrects earlier checklist wording that implied the protected secret was a valid connection credential. The secret name exists and is injected, but its current value is unusable. The failure is not caused by the URI parser, PostgreSQL client installation, Supabase Free-plan branching, or missing age recipient. Catalog metadata export and encryption were skipped because the initial database connection failed.

**Next prerequisite:** the project owner must privately replace the placeholder with the actual database connection URI in GitHub Actions repository secrets, without posting it in chat. No password was requested, displayed in this evidence, or changed by this work. After the owner updates it, rerun the existing manual, confirmation-gated, schema-only workflow. Do not retry before that correction. No production data or schema was changed by the failed run.
