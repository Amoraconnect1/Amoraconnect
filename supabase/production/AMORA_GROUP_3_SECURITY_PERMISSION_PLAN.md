# AmoraConnect Group 3 — Security and Permissions Work Map

**Prepared:** 2026-12-17  
**Status:** Security implementation drafts and source hardening prepared; isolated rehearsal, actor/role tests and owner-only settings remain for the final testing/release phase. Nothing in this group has been applied to production.

## Security objectives

- No API role receives unnecessary TRUNCATE, TRIGGER, REFERENCES or MAINTAIN privileges.
- Member-visible rows are protected by RLS with explicit owner/participant checks.
- SECURITY DEFINER functions use a fixed search_path, validate the caller and have narrow EXECUTE grants.
- Sensitive actions (likes, skin selection, payments, verification review, admin actions) cannot be performed by bypassing their trusted RPC/Edge Function.
- Private identity, chat and verification media remain private and owner/participant-scoped.
- Admin access comes from the trusted database allowlist and scoped staff permissions, never user-editable metadata.
- Blocking and unmatching immediately prevent further participant access.

## Confirmed production security gaps

| Area | Production finding | Planned implementation |
|---|---|---|
| API table ACLs | Residual REFERENCES/TRIGGER/TRUNCATE for anon/authenticated on reports, passes, skin purchases and blocks; broad service_role grants also present; PostgreSQL 17 MAINTAIN is included in the hardening allowlist | `20261217_api_role_privilege_hardening_DRAFT.sql` |
| Likes | Direct authenticated INSERT on profile_likes | Revoke direct INSERT/DELETE; use `send_amora_like(uuid)` and trusted block/unmatch cleanup |
| Skin selections | Direct member write grants remain | Revoke INSERT/UPDATE/DELETE; use `select_amora_profile_skin(text)` |
| Profiles | Older discoverable-profile policy; missing incognito field in production | Apply canonical self/admin/discover/incognito policy after schema and helper prerequisites |
| Messages | Participant/block policies need final exact expression reconciliation | Preserve match participant, sender ownership and mutual-block checks |
| Reports | Member SELECT/INSERT table grants missing despite RLS policies; moderation review columns absent | Add reviewed columns, narrow grants, admin-only RPCs |
| Blocks | Existing member policies but no trigger to remove mutual likes/match | Add transactional cleanup trigger and secure unmatch RPC |
| Public settings | Existing public SECURITY DEFINER wrappers are too broad; service_role has broad direct table privileges | Replace with invoker wrapper and allowlisted view; revoke all direct table privileges from service_role and grant only allowlisted column SELECT |
| Block helper | Public SECURITY DEFINER helper lacks participant boundary | Private SECURITY DEFINER helper plus public SECURITY INVOKER wrapper |
| Identity verification | Admin allowlist, verification requests and private selfie bucket absent in production | Install after profile foundation; provision owner separately |
| Storage | chat-media, profile-media and verification-selfies absent in production | Create only with reviewed privacy and object ownership policies |
| Admin | No production owner identity provisioned | Resolve trusted owner UUID out-of-band before enabling admin operations |

## Production default-privilege finding (read-only, 2026-12-17)

A direct catalog query confirmed:
- All 18 current `public` base tables are owned by `postgres`.
- `pg_default_acl` for `postgres` in `public` grants `TRUNCATE`, `REFERENCES`, `TRIGGER`, and `MAINTAIN` (`Dxtm`) to `anon`, `authenticated`, and `service_role` on future tables.
- `supabase_admin` has a separate, broader default ACL for public tables/functions/sequences. Supabase reserves that role's defaults; `postgres` cannot alter them.
- The connected read-only SQL session ran as `postgres`.

**Decision:** Run the default-privilege hardening migration as `postgres`, matching current public table ownership and migration execution. Do not create Amora application tables as `supabase_admin`. If an object is ever created under another owner, revoke its API-role grants explicitly after creation and verify the effective ACL. This limitation is recorded in `20261216_public_table_acl_default_privilege_hardening_DRAFT.sql` (commit `987fd92`).

## Live production Security Advisor baseline (read-only, 2026-12-17)

The production Security Advisor currently reports:
- `get_amora_public_settings()` callable by anon/authenticated as SECURITY DEFINER.
- `are_users_blocked(uuid,uuid)` callable by authenticated as SECURITY DEFINER.
- `get_amora_visible_profile_memberships(uuid[])` callable by authenticated as SECURITY DEFINER.
- `public.amora_global_settings` has RLS enabled with no policy.
- Leaked-password protection is disabled in Auth.

**Draft remediation:** `existing_routine_reconciliation_DRAFT.sql` changes the public settings and block-check endpoints to SECURITY INVOKER wrappers. Candidate bundle 05 now moves the membership/skin metadata SECURITY DEFINER implementations into the non-exposed `private` schema and keeps authenticated SECURITY INVOKER public wrappers (commit `4ec463a`). The public settings allowlist policy/view is created by the routine reconciliation draft.

**Intentional exception:** The private membership/skin helpers still need SECURITY DEFINER internally to read subscription rows while enforcing app/Discover state, public/member visibility, incognito liked/matched exceptions, and two-way blocks. They are not public-schema RPCs; their EXECUTE ACL is limited to authenticated callers and their public wrappers are invoker-secure.

**Open owner setting:** Leaked-password protection is an Auth dashboard setting, not a SQL migration. It remains disabled in production and must be explicitly enabled/verified during the final security settings review.

The routine reconciliation draft also rejects null or identical block-check UUIDs, revokes direct EXECUTE from service_role on the block helper/wrapper, and leaves `service_role` with only column-level SELECT on `amora_global_settings`; admin writes remain inside the owner-checked SECURITY DEFINER RPC.

## Trusted admin predicate hardening

Candidate bundle 01 now stores the SECURITY DEFINER implementation as `private.is_amora_admin()` and exposes only a SECURITY INVOKER `public.is_amora_admin()` wrapper. The private helper and public wrapper are executable by authenticated members only; the `amora_admins` table has no API-role grants. This preserves the existing RPC/RLS call contract while keeping the elevated table lookup out of the public schema (commit `f076485`).

The Group 3 identity-verification follow-up now preflights and reuses this shared admin foundation instead of recreating the table/helper. It is limited to verification request/storage owner-cleanup and admin-read hardening (commit `a23ce51`).

The shared RLS draft now also applies the app-availability and Discover gates to the direct `profile_passes` INSERT contract. Direct `profile_likes` INSERT and DELETE are both revoked; the only like creation path is the quota/block/visibility-aware RPC, and deletion is handled by block/unmatch workflows.

The shared RLS draft now reapplies the five matched-call/typing/message-update Realtime policies with `public.is_amora_app_available()` in addition to participant and two-way-block checks. This closes the gap where an existing Realtime topic could continue during maintenance even though public-table access was gated. It also redefines Speed Dating session reads and Realtime signals to enforce Discover/maintenance state and the participant-scoped two-way-block helper. The block trigger cancels active/awaiting Speed Dating sessions, while the status/decision RPCs now enforce app availability, Discover state and block state.

The shared RLS draft now constrains profile gallery rows to the member's own `profile-media` folder, requires `public_url IS NULL`, and constrains voice-intro paths to the owner's folder. The private bucket's SELECT policy exposes only objects referenced by a visible gallery row or visible voice-intro row (plus the owner's own files); the profile RLS policy carries incognito/block visibility into Storage.

## Edge-function security follow-ups

- TURN credentials now require a verified member plus a current conversation/match participant relationship, no two-way block, app availability and a 10-per-five-minute per-user quota. Source and SQL draft are committed but not deployed; client call integration remains open.
- Push endpoint ownership is now saved atomically through a service-role-only RPC. The previous lookup-then-upsert race could reassign a device endpoint under concurrent claims. The source and SQL draft are committed but not deployed.
- Both functions retain gateway JWT verification. No Edge Function deployment or secret-value inspection was performed.

## Ordered security implementation

1. **Privilege baseline:** revoke API-role TRUNCATE/TRIGGER/REFERENCES/MAINTAIN; route both like insertion and deletion through server-side workflows while preserving the current direct profile_passes INSERT contract.
2. **Routine hardening:** private participant-scoped block helper; SECURITY INVOKER public wrapper; invoker-secure public settings view/RPC.
3. **Schema prerequisites:** shared profile/message/Moment/report fields and trusted admin allowlist foundation.
4. **RLS reconciliation:** one canonical profile visibility policy; matched/blocked messaging; approved/active Moment/comment/like visibility with two-way block checks; owner/admin payment visibility; direct write revocations.
5. **Safety workflow:** report grants and admin review RPCs; block cleanup; unmatch ownership checks.
6. **Verification workflow:** private selfie storage, owner cleanup, admin-only review, protected verification flag.
7. **Storage/Realtime:** private chat media, owner-only upload/delete and referenced-object-only profile media reads, verification selfie restrictions, participant/block-scoped call topics, and maintenance-mode gating for call/typing/message-update topics.
8. **Client compatibility:** ensure UI uses the intended RPCs and no stale direct writes remain.

## Draft inventory and dependencies

- `20261217_api_role_privilege_hardening_DRAFT.sql`: requires existing like and skin-selection RPCs; preserves pass INSERT.
- `20261216_public_table_acl_default_privilege_hardening_DRAFT.sql`: run as `postgres`; revokes residual anon table access, current special API-role privileges, and postgres-owned future-table defaults. It cannot change Supabase-reserved `supabase_admin` defaults.
- `20261216_existing_routine_reconciliation_DRAFT.sql`: requires `user_blocks`, `amora_global_settings`, and current public RPC signatures.
- `20261216_shared_rls_policy_reconciliation_DRAFT.sql`: requires `incognito_enabled`, `moments.expires_at`, admin/app/feature/block helpers and like RPC.
- `20261216_safety_moderation_blocking_DRAFT.sql`: requires report review columns and `is_amora_admin()`.
- `20261216_identity_verification_private_storage_admin_DRAFT.sql`: requires the Group 2 bundle 01 `amora_admins`/`is_amora_admin()` foundation plus `profiles.is_verified`; it adds follow-up owner cleanup and admin selfie-read policies. First admin must be provisioned separately after owner identity verification.
- `20261217_turn_credential_authorization_DRAFT.sql`: requires conversations, matches, user_blocks and `is_amora_app_available()`; service-role-only TURN participant authorization and rate-limit ledger.
- `20261217_push_subscription_atomic_save_DRAFT.sql`: requires Group 2 bundle 03 `amora_push_subscriptions`; service-role-only atomic endpoint ownership save.

## Important implementation caveats

- PostgreSQL permissive policies combine with OR. Old permissive policies must be removed or replaced deliberately; simply adding a stricter policy may not narrow access.
- RLS does not grant SQL privileges. The table grant and policy must both permit the intended operation.
- SECURITY DEFINER functions need a safe owner, fixed search_path, schema-qualified objects, explicit authorization and narrow EXECUTE grants.
- Trigger functions can be executable only by trusted owners; do not grant members direct EXECUTE on trigger-only helpers.
- A public Storage bucket allows public reads. Never make chat media or verification selfies public to simplify uploads.
- The profile media bucket may be public-read by design, but writes and deletes must remain owner-controlled.
- Account deletion must remove private media safely while preserving the approved anonymized report and payment audit records.

## Recommended Group 3 draft application order (after Group 2 bundle 07)

1. `20261216_public_table_acl_default_privilege_hardening_DRAFT.sql` (run as postgres; before any further public objects are created).
2. `20261217_api_role_privilege_hardening_DRAFT.sql` (current table ACLs and RPC-only write paths).
3. `20261216_existing_routine_reconciliation_DRAFT.sql` (private block helper, invoker wrappers and allowlisted public settings view/policy).
4. `20261216_identity_verification_private_storage_admin_DRAFT.sql` (reuses bundle 01 admin/verification foundation).
5. `20261216_shared_rls_policy_reconciliation_DRAFT.sql` (requires app/feature helpers from bundle 04 and `are_users_blocked` from step 3).
6. `20261216_safety_moderation_blocking_DRAFT.sql` (requires all social/Moment/Speed Dating tables from Group 2).
7. `20261217_turn_credential_authorization_DRAFT.sql` (requires conversations/matches/blocks and app-availability helper).
8. `20261217_push_subscription_atomic_save_DRAFT.sql` (requires bundle 03 push subscription table and unique endpoint index).

This is a candidate rehearsal order, not authorization to apply. Run the complete sequence only in the disposable PostgreSQL rehearsal during the final testing phase, then obtain explicit release approval before production.

## Final security test matrix (deferred; do not run until the final testing phase)

1. **Role ACL matrix:** anon/authenticated/service_role cannot TRUNCATE, TRIGGER, REFERENCES or MAINTAIN Amora tables; anon has no direct public-table access; service_role has only allowlisted column SELECT on global settings.
2. **Sensitive writes:** direct profile_likes INSERT/DELETE and profile_skin_selections INSERT/UPDATE/DELETE fail; authorized RPCs work; direct profile_passes INSERT remains owner/visible/unblocked and respects app/Discover gates.
3. **Profiles and Moments:** self/admin access remains; incognito profiles are hidden except liked/matched exceptions; two-way blocks hide profiles, Moments, comments and likes; expired/pending content remains hidden.
4. **Chat/Realtime:** non-participants and either-direction blocked members cannot read/send messages, media, call signals, typing signals or message updates; maintenance mode disables all five topic families.
5. **Speed Dating:** non-participants cannot read session status; blocked pairs are cancelled and cannot signal/respond; Discover-off/maintenance returns unavailable; active sessions cannot survive a new block.
6. **Safety:** block insertion atomically removes both-direction profile likes/super-likes and cross-party Moment likes, cancels active Speed Dating sessions and removes the match; unmatch rejects non-owned match IDs.
7. **TURN:** malformed IDs, non-participants, blocked pairs and maintenance are rejected; 10 requests/5 minutes allowed, 11th rate-limited; duplicate concurrent requests cannot bypass the counter; provider failures do not leak secrets.
8. **Push ownership:** two accounts racing to claim one endpoint produce one winner; same-owner refresh works; another account cannot remove the endpoint.
9. **Verification/admin:** non-admin review/read attempts fail; admin can review; selfie bucket stays private; user cannot change profiles.is_verified; owner can delete own selfie/request according to status.
10. **Auth dashboard:** enable and verify leaked-password protection after explicit owner approval; do not infer success from SQL tests.

## Release boundary

All SQL remains draft-only. No production grants, RLS policies, functions, buckets, Auth settings or member data were changed. Apply nothing until production-specific catalog reconciliation, isolated rehearsal, security actor-matrix tests in the final testing phase, and explicit owner approval.


## Additional trigger-function ACL hardening completed

Static source review of the seven ordered SQL candidate bundles found two trigger-only functions without an explicit function ACL statement:
- `private.handle_new_amora_user()` — Auth signup trigger function.
- `public.enforce_profile_skin_membership()` — profile-skin entitlement trigger function.

The candidate bundles now explicitly revoke EXECUTE from PUBLIC, anon, authenticated and service_role for these trigger-only functions. The standalone auth signup production draft already had the corresponding revoke and empty search_path. A follow-up static scan of the candidate bundle function names found an explicit REVOKE or GRANT ACL statement for each discovered function name. This is a source review only, not proof of effective ACLs after execution.

Commits:
- Signup trigger ACL: `f89df8dca03747573d75ddf10b6fadbe06410430`
- Skin trigger ACL: `7c1830d0ed602f98db0e7d6eea441934f19efdb6`



## Profile metadata RPC privacy hardening completed

A focused review of the final profile metadata lookups found that the membership-tier and profile-skin implementations need elevated reads to bypass subscription-table RLS, but should not expose SECURITY DEFINER RPCs in the public schema. Candidate bundle 05 now keeps the visibility checks in private SECURITY DEFINER helpers and exposes only SECURITY INVOKER public wrappers. Both helpers also cap caller-supplied UUID batches at 100 to prevent unbounded profile metadata scans. The helpers reproduce the visibility rules inside the function itself:
- require app availability and Discover enabled for other members;
- require discoverable profiles with public/member visibility;
- respect incognito mode while preserving the existing liked-by/matched-member exceptions;
- deny results across either direction of a block;
- preserve self/admin access and the existing skin entitlement filtering;
- revoke public/anon EXECUTE from public wrappers and grant them only to authenticated members; private helpers are also restricted to authenticated execution.

Updated in `20261216_candidate_bundle_05_DRAFT.sql`. These are SQL-source changes only; no live RLS policy or function was changed.


## Discovery RPC privacy hardening completed

Further SECURITY DEFINER review found two additional discovery lookups needed explicit privacy/feature checks because their elevated execution bypasses underlying table RLS:
- `get_amora_recommendations()` now excludes incognito profiles unless that member has already liked the current viewer, while retaining the existing block exclusion and Discover feature gate.
- `get_amora_astrology_compatibility(uuid[])` now checks app availability and the Discover feature flag before producing compatibility results; it already limits candidates to visible adult profiles and excludes incognito profiles and blocked pairs.

Updated in:
- `20261216_candidate_bundle_05_DRAFT.sql`
- `20261216_candidate_bundle_07_DRAFT.sql`

These are source-level hardening changes only. Final role/actor tests are deferred to the final testing phase.


## SECURITY DEFINER source inventory

The seven candidate bundles were scanned at SQL-source level:
- 157 SECURITY DEFINER function-definition occurrences were found across the ordered bundles after the private-helper/invoker-wrapper refactors.
- All parsed definitions declared a fixed `search_path`.
- The scan found explicit function ACL statements for the discovered function names. The final Group 3 state changes `get_amora_public_settings()` to SECURITY INVOKER, leaving only `is_amora_username_available(text)` as an intentionally anon-callable SECURITY DEFINER endpoint (availability boolean only). Candidate-bundle intermediate definitions are superseded by the later routine-reconciliation draft.
- Trigger-only functions are explicitly revoked from client/API roles after the fixes above.

This scan is not a replacement for catalog inspection after migration. It does not prove the effective ACL of every overload or catch every dynamic SQL dependency.
