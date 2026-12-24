# AmoraConnect authorization foundation — live reconciliation

**Status:** Read-only production assessment and planning document. No production changes.
**Production project:** `jxhisqoyacqxpgcadsom`
**Checked:** 2026-12-24
**Branch:** `production-shaped-staging-harness`

## Confirmed live state

### Present

- `public.amora_global_settings`
- `public.amora_public_feature_flags` — view option is `security_invoker=true`; it exposes exactly the eight allowlisted boolean keys.
- `public.get_amora_public_settings()` — SECURITY INVOKER (`prosecdef=false`), empty search_path; EXECUTE granted to anon, authenticated and service_role.
- `public.are_users_blocked(uuid,uuid)` — SECURITY DEFINER, empty search_path; EXECUTE granted to authenticated. Its body requires a non-null `auth.uid()` and requires the caller to be one of the two supplied users before checking either-direction blocks.
- `public.process_amora_membership_payment(text,timestamptz)` — SECURITY DEFINER, empty search_path; EXECUTE restricted to service_role.

The live `amora_public_feature_flags` view and public settings RPC are already in the intended invoker-security shape. Older draft preconditions saying this view is absent are stale and must not be used as a live-state description.

A further read-only ACL check confirmed:
- `amora_global_settings` has table-level access only for postgres and service_role; anon/authenticated have column-level SELECT on `setting_key` and `setting_value` only.
- `amora_public_feature_flags` has `security_invoker=true`, with SELECT granted to anon, authenticated and service_role.
- Its SELECT policy exposes only the eight allowlisted keys.
- `get_amora_public_settings()` remains SECURITY INVOKER with empty search_path and EXECUTE granted to anon, authenticated and service_role.

### Absent

- `public.amora_admins`
- `public.amora_admin_staff_permissions`
- `public.verification_requests`
- `public.is_amora_admin()`
- `public.is_amora_feature_enabled(text)`
- `public.is_amora_app_available()`
- `public.is_amora_staff_scope(text)`

The four feature keys for Communities, Events, Group Dates and Music are currently true in both the settings table and public view, while the corresponding feature tables and routines are not installed in production. This is a production/client compatibility issue. The planning work does not toggle flags; client exposure must be withheld until each complete server feature slice is validated.

## Authorization helper assessment

### Admin identity

The development source `20261214204316_identity_verification_admin_review.sql` creates `amora_admins` as an Auth-user keyed table with RLS enabled and no direct anon/authenticated grants. `is_amora_admin()` is SECURITY DEFINER with empty search_path and only authenticated EXECUTE. Admin membership is provisioned separately through a trusted operator-controlled bootstrap.

Production has neither the table nor helper. The production-specific candidate `20261217_feature_flag_admin_helper_foundation_DRAFT.sql` creates the table and helper but intentionally does not seed an owner. This is the correct separation: do not guess an Auth UUID, grant admin to staff, or expose self-service admin enrollment. The admin bootstrap remains a controlled release prerequisite requiring a verified owner Auth identity.

### Feature and maintenance checks

The development source `20261215044803_feature_flag_row_level_enforcement.sql` and `20261215044829_maintenance_row_level_gate.sql` define allowlisted feature checks backed by `amora_global_settings`, then a maintenance-aware `is_amora_app_available()`. Both helpers are SECURITY DEFINER with empty search_path and are executable only by authenticated/service_role. Production currently lacks both functions.

The existing public feature-flags view is already invoker-secure and allowlisted. Do not recreate it merely to address the missing helpers. Before adding restrictive policies, preserve access to the settings path needed for maintenance banners and public configuration. Apply maintenance gates only to intended member tables and test the owner bypass and service_role path.

### Staff scope

The development source `20261215045013_support_staff_scope_enforcement.sql` depends on `amora_admin_staff_permissions`, which is absent in production. Staff scopes are not admin status. Any future staff function must check both the exact required scope and admin override as intended; staff must never gain owner/admin privileges through a broad helper.

## Block-check function: do not replace by name alone

Production's `public.are_users_blocked(uuid,uuid)` is SECURITY DEFINER but caller-scoped: it returns true only when the authenticated caller is one of the two supplied UUIDs. Its search_path is empty and its EXECUTE ACL is authenticated only.

The development branch also contains a private helper named `private.are_users_blocked` according to the existing routine-coverage checklist. That private helper is a distinct object and must not be conflated with the public caller-scoped RPC. The public production function is used by the client and by shared message RLS predicates. Do not downgrade, broaden, or replace it until all callers are mapped and the private helper's exact body and grants are verified in staging. Current live public behavior is an intentional security boundary, not evidence of a defect.

## Existing draft disposition

- `20261217_feature_flag_admin_helper_foundation_DRAFT.sql`: reconciled to create only the missing admin table and helper functions. It no longer recreates the live feature view, settings RPC, their grants, or the public settings RLS policy.
- `20261216_shared_rls_policy_reconciliation_DRAFT.sql`: remains blocked because its required admin/feature/app-availability helpers, profile incognito column, Moment expiry column, and `send_amora_like(uuid)` do not yet all exist in production.
- `20261216_direct_write_feature_maintenance_gates_DRAFT.sql`: remains blocked until the feature and maintenance helpers are installed and the target tables/columns are reconciled.

## Next safe sequence

1. Refresh the helper draft against the live invoker-secure feature view; do not replace the view unnecessarily.
2. Validate helper creation and ACLs on the disposable PostgreSQL fixture for anonymous, authenticated non-admin, verified owner-admin, and service_role actors; assert the existing view/RPC remains unchanged.
3. Keep admin seeding separate; verify the intended owner identity through the authenticated account before any production bootstrap.
4. Add staff registry and scope helpers only with their audit trail and no admin inheritance.
5. Reconcile shared-table columns and exact block helper semantics.
6. Only then build the final RLS/feature/maintenance policy wave and actor-matrix tests.

## Verification record

- Live public relations/functions enumerated by read-only catalog queries.
- Live definitions, SECURITY DEFINER flags, search_path settings, and EXECUTE ACLs inspected for the public security-sensitive functions.
- Live feature-flag rows inspected; all eight allowlisted values are present.
- Live feature view inspected; `security_invoker=true` and exact allowlist confirmed.
- Disposable CI validation run #399 completed successfully across all three jobs, including the feature/admin helper foundation, support staff separation, maintenance/feature gates, payment and Storage checks, and Edge Function type-checking.

**No production SQL, feature flags, secrets, payment settings, or deployed functions were modified.**


## Owner admin dashboard staging additions

- `20261217_feature_flag_admin_helper_foundation_DRAFT.sql` now creates only the missing `amora_admins` registry and three security-definer helper functions. It does not recreate or alter the live feature-flags view, public settings RPC, their ACLs, or the existing public settings policy.
- `20261224_admin_dashboard_core_DRAFT.sql` adds a separate private moderator-audit table (so reporter-visible rows never expose internal notes/reviewer IDs) and admin-only RPCs for listing/updating the eight allowlisted platform settings and reviewing pending/reviewing member reports.
- The staging client now exposes an Admin navigation item only after `is_amora_admin()` returns true. The dashboard uses the admin-only RPCs; it has no direct write access to `amora_global_settings` or `member_reports`.
- The first owner account is deliberately not provisioned by either migration. The owner Auth UUID must be verified out-of-band and inserted in a separate approved bootstrap step.
- Isolated CI run #558 passed the helper foundation and admin dashboard SQL assertions. This validates the draft behavior in disposable PostgreSQL only; it does not apply anything to production.
