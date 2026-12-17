# Group 2 — Remaining Admin RPC Review

Date: 2026-12-17
Environment: development project `lirnvuitsjiwpumaugev`
Method: read-only review of function definitions. No database changes.

## Reviewed functions and controls

| RPC | Authorization | Additional controls / notes |
|---|---|---|
| `admin_get_global_settings()` | Owner/admin only | Reads platform settings through a privileged function. |
| `admin_get_payment_overview()` | Admin only | Returns KES totals/counts and up to 25 recent payment summaries. No raw provider secret or payment instrument data is returned. |
| `admin_list_member_reports()` | Admin only | Limits results to pending/reviewing reports and joins reporter/reported display identities. |
| `admin_list_staff_permission_audit(integer)` | Owner/admin only | Limit bounded to 1–100. |
| `admin_list_staff_permissions()` | Owner/admin only | Returns staff role and permission assignments. |
| `admin_list_support_tickets(text)` | Admin or support-scope staff | Status allowlist; result capped at 100. |
| `admin_list_verification_requests()` | Admin only | Returns pending requests and selfie storage paths for review. Storage object access must independently remain protected. |
| `admin_review_risk_flag(uuid,text,text)` | Admin only | Decision allowlist; note length bounded; only open flags can be reviewed; reviewer identity is recorded. |
| `admin_review_verification_request(uuid,text,text)` | Admin only | Decision allowlist; note length bounded; only pending requests can be reviewed; updates the member's verified flag in the same function transaction. |
| `admin_revoke_staff_permissions(uuid)` | Owner/admin only | Requires a target user ID and removes that user's staff permission row. |

All reviewed functions use an empty search path and schema-qualified references. Their database ACLs were previously confirmed to exclude `anon`.

## Follow-up security checks

1. Verify the verification selfie Storage bucket is private and that object access is restricted to the owner and authorized verification reviewers. Returning a storage path is not itself authorization to read the object.
2. Confirm the UI limits payment overview access to the owner/admin dashboard; the RPC itself enforces admin membership.
3. Confirm staff support views expose only the ticket fields required for support and never payment, verification selfie, or private safety data.
4. Confirm risk-flag review and verification decisions generate the expected audit records/triggers.
5. Review account-deletion cleanup against retained payment records and support/audit requirements.

No function, table, row, grant, Storage policy, secret, or deployed Edge Function was changed.
