# Group 1 — Shared Production Routine Baseline Reconciliation

Date: 2026-12-17
Projects: production jxhisqoyacqxpgcadsom; development lirnvuitsjiwpumaugev
Method: read-only catalog comparison of function identity signatures, body hashes, SECURITY DEFINER mode, search_path, owner and EXECUTE ACL, followed by full definition review of shared routines.

## Shared routine catalog

Six public routine names exist in both environments. Their exact identity signatures and role ACLs were compared. Only create_match_after_profile_like has an identical body hash. The other five hashes differ; two are semantically equivalent wrappers/formatting, while three contain intentional feature/security behavior changes that must be included in the production rollout.

## Function-by-function reconciliation

### are_users_blocked(uuid, uuid)
- Production: SECURITY DEFINER, fixed empty search_path, authenticated-only EXECUTE. Body checks auth.uid() is non-null and is one of the two supplied participants before reading user_blocks.
- Development: invoker wrapper delegates to private.are_users_blocked; the private SECURITY DEFINER helper performs the same auth.uid() participant check and reads the block table. The helper is not granted to anon.
- Assessment: architecture differs but the participant authorization invariant is preserved. Do not replace production with the wrapper unless the private schema helper and ACL are installed first. Either retain the production implementation or migrate the private helper/wrapper as an atomic dependency set.

### create_match_after_profile_like()
- Production and development: identical body hash, invoker mode, fixed empty search_path and default ACL.
- Assessment: no body change required based on this comparison. Verify trigger attachment and trigger ordering separately.

### enforce_profile_skin_membership()
- Production: legacy fixed skin allowlist and tier rank; does not support the newer luxury skin IDs, current-period expiry checks or paid Obsidian Diamond purchase entitlement.
- Development: supports the current skin catalog, checks membership period start/end, and requires a successful profile_skin_purchases row for Obsidian Diamond.
- Assessment: production would reject newer skins and does not enforce the paid-skin purchase contract. Update only after profile_skin_purchases and the final payment/entitlement lifecycle are present. Preserve owner-scoped selection writes and the existing trigger attachment.

### get_amora_public_settings()
- Production: SECURITY DEFINER reads the eight public keys from amora_global_settings; search_path is empty and EXECUTE is granted to anon, authenticated and service_role.
- Development: SECURITY INVOKER reads the security-invoker public.amora_public_feature_flags view. The view exposes only the eight allowlisted keys; column-level SELECT and RLS on the base settings table support the invoker read.
- Assessment: use the development invoker-view architecture only after installing the view, its security_invoker option, narrow base-table column grants and exact RLS policy. Do not simply flip SECURITY DEFINER to INVOKER before the view/grants/policy exist; that would break public settings reads.

### get_amora_visible_profile_memberships(uuid[])
- Production: returns active plan labels for discoverable public/member profiles. It does not apply the current maintenance/Discover feature checks, owner/admin exceptions, or incognito visibility rules.
- Development: applies maintenance and Discover feature availability; permits the caller's own profile and admin view; hides incognito profiles except where the viewer has a qualifying initiated like or match; still requires the target to be discoverable and public/member-visible for ordinary discovery.
- Assessment: this is a production privacy/feature-gating gap. The final development behavior must be reconciled into the production-specific routine after profiles.incognito_enabled, feature-flag helpers and the supporting tables are installed. The source sequence applies a visibility update and later incognito patches; preserve the final, not intermediate, definition.

### process_amora_membership_payment(text, timestamptz)
- Both environments: SECURITY DEFINER, fixed empty search_path, service_role-only EXECUTE (plus postgres owner); anon and authenticated cannot execute.
- Both bodies: lock the payment row FOR UPDATE, accept only pending payments, validate fixed KES plan amount, lock an existing active subscription, extend/activate the membership and mark the payment successful in the same transaction. A repeated successful callback returns false.
- Body hashes differ, but reviewed definitions show only formatting/whitespace differences in the relevant logic.
- Assessment: preserve the service-role-only boundary and transactional/idempotent behavior. Do not broaden grants. Separately resolve production's membership_payments.user_id ON DELETE CASCADE conflict with the approved payment-history retention rule before account-deletion rollout.

## Shared trigger routine note

enforce_profile_skin_membership is an invoker trigger function in both environments; the trigger's effective table operation and RLS/privilege context must be validated with the exact release migration sequence. create_match_after_profile_like is identical, but production trigger attachment and duplicate-notification trigger behavior still require the separate trigger/catalog reconciliation.

## Required migration order

1. Install the feature settings base table/view, column grants and invoker-safe public settings routine as a coherent unit.
2. Install incognito profile column and feature helper dependencies.
3. Install the final visible membership-label routine after feature/visibility dependencies.
4. Install profile skin purchase and entitlement structures before replacing the skin enforcement trigger function.
5. Preserve the production payment RPC's service-role-only ACL; resolve financial retention FK behavior separately.
6. Verify trigger attachments and actor-level outcomes after all prerequisite objects exist.

## Status

This is a source/catalog reconciliation report. It identifies which shared routines may be retained, which require a controlled definition update, and which dependencies must precede them. No routine, grant, trigger, policy, schema object, migration ledger or data was changed.
