# Group 2 — Admin and Staff RPC Authorization Review

Date: 2026-12-17
Environment: development project `lirnvuitsjiwpumaugev`
Scope: read-only body review of key administrator/staff SECURITY DEFINER functions.

## Authorization model observed

- `is_amora_admin()` checks the caller's `auth.uid()` against `public.amora_admins.user_id`.
- `get_amora_staff_access()` returns only the permission array belonging to the caller's `auth.uid()`.
- `is_amora_staff_scope(text)` accepts only a fixed allowlist of scopes and checks the caller's database-backed staff permission row.
- These checks use database tables, not user-editable profile metadata.
- The reviewed functions use an empty `search_path` and schema-qualified table/function references.

## Reviewed privileged RPCs

| RPC | Authorization observed | Additional guardrails |
|---|---|---|
| `admin_list_activity_log(integer)` | Admin only | Limit must be 1–100; newest records first. |
| `admin_list_risk_flags()` | Admin only | Returns open flags and prioritizes high severity. |
| `admin_review_member_report(uuid,text,text)` | Admin only | Status allowlist, note length limit, only pending/reviewing reports can be changed. Records reviewer and timestamp. |
| `admin_set_global_settings(jsonb)` | Admin only | JSON object, maximum eight keys, strict allowlist of boolean feature flags. |
| `admin_set_staff_permissions(uuid,text,text[])` | Admin only | Cannot grant to self; role and scopes are allowlisted; permission count bounded; duplicate scopes normalized. |
| `admin_reply_support_ticket(uuid,text,text)` | Admin or staff with `support` scope | Reply length bounded; status allowlist; ticket row locked; audit row inserted with actor and status transition. |
| `is_amora_admin()` | Caller identity from `auth.uid()` | Checks the private admin membership table. |
| `get_amora_staff_access()` | Caller identity from `auth.uid()` | Returns only the caller's permission scopes. |
| `is_amora_staff_scope(text)` | Caller identity plus allowlisted scope | Rejects unknown scopes. |

## Permission boundary

The preceding RPC permission inventory showed these functions are executable by `authenticated`, but not `anon`. Their internal authorization checks are therefore essential and were confirmed for the functions listed above.

The admin-only RPCs reviewed here do not grant access merely because a caller is signed in. Support reply is intentionally delegated to the support scope; the remaining reviewed administration operations require owner/admin membership.

## Remaining review work

- Review every remaining `admin_*` RPC, especially payment overview, verification review, risk review, staff audit, and staff revocation.
- Review member-facing SECURITY DEFINER RPCs for per-user ownership, match/participant constraints, location privacy and entitlement checks.
- Review trigger functions and confirm they are only reachable through expected table events.
- Compare the production definitions and ACLs before any production deployment.
- Add automated authorization regression tests for anonymous, ordinary member, scoped staff and owner-admin identities.

No grants, function definitions, tables, rows, or deployed functions were changed.
