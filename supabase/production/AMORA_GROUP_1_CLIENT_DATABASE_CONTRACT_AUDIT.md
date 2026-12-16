# AmoraConnect Group 1 — Client/database contract audit

**Date:** 2026-12-16  
**Scope:** Read-only comparison of the current `amora-prelaunch` client and Edge Function sources against live development (`lirnvuitsjiwpumaugev`) and production (`jxhisqoyacqxpgcadsom`) PostgreSQL catalogs.  
**Status:** Static source/catalog audit only. No SQL was executed against either project; no migration or Edge Function was deployed.

## Direct client table contract

The current `app.js` and payment Edge Functions reference 33 distinct public tables directly.

- Development contains all 33 referenced tables.
- Production contains 15 of the 33; 18 referenced tables are absent:
  - `amora_communities`
  - `amora_community_members`
  - `amora_community_posts`
  - `amora_event_rsvps`
  - `amora_events`
  - `amora_group_date_members`
  - `amora_group_dates`
  - `amora_music_shares`
  - `amora_support_tickets`
  - `member_date_plans`
  - `member_match_profiles`
  - `member_message_preferences`
  - `member_notification_preferences`
  - `member_profile_gallery`
  - `member_profile_public_details`
  - `member_safety_settings`
  - `message_reactions`
  - `verification_requests`

All 18 are included in the 31/31 dev-only public-table candidate bundle coverage. This proves source presence, not successful migration execution or working PostgREST/RLS behavior.

## Direct table privileges

Read-only effective-privilege comparison shows the following noteworthy differences:

- Production still permits authenticated direct INSERT on `profile_likes`, while development does not. The shared RLS reconciliation draft revokes this because the client uses `send_amora_like` RPC.
- Production still permits authenticated INSERT/UPDATE on `profile_skin_selections`, while development does not. The draft revokes direct writes because the client uses `select_amora_profile_skin` RPC.
- Production currently has no authenticated SELECT or INSERT table privilege on `member_reports`, while development has both. The candidate bundle and final grant reconciliation must preserve the intended client report submission/read contract; verify this in staging rather than adding a broad grant.
- The current app intentionally uses direct authenticated writes for `profile_passes`, messages, Moments, comments, and Moment likes. Preserve their intended CRUD grants and validate the owner/pair predicates and feature/maintenance gates together.
- Production and development both deny anon direct SELECT/INSERT across the sampled client tables.

The separate public-table ACL hardening draft removes stale special privileges (TRUNCATE, REFERENCES, TRIGGER, MAINTAIN) without removing ordinary authenticated CRUD needed by the app. It requires Edge Function regression tests before use.

## Existing production routines compared with development

Production has six public routines where matching names/signatures also exist in development:

1. `create_match_after_profile_like`: definition hash matches exactly.
2. `process_amora_membership_payment`: body differs in whitespace/formatting only in the reviewed source; its payment validation, subscription update, idempotent success guard and return behavior match in the inspected definitions. Keep service_role-only EXECUTE.
3. `are_users_blocked`: production currently uses a SECURITY DEFINER implementation that returns true only when the caller is one of the two supplied users. Development uses an invoker wrapper around `private.are_users_blocked`, whose SECURITY DEFINER helper raises 42501 if the caller is not one of the two users. Both enforce participant scoping; do not broaden this RPC. The candidate bundles do not create the development private helper, so this is a documented implementation difference, not a required public routine addition.
4. `enforce_profile_skin_membership`: production has an older tier-only skin map and does not enforce current subscription-period dates or the successful purchase entitlement for `obsidian-diamond`. Development has the newer skin catalogue, active-period checks and purchase entitlement. The candidate source includes the newer definition; confirm it is the final applied definition before enabling skin selection.
5. `get_amora_public_settings`: production currently reads `amora_global_settings` under SECURITY DEFINER; development reads the public feature-flags invoker view under invoker rights. Candidate source includes the later public-flags view/function reconciliation. Validate the final view grants and anon/member behavior.
6. `get_amora_visible_profile_memberships`: production lacks the current maintenance and incognito visibility checks; development includes them. Candidate source includes the newer definition. Validate owner, unrelated member, liked-by-incognito, matched, admin and maintenance-off/on actors.

The 68 missing public routine names are statically covered in the candidate bundles. The client argument-object scan found 41 distinct explicit RPC call sites, and all supplied argument keys matched the corresponding development routine argument names. This does not yet verify every result shape, overload resolution, authorization branch or runtime call.

## Payment and account-deletion Edge Function contracts

- `initialize-paystack-payment` and `paystack-webhook` use `membership_payments`, `profile_skin_purchases`, `get_amora_public_settings`, and the service_role-only `process_amora_membership_payment`. The payment processor routine exists in both projects and is service_role-only. Its webhook replay/idempotency behavior still requires disposable integration tests.
- `delete-account` calls `amora_list_owned_storage_objects(uuid)`. Development has this service_role-only routine; production does not yet have it. It is among the candidate public routines and has a separate Storage path-fallback draft. The Edge Function itself is not deployed to production.
- Do not use production member/payment data as test fixtures. Use isolated synthetic accounts and test payment references only.

## Remaining validation gates

- Execute the ordered migration waves on an isolated clone of the production baseline.
- Verify all 33 client table contracts, especially the 18 missing tables, and effective grants after migration.
- Compare final definitions for all 68 added routines and all changed existing routines with the development contract.
- Test RLS for anon, owner, unrelated member, matched member, blocked member, incognito visibility, admin, scoped staff and service_role.
- Test direct-write feature/maintenance gates and ensure safety/report/block/billing exceptions remain available.
- Test Storage owner/non-owner/matched/admin access and deletion enumeration with metadata present/absent, cross-user isolation and pagination.
- Test Paystack initialization, valid webhook, duplicate webhook, invalid amount/currency/reference and failed subscription writes.
- Test browser flows against the migrated schema.
- Keep production rollout and smoke tests blocked until the isolated test evidence passes.

## Evidence limitations

This report records catalog queries and source inspection only. It does not claim that candidate SQL compiles, that policies behave as intended under real JWT actors, that migrations are idempotent, or that production is ready for cutover.


## Live Edge Function deployment comparison

A read-only list of deployed Edge Functions shows:

- Development has six active functions: `delete-account`, `manage-push-subscription`, `initialize-paystack-payment`, `paystack-webhook`, `amora-turn-credentials`, and `send-push-notification`.
- Production currently has only `initialize-paystack-payment` and `paystack-webhook`.
- The two production payment functions are byte-for-byte identical to both development's deployed versions and the current GitHub `amora-prelaunch` source files. Both use `verify_jwt=false`; the function code performs its own bearer-token authentication for initialization and webhook signature validation for Paystack callbacks.
- Production is missing `delete-account`, `manage-push-subscription`, `amora-turn-credentials`, and `send-push-notification`. These are deployment gates for account deletion, browser push registration/delivery and TURN credentials/call relay respectively. Do not deploy them until their DB prerequisites, required secrets and isolated tests are verified.
- The currently deployed payment initializer also accepts a one-off `obsidian-diamond` skin purchase for KSh 70. Treat that as a product-scope confirmation before release; this audit did not change it.

The payment function source parity is verified. It does not prove production payment settlement, webhook replay behavior, or secret configuration.
