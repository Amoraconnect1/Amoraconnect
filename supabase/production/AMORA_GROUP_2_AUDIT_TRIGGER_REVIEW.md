# Group 2 — Audit and Risk Trigger Review

Date: 2026-12-17
Environment: development project `lirnvuitsjiwpumaugev`
Method: read-only trigger catalog and trigger-function definition review.

## Trigger inventory verified

| Source table | Trigger events | Target effect |
|---|---|---|
| `member_reports` | AFTER INSERT | Calls `capture_amora_report_risk_signal()`; creates/updates open risk flags for underage concerns or multiple independent reports. |
| `amora_admin_staff_permissions` | AFTER INSERT, UPDATE, DELETE | Calls `capture_amora_staff_permission_change()`; appends a staff permission audit record. |
| `amora_support_ticket_audit` | AFTER INSERT | Calls `capture_amora_support_admin_activity()`; appends an admin activity log record. |

## Trigger function behavior

- Report risk capture counts distinct reporters for the reported account over the preceding 24 hours. Underage reports create a high-severity signal. Three or more distinct reporters create a multiple-report signal, with severity increased for five or more. An existing open signal is updated rather than duplicated.
- Staff permission audit records grant, update and revoke actions, target user, actor from `auth.uid()`, role and permission scopes.
- Support activity copies the ticket audit actor/action/status transition into the admin activity log.
- The reviewed trigger functions use `SECURITY DEFINER`, an empty search path, and schema-qualified references. They are trigger functions, not general member-facing RPC entry points.

## No-policy table relationship

This confirms the following no-direct-policy tables are populated through controlled trigger paths:
- `amora_risk_flags` via new member reports;
- `amora_admin_staff_permission_audit` via staff permission changes;
- `amora_admin_activity_log` via support-ticket audit insertion.

The source operations are themselves guarded by reviewed admin RPCs or the member-report flow. Keep these audit/signal tables non-public and do not add generic member CRUD policies.

## Remaining validation

- Confirm the production project has matching triggers and function bodies before migration.
- Add integration tests proving report thresholds, deduplication of open risk signals, staff grant/update/revoke audit capture, and support activity capture.
- Verify audit retention and account-deletion behavior so these records are not unintentionally removed.
- Review trigger ownership and function execute ACLs as part of the final production migration check.

No trigger, function, row, policy, grant or production object was changed.
