# AmoraConnect — Production admin and moderation release gate

**Status:** Candidate migrations pass the disposable PostgreSQL compatibility/security harness. Not approved for production execution.

## Verified source and test result

- Shared profile/messaging foundation: `drafts/20261216_shared_profile_messaging_safety_foundation_DRAFT.sql`.
- Identity verification, private selfie storage and owner-admin authorization: `drafts/20261216_identity_verification_private_storage_admin_DRAFT.sql`.
- Report moderation, blocking and unmatching: `drafts/20261216_safety_moderation_blocking_DRAFT.sql`.
- Disposable fixtures: `tests/sql/admin-foundation/bootstrap.sql` and `tests/sql/admin-foundation/assertions.sql`.
- GitHub Actions run #54 passed all three jobs: Deno checks, existing payment/account-deletion SQL checks, and the admin foundation checks. Run: https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49814072729.
- The shared profile foundation was strengthened after a live-policy review: it now replaces the existing profile SELECT policy and profile-like INSERT policy so incognito profiles remain visible to their owner but are hidden from other members and cannot receive new likes. The test verifies all three behaviors. In GitHub Actions run #57, all three jobs passed: updated admin-foundation-check, Deno checks and the independent payment/account-deletion SQL suite. Run: https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49814442275.
- The admin fixture seeds existing profiles, messages, Moments, likes and reports before migration, then asserts their safe defaults/backfills. It also checks member isolation, non-admin RPC rejection, owner-only admin registry access, private selfie reads, admin verification/report reviews, block-trigger cleanup and caller-scoped unmatching.

## Important validation limit

The CI fixture is a disposable PostgreSQL 17.12 compatibility/security harness. It is not a faithful clone of the full production schema, Supabase Auth, Storage service or real production data. Passing CI proves the tested SQL and actor cases work in that fixture; it does not prove production migration readiness.

Production was read-only inspected on 2026-12-16. It still has no `profiles.is_verified`, `profiles.incognito_enabled`, verification_requests, `amora_admins`, `is_amora_admin()`, `admin_list_member_reports()`, moderation review columns, or private verification-selfies bucket. No migration or Storage change was applied.

## Required production sequence

1. Obtain a faithful no-cost production-baseline clone or equivalent isolated Supabase staging environment. Supabase branching was rejected on the current Free plan; do not upgrade or incur charges automatically.
2. Reconcile the shared profile/messaging draft against the exact live production catalog and representative row counts. Separately test client/RLS behavior for incognito, message media/read receipts and Moment expiry; adding columns alone does not complete those features.
3. Convert and review the shared profile/messaging foundation as the first production-specific migration.
4. Apply the identity/private-selfie/admin foundation only after the shared profile foundation provides `profiles.is_verified`.
5. Bootstrap the owner administrator manually using `AMORA_PRODUCTION_ADMIN_BOOTSTRAP_RUNBOOK.md`. Verify the exact Auth UUID and email in the production Auth user list, then obtain explicit owner confirmation. Never use a development UUID, username-only match or guessed ID. No admin UUID belongs in a migration.
6. Apply and test the safety moderation/blocking draft after the admin predicate exists. Confirm report RLS, member A/member B isolation, admin review, private Storage access, block cleanup and unmatch behavior.
7. Only after those foundations are validated, continue with Group 5 payment lifecycle, account-deletion payment/report retention, Storage inventory/upload locks, then the JWT-verified delete-account Edge Function and frontend integration.

## Deployment gates

- [ ] Faithful isolated production-baseline test completed with no existing member/payment data exposed to disposable tests.
- [ ] All SQL is converted into timestamped production-specific migrations, dependency ordered, reviewed and rerun in isolation.
- [ ] Full production RLS/ACL/Storage actor matrix passes: anon, member A, member B, owner admin and service role.
- [ ] The intended production owner Auth identity is verified and explicitly confirmed before manual bootstrap.
- [ ] Client verification submission/rejected-resubmission cleanup and admin review UI are implemented and tested.
- [ ] Incognito filtering is tested in the disposable fixture (owner visibility, other-member invisibility and blocked new likes); repeat against the exact production policies in faithful staging.
- [ ] Moment expiry filtering/cleanup and message media/read behavior are independently validated.
- [ ] Supabase security issues/advisors are reviewed after migration on the isolated environment.
- [ ] Production owner approves the exact migration/deployment plan.

**Safety boundary:** No production SQL, admin bootstrap, Storage bucket/policy mutation, member deletion, payment, secret access or Edge Function deployment was performed during this work.

## Staff permission separation follow-up — 2026-12-17

- Added a disposable PostgreSQL test that applies the support ticket schema, owner support inbox, staff permission registry, support-only scope enforcement and immutable staff permission audit migrations.
- The test proves a support-only staff member remains non-admin, receives only the support scope, can list/reply to tickets through scoped RPCs, cannot inspect owner-only staff audit/permission controls, cannot grant access, and loses access immediately after owner revocation. Grant, reply and revocation actors are recorded in audit tables.
- Prelaunch UI keeps moderation, identity review, member lookup, payment reporting and platform health scopes disabled until their server-side tools are implemented and tested.
- GitHub Actions release validation run #197 passed all three jobs, including the staff permission assertions and the independent payment/account-deletion/Storage suite. This is disposable PostgreSQL evidence, not production staging evidence.
- Production and development Supabase projects remain unchanged. The current Free-plan lack of an isolated production-shaped branch remains the deployment blocker.
