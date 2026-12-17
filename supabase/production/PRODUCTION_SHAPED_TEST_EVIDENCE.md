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


## 7. Refreshed schema and deployment inventory — 2026-12-16

A new read-only schema manifest is stored at `evidence/PRODUCTION_VS_DEV_TABLE_MANIFEST_2026-12-16.json`. It contains verbose table metadata (columns, types, nullability, defaults, checks, primary keys, foreign keys and RLS-enabled flags) plus the applied migration histories. It contains no row values, credentials or secrets.

The refreshed comparison confirms:
- Production has 18 public tables and 18 applied migrations.
- Development has 49 public tables and 81 applied migrations.
- All 18 production public tables also exist in development, but development has 31 additional public tables. This does not make development a production-shaped test target: its existing definitions, data and migration history differ.
- Confirmed existing-table differences include missing production columns on profiles, moments, profile_likes, notifications, messages and member_reports; membership_payments.user_id nullability differs; and amora_global_settings defaults/FK behavior differ.
- Production currently has two active Edge Functions (Paystack webhook and payment initializer). Development additionally has TURN credentials, push delivery/subscription management and delete-account functions. Matching Paystack source hashes do not imply the missing development functions are safe to deploy without their dependent schema, secrets and client wiring.

## 8. Production Supabase advisor review

A fresh production issue scan returned no critical findings. Warning-level findings were:
- Auth leaked-password protection is disabled (dashboard Auth configuration gate; not changed here).
- Two message RLS policies use direct `auth.uid()` expressions and trigger the initPlan performance warning. A separate candidate migration and actor-behavior test were added on the working branch: `drafts/20261216_message_rls_initplan_optimization_DRAFT.sql` and `tests/sql/message-rls-performance/`.
- SECURITY DEFINER EXECUTE warnings affect `get_amora_public_settings()`, `are_users_blocked(uuid,uuid)` and `get_amora_visible_profile_memberships(uuid[])`. The live definitions show these are deliberate public-settings/member helper paths with a fixed empty search_path; do not blanket-revoke them. Their returned data and actor authorization must be re-reviewed alongside the final incognito/privacy migration.

The advisor scan is a point-in-time read-only check. No production grants, policies, Auth settings, Edge Functions or database objects were changed.

## 9. Message policy optimization test status

The first disposable run exposed a fixture defect: authenticated test actors lacked SELECT grants on the `matches` and `conversations` tables referenced by the policy subqueries. This was a test-harness permission gap, not a production migration failure. The fixture now grants those SELECT permissions. GitHub Actions run #62 passed all four jobs, including the matched/unrelated/blocked actor tests. Run #63 also passed all four jobs after adding a second application of the candidate migration before assertions, confirming idempotency as well as behavior: https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49819511287.

**Safety status:** no production DDL, Auth configuration, function grants, secrets, member rows, payment rows or Storage objects were modified.


## 10. SECURITY DEFINER reconciliation candidate validation

The existing-routine reconciliation candidate now:
- Converts the public block-check RPC to a SECURITY INVOKER wrapper around a private SECURITY DEFINER helper that only allows callers to check a pair containing their own account.
- Converts the public settings RPC to SECURITY INVOKER and reads only the eight allowlisted feature/maintenance booleans through an invoker-secure view.
- Requires RLS on the global settings table before exposing allowlisted settings columns.
- Revokes table-level API-role access and grants only the two allowlisted settings columns; removes service-role REFERENCES/TRIGGER/TRUNCATE privileges while preserving its required operational privileges.
- Keeps explicit function EXECUTE grants scoped to anon (settings only), authenticated members (settings + block helper), and service_role (settings only).

The new disposable routine-reconciliation suite validates caller isolation, anon denial for block checks, public settings allowlisting, SECURITY INVOKER/DEFINER modes, function ACLs, column-only table access, and migration idempotency.

GitHub Actions run #65 passed all five jobs, including the new routine-reconciliation job: https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49819934761.

This remains a draft candidate tested against a focused PostgreSQL fixture. The complete production catalog replay and final client compatibility checks remain open; no production grants or functions were changed.
