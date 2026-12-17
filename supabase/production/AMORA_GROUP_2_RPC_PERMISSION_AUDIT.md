# Group 2 — Privileged RPC Execution Permission Audit

Date: 2026-12-17
Environment: development project `lirnvuitsjiwpumaugev`
Method: read-only PostgreSQL catalog inspection. No grants or function definitions were changed.

## Payment RPC verification

The payment webhook calls `public.process_amora_membership_payment(text, timestamptz)`.

Verified properties:
- Function is `SECURITY DEFINER` with an empty search path.
- It locks the payment row using `FOR UPDATE`.
- It accepts only pending payment records and validates the plan's fixed KES amount.
- It updates or creates the subscription and marks the payment successful in the same transaction.
- Execute privileges are limited to `postgres` and `service_role`.
- `anon` and `authenticated` cannot execute it.

This is the expected boundary for a payment-activation RPC called by the trusted webhook. Do not broaden its execute grants.

## Public settings RPC verification

`public.get_amora_public_settings()` is a non-`SECURITY DEFINER` stable SQL function with an empty search path. It returns only public feature/maintenance flags. Execute is granted to `anon`, `authenticated`, and `service_role`. This is consistent with the payment initializer and push sender reading platform availability flags. Keep returned fields non-sensitive.

## Development SECURITY DEFINER inventory

Catalog inspection found 60 public SECURITY DEFINER functions. Execute privilege checks found:
- Most member-facing RPCs are executable by `authenticated`, not `anon`.
- Admin/staff RPCs are not executable by `anon`; they are exposed to `authenticated` and must enforce admin/staff authorization internally.
- Internal trigger/helper functions are not executable by `anon` or `authenticated`.
- `process_amora_membership_payment` is service-role-only.
- `amora_list_owned_storage_objects(uuid)` is service-role-only.
- `is_amora_username_available(text)` is executable by `anon` and `authenticated`, which is a plausible public availability-check use case and should return no private profile details.
- `get_amora_public_settings()` is intentionally public but is not SECURITY DEFINER.

## Important review boundary

An execute grant to `authenticated` is not, by itself, proof that an RPC is safe. Every SECURITY DEFINER function must still be checked for:
- explicit `auth.uid()` ownership/participant checks where user data is involved;
- admin/staff authorization against trusted database state, not user-editable metadata;
- fixed/validated search paths and schema-qualified object references;
- strict argument validation and bounded result sets;
- no unintended data leakage or privilege escalation.

The catalog permission scan is a useful first filter, not a substitute for reviewing each function body. The next security pass should prioritize all `admin_*` functions, membership/entitlement functions, profile visibility and location functions, messaging and match functions, and community/event/group-date RPCs.

## No-policy table implications

The privileged RPC inventory provides evidence that some tables with no direct policies are intended to be accessed through narrow database functions or triggers. In particular, the server-only payment activation path is properly restricted. Do not add broad table policies simply because the table has no direct policy; verify the exact RPC/trigger path first.

## Next steps

1. Review the full bodies of admin/staff SECURITY DEFINER functions and their helper predicates.
2. Review member-facing SECURITY DEFINER functions in feature batches and document authorization invariants.
3. Trace triggers for audit/risk tables and confirm trigger functions cannot be called directly by members.
4. Compare production function definitions and ACLs before proposing any production migration.
5. Add regression checks for forbidden `anon` execution and service-only payment processing.

No schema, data, grants, function definitions, Auth settings, secrets, or deployed functions were changed.
