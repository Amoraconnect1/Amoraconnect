# Group 1 — SECURITY DEFINER search_path review

**Status:** Static hardening finding; documentation only.  
**Reviewed branch:** `production-release-2026-12-16`  
**Candidate SQL:** `supabase/production/drafts/20261216_candidate_bundle_01_DRAFT.sql` through `07_DRAFT.sql`  
**Production impact:** None. No SQL was executed and no production object was changed.

## Finding: non-empty search paths

A static pass over the seven ordered candidate bundles identified 81 latest-definition `SECURITY DEFINER` routines. Fifteen latest definitions do not use an empty `search_path`.

Fourteen routines use `search_path = public, auth` (or equivalent). One helper uses `search_path = pg_catalog, storage, public`.

| Routine | Bundle | Current search_path |
|---|---:|---|
| `create_amora_group_date` | 04 | `public, auth` |
| `respond_amora_group_date` | 05 | `public, auth` |
| `cancel_amora_group_date` | 04 | `public, auth` |
| `get_amora_group_date_roster` | 04 | `public, auth` |
| `create_amora_community` | 04 | `public, auth` |
| `join_amora_community` | 04 | `public, auth` |
| `leave_amora_community` | 04 | `public, auth` |
| `create_amora_community_post` | 04 | `public, auth` |
| `get_amora_community_member_counts` | 04 | `public, auth` |
| `create_amora_event` | 04 | `public, auth` |
| `rsvp_amora_event` | 04 | `public, auth` |
| `leave_amora_event` | 04 | `public, auth` |
| `cancel_amora_event` | 04 | `public, auth` |
| `get_amora_event_rsvp_counts` | 04 | `public, auth` |
| `amora_list_owned_storage_objects` | 02 | `pg_catalog, storage, public` |

This is a candidate-source finding, not evidence that these functions currently exist in production. The source definitions are staged candidates and must not be deployed as-is.

## EXECUTE privilege review — correction

The first pass searched only for statements written as `REVOKE EXECUTE` and therefore missed equivalent `REVOKE ALL ON FUNCTION` statements. A corrected scan of all seven bundles found explicit least-privilege ACL statements for all 15 routines:

- The 14 member-facing routines revoke all privileges from `PUBLIC` and `anon`, then grant `EXECUTE` to `authenticated`.
- `amora_list_owned_storage_objects(uuid)` revokes all privileges from `PUBLIC`, `anon`, and `authenticated`, then grants `EXECUTE` only to `service_role`.

**The earlier statement that these 15 routines lacked routine-specific revokes was incorrect and is withdrawn.** This static source check is not a substitute for checking effective privileges in the final staging catalog, including inherited/default privileges and the final applied migration order.

## Signup age-gate limitation

The latest candidate signup trigger validates a date of birth supplied in `new.raw_user_meta_data` and rejects dates that indicate an age under 18. This is a self-declared value supplied by the registering client, not independent age verification; a user can submit a different date. It is suitable only as a self-attested minimum-age gate and must not be described as verified age assurance. Before launch, the owner must decide whether to require an additional age-assurance process appropriate to the markets served, and the product/privacy/legal requirements should be reviewed. Do not collect identity documents or sensitive age-verification data without an approved retention, access, and deletion design.

## Live production signup-trigger verification

A read-only check of production confirmed that `private.handle_new_amora_user()` is the enabled `auth.users` insert trigger, owned by `postgres`, SECURITY DEFINER, and configured with an empty search_path. Production grants no schema USAGE on `private` to `anon`, `authenticated`, or `service_role`; those roles also lack direct EXECUTE on the trigger function. This is a sound isolation boundary for direct client invocation.

However, the live function body still validates date-of-birth text with the double-backslash pattern `^\\\\d{4}-\\\\d{2}-\\\\d{2}# Group 1 — SECURITY DEFINER search_path review

**Status:** Static hardening finding; documentation only.  
**Reviewed branch:** `production-release-2026-12-16`  
**Candidate SQL:** `supabase/production/drafts/20261216_candidate_bundle_01_DRAFT.sql` through `07_DRAFT.sql`  
**Production impact:** None. No SQL was executed and no production object was changed.

## Finding: non-empty search paths

A static pass over the seven ordered candidate bundles identified 81 latest-definition `SECURITY DEFINER` routines. Fifteen latest definitions do not use an empty `search_path`.

Fourteen routines use `search_path = public, auth` (or equivalent). One helper uses `search_path = pg_catalog, storage, public`.

| Routine | Bundle | Current search_path |
|---|---:|---|
| `create_amora_group_date` | 04 | `public, auth` |
| `respond_amora_group_date` | 05 | `public, auth` |
| `cancel_amora_group_date` | 04 | `public, auth` |
| `get_amora_group_date_roster` | 04 | `public, auth` |
| `create_amora_community` | 04 | `public, auth` |
| `join_amora_community` | 04 | `public, auth` |
| `leave_amora_community` | 04 | `public, auth` |
| `create_amora_community_post` | 04 | `public, auth` |
| `get_amora_community_member_counts` | 04 | `public, auth` |
| `create_amora_event` | 04 | `public, auth` |
| `rsvp_amora_event` | 04 | `public, auth` |
| `leave_amora_event` | 04 | `public, auth` |
| `cancel_amora_event` | 04 | `public, auth` |
| `get_amora_event_rsvp_counts` | 04 | `public, auth` |
| `amora_list_owned_storage_objects` | 02 | `pg_catalog, storage, public` |

This is a candidate-source finding, not evidence that these functions currently exist in production. The source definitions are staged candidates and must not be deployed as-is.

## EXECUTE privilege review — correction

The first pass searched only for statements written as `REVOKE EXECUTE` and therefore missed equivalent `REVOKE ALL ON FUNCTION` statements. A corrected scan of all seven bundles found explicit least-privilege ACL statements for all 15 routines:

- The 14 member-facing routines revoke all privileges from `PUBLIC` and `anon`, then grant `EXECUTE` to `authenticated`.
- `amora_list_owned_storage_objects(uuid)` revokes all privileges from `PUBLIC`, `anon`, and `authenticated`, then grants `EXECUTE` only to `service_role`.

**The earlier statement that these 15 routines lacked routine-specific revokes was incorrect and is withdrawn.** This static source check is not a substitute for checking effective privileges in the final staging catalog, including inherited/default privileges and the final applied migration order.

## Signup age-gate limitation

The latest candidate signup trigger validates a date of birth supplied in `new.raw_user_meta_data` and rejects dates that indicate an age under 18. This is a self-declared value supplied by the registering client, not independent age verification; a user can submit a different date. It is suitable only as a self-attested minimum-age gate and must not be described as verified age assurance. Before launch, the owner must decide whether to require an additional age-assurance process appropriate to the markets served, and the product/privacy/legal requirements should be reviewed. Do not collect identity documents or sensitive age-verification data without an approved retention, access, and deletion design.

. On the live PostgreSQL setting `standard_conforming_strings=on`, a read-only regex check confirmed that this pattern does not match a normal ISO date such as `2026-12-27`; the equivalent single-backslash or `[0-9]` pattern does. Because the trigger is enabled on `auth.users`, this appears to block new registrations that supply a normal date. No live signup was attempted.

The candidate bundle includes a later corrective source migration, `20261216072912_correct_signup_date_validation_regex.sql`, which uses `^[0-9]{4}-[0-9]{2}-[0-9]{2}# Group 1 — SECURITY DEFINER search_path review

**Status:** Static hardening finding; documentation only.  
**Reviewed branch:** `production-release-2026-12-16`  
**Candidate SQL:** `supabase/production/drafts/20261216_candidate_bundle_01_DRAFT.sql` through `07_DRAFT.sql`  
**Production impact:** None. No SQL was executed and no production object was changed.

## Finding: non-empty search paths

A static pass over the seven ordered candidate bundles identified 81 latest-definition `SECURITY DEFINER` routines. Fifteen latest definitions do not use an empty `search_path`.

Fourteen routines use `search_path = public, auth` (or equivalent). One helper uses `search_path = pg_catalog, storage, public`.

| Routine | Bundle | Current search_path |
|---|---:|---|
| `create_amora_group_date` | 04 | `public, auth` |
| `respond_amora_group_date` | 05 | `public, auth` |
| `cancel_amora_group_date` | 04 | `public, auth` |
| `get_amora_group_date_roster` | 04 | `public, auth` |
| `create_amora_community` | 04 | `public, auth` |
| `join_amora_community` | 04 | `public, auth` |
| `leave_amora_community` | 04 | `public, auth` |
| `create_amora_community_post` | 04 | `public, auth` |
| `get_amora_community_member_counts` | 04 | `public, auth` |
| `create_amora_event` | 04 | `public, auth` |
| `rsvp_amora_event` | 04 | `public, auth` |
| `leave_amora_event` | 04 | `public, auth` |
| `cancel_amora_event` | 04 | `public, auth` |
| `get_amora_event_rsvp_counts` | 04 | `public, auth` |
| `amora_list_owned_storage_objects` | 02 | `pg_catalog, storage, public` |

This is a candidate-source finding, not evidence that these functions currently exist in production. The source definitions are staged candidates and must not be deployed as-is.

## EXECUTE privilege review — correction

The first pass searched only for statements written as `REVOKE EXECUTE` and therefore missed equivalent `REVOKE ALL ON FUNCTION` statements. A corrected scan of all seven bundles found explicit least-privilege ACL statements for all 15 routines:

- The 14 member-facing routines revoke all privileges from `PUBLIC` and `anon`, then grant `EXECUTE` to `authenticated`.
- `amora_list_owned_storage_objects(uuid)` revokes all privileges from `PUBLIC`, `anon`, and `authenticated`, then grants `EXECUTE` only to `service_role`.

**The earlier statement that these 15 routines lacked routine-specific revokes was incorrect and is withdrawn.** This static source check is not a substitute for checking effective privileges in the final staging catalog, including inherited/default privileges and the final applied migration order.

## Signup age-gate limitation

The latest candidate signup trigger validates a date of birth supplied in `new.raw_user_meta_data` and rejects dates that indicate an age under 18. This is a self-declared value supplied by the registering client, not independent age verification; a user can submit a different date. It is suitable only as a self-attested minimum-age gate and must not be described as verified age assurance. Before launch, the owner must decide whether to require an additional age-assurance process appropriate to the markets served, and the product/privacy/legal requirements should be reviewed. Do not collect identity documents or sensitive age-verification data without an approved retention, access, and deletion design.

. The production migration inventory does not include that migration. Stage the exact corrected trigger function with a signup actor test before any production change; do not apply the bundle blindly. The age gate remains self-declared and is not independent age verification.

## Candidate table RLS coverage

A static scan of the seven bundles found 33 `CREATE TABLE` statements representing 32 unique candidate-created public tables (because `profile_super_likes` is declared in both bundles 01 and 02). All 32 unique tables have an explicit `ALTER TABLE ... ENABLE ROW LEVEL SECURITY` statement in the candidate sequence. No candidate-created table has an explicit `FORCE ROW LEVEL SECURITY` statement. This confirms presence of RLS enablement in source only; it does not prove that the final policies are restrictive, that table grants are least-privilege, or that owners/SECURITY DEFINER functions cannot bypass the policies. Effective RLS, grants, policies, and actor access still require final catalog and staging tests.

## Client access to restricted tables

A static scan of the current `amora-prelaunch` `app.js` found no direct Supabase `.from(...)` calls for the ten candidate tables that have no explicit member-facing policies in the candidate bundles: `amora_admins`, `amora_risk_flags`, `member_entitlement_usage`, `amora_profile_boosts`, `amora_push_subscriptions`, `amora_support_ticket_audit`, `amora_admin_activity_log`, `amora_admin_staff_permissions`, `amora_admin_staff_permission_audit`, and `amora_speed_date_queue`. The app appears to use RPC/Edge Function paths rather than direct browser table access for these records. This is a static literal-call scan only; it does not prove that no dynamic query path exists or that the RPC/Edge Function authorization is correct.

## RLS policy static review

A static scan found 71 `CREATE POLICY` statements across the seven candidate bundles. All five explicit `UPDATE` policies include both `USING` and `WITH CHECK`; no use of deprecated `auth.role()` was found. Sixteen repeated policy-name/table pairs were found across the source sequence, and every occurrence in the scan had a nearby matching `DROP POLICY IF EXISTS` before recreation, so the duplicate declarations appear intentionally idempotent rather than immediate duplicate-name failures. This remains a text-level check; final policy definitions and their combined permissive/restrictive behavior must be verified from the staged catalog.

Three read policies intentionally expose currently active community listings, upcoming planned events, and music shares belonging to discoverable profiles to authenticated members. The moments-like policy checks for a moment row visible under the moments table's own RLS, but staging tests should explicitly verify pending, removed, expired, blocked, and non-discoverable content is not exposed through joins or RPCs. The public settings policy is restricted to an explicit allowlist of public feature keys.

## Authorization and object-access review

A targeted static review of the affected function bodies found identity/ownership or membership checks on the principal mutating and roster-access operations: group-date creation/cancellation/response/roster, community creation/join/leave/posting, event creation/RSVP/leave/cancellation, and the storage helper's service-role claim check. Count helpers require a non-null authenticated identity and return aggregate counts. This is a source-level review only; it does not prove runtime behavior or replace actor-matrix tests.

A broader ACL scan across the 81 latest `SECURITY DEFINER` definitions found explicit `REVOKE` statements for 80 routines. The one exception is `private.handle_new_amora_user()`, a trigger function attached to `auth.users`; no routine-specific revoke was found in the candidate bundles. Because it resides in the `private` schema and is invoked by a database trigger, this is not by itself evidence that clients can call it. Before staging sign-off, verify that `anon` and `authenticated` lack `USAGE` on `private`, and explicitly revoke function execution from `PUBLIC`, `anon`, and `authenticated` for defense in depth. Trigger execution should continue to work after this revoke because PostgreSQL does not require the triggering role to have direct EXECUTE privilege when the trigger fires.

## Required remediation before staging sign-off

1. Rewrite each of the 15 affected `SECURITY DEFINER` definitions with `SET search_path = ''`.
2. Schema-qualify all referenced objects and helpers, including `auth.uid()`, `storage.objects`, `public.*`, and built-ins where needed.
3. Review dynamic SQL separately; safely quote identifiers and restrict them to intended schemas.
4. Preserve and verify the existing least-privilege ACLs: authenticated-only for the 14 member-facing routines; service-role-only for the storage-object helper.
5. Review authorization, ownership/membership checks, feature gates, row exposure, and caller roles across all 81 routines.
6. Explicitly lock down `private.handle_new_amora_user()` and verify the `private` schema ACL.
7. Re-run a catalog audit on the final staged schema to confirm function configuration and effective EXECUTE privileges.

## Release gate

- [ ] Correct all 15 definitions in candidate source.
- [ ] Review all 81 `SECURITY DEFINER` routines for authorization and least-privilege EXECUTE grants.
- [ ] Staging tests cover member, unrelated member, anon, staff, owner, and service-role access as appropriate.
- [ ] Review Supabase security advisors after staging application.
- [ ] Do not roll out until the full sequence is tested against a production-shaped database and explicitly approved.

## Method and limitations

The review concatenated the seven candidate bundles in execution order and retained the latest definition for each routine name before filtering for `SECURITY DEFINER` and inspecting `SET search_path`. This matters because `get_amora_public_settings()` is later replaced as `SECURITY INVOKER` and is therefore excluded from the final count. A separate corrected text scan checked ACL statements for each of the 15 affected routines. These are static source scans. They do not parse PL/pgSQL, prove runtime exploitability, establish effective catalog privileges, or replace staging tests.

The non-empty paths should be hardened to an empty path with all objects explicitly qualified. This is defense in depth against object-name resolution through schemas that may be writable or become writable under future grants; this finding alone is not evidence of an exploitable production vulnerability.

**No production SQL, secrets, payments, or live member data were touched.**
