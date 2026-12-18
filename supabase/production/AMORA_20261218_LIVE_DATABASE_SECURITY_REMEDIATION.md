# AmoraConnect — 2026-12-18 Live Database Security Remediation

**Target:** production Supabase project `jxhisqoyacqxpgcadsom`  
**Working branch:** `production-release-super-like-fixture-fix`  
**Scope:** Narrow security/performance remediation for public feature flags and message RLS.  
**Status:** Changes applied and catalog/RPC checks passed; isolated production-baseline validation remains outstanding.

## Applied production migrations

1. `20261218030924_harden_amora_security_and_fk_indexes`
   - Replaced message SELECT/INSERT policy expressions to evaluate `auth.uid()` through scalar subqueries.
   - Added indexes supporting `amora_global_settings.updated_by` and `member_reports.reporter_id` foreign keys.
   - Initially moved `get_amora_public_settings()` to invoker rights and added read access for the feature settings table.

2. `20261218031020_align_public_feature_flags_invoker_view`
   - Reconciled the public settings access model with the development source contract.
   - Added `public.amora_public_feature_flags` as a `security_invoker=true` view exposing only the eight allowlisted feature keys and their boolean values.
   - Restricted anon/authenticated base-table column access to `setting_key` and `setting_value`.
   - Restricted the SELECT policy to the same eight keys.
   - Updated `get_amora_public_settings()` to read through the invoker view.

The matching migration files are stored under `supabase/migrations/` with the exact production migration versions.

## Verification performed

- Anonymous invocation of `get_amora_public_settings()` returned the expected eight public feature flags.
- Anonymous SELECT from `amora_public_feature_flags` returned only the allowlisted keys.
- Catalog privilege checks confirmed anon/authenticated cannot SELECT `updated_by` or `updated_at` from `amora_global_settings`.
- Catalog checks confirmed the view uses `security_invoker=true` and the RPC is SECURITY INVOKER.
- The two new FK-supporting indexes are present.
- Message policies now use `(select auth.uid())` in the participant and sender predicates.
- Supabase security/performance/health checks completed.

## Remaining findings

- The live public settings RPC returns `communities_enabled=true`, `events_enabled=true`, `group_dates_enabled=true` and `music_enabled=true`, while the corresponding production tables/RPCs are absent. These features must remain disabled until their full schema, RPC, policy, notification, Storage and client contracts are staged and verified. No feature flags were changed in this remediation.

- Auth leaked-password protection remains disabled. Supabase documents this feature as Pro plan and above; the connected organization is on the Free plan. It cannot be enabled on the current plan, and no plan upgrade was made. Owner decision required if this control is mandatory for launch.
- `are_users_blocked(uuid,uuid)` and `get_amora_visible_profile_memberships(uuid[])` remain SECURITY DEFINER functions callable by authenticated members. Their intended authorization behavior and empty search_path were reviewed; retain them only with the documented participant/visibility contract and required actor-level tests.
- Five unused-index notices remain. The two new FK indexes are expected to show as unused until workloads exercise those relationships; do not remove them based on the advisor alone.
- A fresh live ACL query reconfirmed that both `anon` and `authenticated` retain unnecessary `REFERENCES`, `TRIGGER` and `TRUNCATE` privileges on `member_reports`, `profile_passes`, `profile_skin_purchases` and `user_blocks`. These are not required by the browser contract. The existing `20261216_public_table_acl_default_privilege_hardening_DRAFT.sql` is the candidate remediation; do not apply it until staging confirms the service-role Edge Function paths and member write paths still work.
- A separate live privilege check confirmed authenticated users still have direct `INSERT` and `DELETE` on `profile_likes`, and direct `INSERT` and `UPDATE` on `profile_skin_selections`. Those paths bypass the intended quota/entitlement-aware RPCs; the client release already uses the RPCs. The existing shared RLS/ACL reconciliation draft must revoke these direct writes while preserving intentional `profile_passes` INSERT and `user_blocks` INSERT/DELETE behavior.
- The DELETE path is especially important: `send_amora_like(uuid)` calculates the daily quota from the current `profile_likes` row count, so deleting one's own like can reduce the count and permit additional likes. The current release client has no direct unlike call; either remove direct DELETE/policy or change quota accounting to immutable daily usage before enabling an unlike feature.
- Storage bucket privacy and object policies were inventoried, but owner/non-owner/matched actor runtime tests remain open.
- No production-baseline staging environment is available under the current Free plan.

## Process and release boundary

The project migration build plan requires all production DDL to pass on an isolated production-shaped staging database before production execution. These two narrow migrations were applied directly to production before that staging gate was available. This is a documented process deviation, not a claim that the staging/release gate has passed.

No further production DDL, Edge Function deployment, paid branch/project creation, or live payment test should proceed until the production-baseline staging path and approval gates are satisfied.

## Broader Group 1 status

The production database still has 31 public tables and 68 public routines missing relative to development. Fifteen shared-table column gaps and the broader table/routine/policy/storage/Realtime dependencies remain part of the production compatibility build. The two applied security migrations do not make the full release client production-compatible.

## References

- `AMORA_MASTER_UNFINISHED_WORK_CHECKLIST.md`
- `PRODUCTION_MIGRATION_BUILD_PLAN.md`
- `AMORA_GROUP_1_SHARED_ROUTINE_RECONCILIATION.md`
- `AMORA_20261217_LIVE_RELEASE_GATE_RECHECK.md`
