# Group 1 — SECURITY DEFINER search_path review

**Status:** Static review finding; documentation only.  
**Reviewed branch:** `production-release-2026-12-16`  
**Candidate SQL:** `supabase/production/drafts/20261216_candidate_bundle_01_DRAFT.sql` through `07_DRAFT.sql`  
**Production impact:** None. No SQL was executed and no production object was changed.

## Finding

A static pass over the seven ordered candidate bundles identified 82 latest-definition `SECURITY DEFINER` routines. Fifteen latest definitions do not use an empty `search_path`.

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

## EXECUTE privilege finding

A second static pass searched all seven bundles for routine-specific `REVOKE EXECUTE` statements. No matching revoke was found for these 15 routines. The candidate source contains explicit grants to `authenticated` for the 14 member-facing routines and to `service_role` for `amora_list_owned_storage_objects`, but a grant to an intended role does not remove PostgreSQL's default `EXECUTE` grant to `PUBLIC`. Unless a verified default-privilege rule or later revoke outside these bundles changes the result, these functions may remain callable by `anon` through `PUBLIC` inheritance. This must be confirmed from the final staging catalog, not assumed from the grant lines.

Required correction: add explicit routine-specific revokes from `PUBLIC`, `anon`, and `authenticated` before granting only the intended caller role(s). For the storage-object enumeration helper, verify it is service-role-only. For member-facing functions, grant authenticated only after reviewing their internal authorization checks.

## Required remediation before staging sign-off

1. Rewrite each affected `SECURITY DEFINER` function with `SET search_path = ''`.
2. Schema-qualify every referenced object and helper, including `auth.uid()`, `storage.objects`, `public.*`, and built-ins where needed.
3. Review dynamic SQL separately; safely quote identifiers and restrict them to intended schemas.
4. For every public-schema `SECURITY DEFINER` routine, explicitly revoke default `EXECUTE` from `PUBLIC`, `anon`, and `authenticated`; grant only intended roles. The 15 functions listed above currently have no matching routine-specific revoke in the seven candidate bundles.
5. Verify authorization, ownership/membership checks, feature gates, row exposure, and caller roles.
6. Re-run a catalog audit on the final staged schema to confirm function configuration and effective EXECUTE privileges.

## Release gate

- [ ] Correct all 15 definitions in candidate source.
- [ ] Review all 82 `SECURITY DEFINER` routines for authorization and least-privilege EXECUTE grants.
- [ ] Staging tests cover member, unrelated member, anon, staff, owner, and service-role access as appropriate.
- [ ] Review Supabase security advisors after staging application.
- [ ] Do not roll out until the full sequence is tested against a production-shaped database and explicitly approved.

## Method and limitations

The review concatenated the seven candidate bundles in execution order and retained the latest definition for each routine name, then inspected the function header for `SECURITY DEFINER` and `SET search_path`. This is a static text scan. It does not parse PL/pgSQL, prove runtime exploitability, inspect all effective grants, or replace catalog review on staging.

The 14 `public, auth` paths are a clear hardening requirement because exposed schemas should not be on a privileged function's resolution path. The storage helper's `pg_catalog, storage, public` path also needs correction and full body review.

**No production SQL, secrets, payments, or live member data were touched.**
