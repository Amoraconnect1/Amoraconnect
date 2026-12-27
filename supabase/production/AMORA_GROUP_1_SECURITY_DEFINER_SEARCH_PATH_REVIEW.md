# Group 1 — SECURITY DEFINER, RLS and signup-trigger review

**Status:** Static source review plus read-only production catalog checks. Documentation only.
**Candidate source:** Seven ordered Group 1 migration bundles on production-release-2026-12-16.
**Production impact:** None. No production SQL, Edge Functions, settings, secrets, payments, or live member data were changed.

## 1. SECURITY DEFINER search_path findings

A static pass over the seven candidate bundles identified 81 latest-definition SECURITY DEFINER routines. Fifteen latest definitions do not use an empty search_path:

| Routine | Bundle | Current search_path |
|---|---:|---|
| create_amora_group_date | 04 | public, auth |
| respond_amora_group_date | 05 | public, auth |
| cancel_amora_group_date | 04 | public, auth |
| get_amora_group_date_roster | 04 | public, auth |
| create_amora_community | 04 | public, auth |
| join_amora_community | 04 | public, auth |
| leave_amora_community | 04 | public, auth |
| create_amora_community_post | 04 | public, auth |
| get_amora_community_member_counts | 04 | public, auth |
| create_amora_event | 04 | public, auth |
| rsvp_amora_event | 04 | public, auth |
| leave_amora_event | 04 | public, auth |
| cancel_amora_event | 04 | public, auth |
| get_amora_event_rsvp_counts | 04 | public, auth |
| amora_list_owned_storage_objects | 02 | pg_catalog, storage, public |

These are candidate-source findings, not proof that all 15 routines are currently deployed in production. Harden each to an empty search_path, explicitly qualify referenced objects, review dynamic SQL, and preserve the intended least-privilege grants.

## 2. EXECUTE privilege review — corrected

The first scan searched only for statements written as REVOKE EXECUTE and missed equivalent REVOKE ALL ON FUNCTION statements. A corrected scan found explicit least-privilege ACL statements for all 15 affected routines:

- Fourteen member-facing routines revoke all privileges from PUBLIC and anon, then grant EXECUTE to authenticated.
- amora_list_owned_storage_objects(uuid) revokes all privileges from PUBLIC, anon, and authenticated, then grants EXECUTE only to service_role.

The earlier statement that these 15 routines lacked routine-specific revokes was incorrect and is withdrawn. Effective privileges must still be verified from the final staged catalog, including inherited/default privileges and final migration order.

## 3. RLS and policy source scan

- 33 CREATE TABLE statements were found across the seven candidate bundles, representing 32 unique candidate-created public tables because profile_super_likes is declared in both bundles 01 and 02.
- All 32 unique tables have explicit ENABLE ROW LEVEL SECURITY statements.
- None has an explicit FORCE ROW LEVEL SECURITY statement.
- 71 CREATE POLICY statements were found. All five explicit UPDATE policies include both USING and WITH CHECK.
- Sixteen repeated policy-name/table pairs occur across the source sequence; each occurrence had a nearby matching DROP POLICY IF EXISTS before recreation, so the repeated declarations appear intentionally idempotent.
- No use of deprecated auth.role() was found in the candidate policies.

Three read policies intentionally expose active community listings, upcoming planned events, and music shares belonging to discoverable profiles to authenticated members. The moments-like policy relies on visibility of the associated moment row under its own RLS. Staging tests must explicitly cover pending, removed, expired, blocked, and non-discoverable content through direct reads, joins, RPCs, and Edge Functions. The public settings policy uses an explicit allowlist of public feature keys.

Ten restricted tables have no member-facing policies in these candidate bundles: amora_admins, amora_risk_flags, member_entitlement_usage, amora_profile_boosts, amora_push_subscriptions, amora_support_ticket_audit, amora_admin_activity_log, amora_admin_staff_permissions, amora_admin_staff_permission_audit, and amora_speed_date_queue. The candidate grants generally revoke client access where intended. A static scan of app.js found no direct browser .from() calls for these ten tables; this does not prove that no dynamic query path exists or that the associated RPC/Edge Function authorization is correct.

These are source-level checks only. RLS enablement does not prove that the combined policies, grants, ownership, SECURITY DEFINER paths, or bypass roles enforce the intended privacy boundaries.

## 4. Live production signup-trigger verification

Read-only production catalog checks confirmed that private.handle_new_amora_user() is the enabled AFTER INSERT trigger on auth.users, owned by postgres, SECURITY DEFINER, and configured with an empty search_path. The private schema grants no USAGE to anon, authenticated, or service_role; those roles also lack direct EXECUTE on the trigger function. This is a sound isolation boundary for direct client invocation.

The live function body validates date-of-birth text with a regex containing two literal backslashes before d. With standard_conforming_strings=on, a read-only PostgreSQL regex check confirmed that this pattern does not match a normal ISO date such as 2026-12-27. The equivalent [0-9] pattern does match. The release client uses an HTML date input and passes its date_of_birth value directly in signup metadata, so a normal ISO date is the expected input. This appears to block new registrations that supply a normal date. No live signup was attempted.

The candidate bundle contains a later corrected definition attributed to source migration 20261216072912_correct_signup_date_validation_regex.sql, using the pattern ^[0-9]{4}-[0-9]{2}-[0-9]{2}$. The production migration inventory does not include that correction. PR #13 adds a disposable regression test that extracts the corrected candidate definition, mirrors the live AFTER INSERT trigger, tests valid ISO date / under-18 / malformed date cases, and removes the temporary trigger after the focused test. GitHub Actions run #1222 passed all three jobs. This validates the candidate correction in disposable CI only; it does not fix production.

The age gate checks a self-declared date supplied by the registering client. It is not independent age verification and must not be described as verified age assurance. Any additional age-assurance process requires an approved privacy, retention, access, and deletion design.

## 5. Required hardening and staging gates

1. Correct the live signup DOB regex through a narrowly scoped, reviewed migration and verify the AFTER INSERT trigger in an isolated signup test before production deployment.
2. Harden all 15 candidate routines with empty search_path and explicitly qualified object references; review dynamic SQL.
3. Review authorization, ownership, membership checks, feature gates, row exposure, and caller roles across all 81 SECURITY DEFINER routines.
4. Verify the private trigger function remains inaccessible to direct client invocation and continues to run through the auth.users trigger.
5. Test member, unrelated member, anon, staff, owner, and service_role access as appropriate.
6. Test hidden, removed, expired, blocked, and non-discoverable content through direct table reads, joins, RPCs, and Edge Functions.
7. Rebuild the final ordered migration sequence and verify effective table, column, function, schema, and RLS privileges in the staged catalog.
8. Do not deploy until the complete sequence is tested against a production-shaped database and explicitly approved.

## Method and limitations

The candidate review concatenated the seven migration bundles in execution order and retained the latest definition for each routine name before filtering for SECURITY DEFINER and inspecting search_path. This matters because get_amora_public_settings() is later replaced as SECURITY INVOKER and is excluded from the final count. Separate text scans reviewed ACL statements, RLS enablement, policy definitions, and literal browser table calls.

These scans do not parse every PL/pgSQL control path, prove runtime exploitability, establish final effective catalog privileges, or replace staging tests. Non-empty search paths are defense-in-depth findings, not by themselves evidence of an exploitable production vulnerability.

**No production SQL, secrets, payments, or live member data were touched.**
