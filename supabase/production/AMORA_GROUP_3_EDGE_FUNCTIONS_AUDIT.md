# AmoraConnect Group 3 — Edge Functions and server services audit

**Date:** 2026-12-16  
**Scope:** Production/development function inventory, source review, read-only database dependency checks.  
**Production project:** `jxhisqoyacqxpgcadsom`  
**Development project:** `lirnvuitsjiwpumaugev`  
**Release branch:** `production-release-2026-12-16`

## 1. Deployment inventory

Production currently has only these active functions:
- `initialize-paystack-payment`
- `paystack-webhook`

Development currently has all four Group 3 functions active:
- `delete-account` — version 9; JWT verification enabled.
- `send-push-notification` — version 8; gateway JWT verification disabled; function enforces a separate `AMORA_PUSH_WEBHOOK_SECRET`.
- `manage-push-subscription` — version 8; JWT verification enabled.
- `amora-turn-credentials` — version 2; JWT verification enabled.

The two existing Paystack functions are present in both projects. Do not replace or redeploy them as part of Group 3.

## 2. Read-only production database dependency check

Queried production and development catalogs for:
- `amora_push_subscriptions`
- `member_notification_preferences`
- `amora_list_owned_storage_objects(uuid)`
- `get_amora_public_settings()`

| Dependency | Production | Development |
|---|---|---|
| `amora_push_subscriptions` | MISSING | Present |
| `member_notification_preferences` | MISSING | Present |
| `amora_list_owned_storage_objects(uuid)` | MISSING | Present |
| `get_amora_public_settings()` | Present | Present |

No schema or data was changed by these queries.

## 3. Function-by-function source and safety review

### `delete-account`
- Requires a verified bearer user, recent `auth_time` (10 minutes), exact phrase `DELETE MY AMORA ACCOUNT`, and matching account email.
- Uses service-role operations only after authenticating the caller.
- Enumerates owned Storage objects first and fails closed if the ownership RPC is unavailable; removes objects before deleting the Auth user.
- Retains payment audit records without the account link and communicates the no-refund policy.
- CORS allowlist includes the production GitHub Pages origin and the current preview/local origins.
- **Production blocker:** `amora_list_owned_storage_objects(uuid)` is absent. The production report anonymization and payment-retention FK migration prerequisites are also not yet installed/validated. Production report participant FKs currently cascade, so account deletion must not be enabled until the approved anonymization behavior is in place and tested.
- Required disposable-account tests: recent vs stale authentication, phrase/email mismatch, missing RPC, Storage enumeration failure, partial Storage removal, Auth deletion failure, retained payment rows and anonymized reports.

### `send-push-notification`
- Uses a custom webhook secret with constant-time comparison; gateway JWT verification is intentionally disabled for the server-to-server webhook path.
- Requires `AMORA_PUSH_WEBHOOK_SECRET`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`, Supabase URL and service-role configuration.
- Checks platform settings, maintenance mode, feature switches, per-member notification categories and quiet hours.
- Cleans up expired subscriptions (404/410) and reports other delivery failures.
- **Production blockers:** `amora_push_subscriptions` and `member_notification_preferences` are absent. The webhook trigger/secret contract and all required production secrets must be verified before deployment.
- Replay/idempotency testing is required. A repeated webhook can attempt delivery again; test duplicate notification handling and ensure stable notification tags do not create confusing duplicate visible alerts.

### `manage-push-subscription`
- Requires a verified signed-in user and binds all writes/deletes to the authenticated user's ID.
- Validates supported HTTPS push endpoint hosts and subscription key sizes.
- Prevents a device endpoint already assigned to another account from being silently reassigned.
- **Production blocker:** `amora_push_subscriptions` is absent. Its production schema, unique endpoint constraint, owner RLS policies and grants must be installed and tested before deployment.
- Required tests: anonymous request, invalid JWT, unsupported endpoint, malformed keys, endpoint owned by another account, own save, own remove and cross-user deletion denial.

### `amora-turn-credentials`
- Requires a verified signed-in user; keeps TURN API key material server-side and returns short-lived ICE server credentials.
- Requires `TURN_KEY_ID` and `TURN_KEY_API_TOKEN`; uses Cloudflare's TURN credential endpoint.
- Handles missing configuration and upstream failure without returning provider secrets.
- No direct application database dependency was identified in the reviewed source.
- **Production blockers:** confirm the two TURN secrets exist without reading or exposing their values; verify Cloudflare account/key configuration and run authorized/unauthorized/upstream-failure tests.
- Additional hardening review: endpoint currently issues credentials to any authenticated member and does not itself validate an active call, match/participant relationship, feature switch or per-user rate limit. Decide and enforce the intended call authorization/rate-limiting boundary before public production exposure. Review CORS behavior for disallowed origins as part of that hardening.

## 4. Secret inventory to verify (names only)

Never retrieve, print, commit or expose secret values.

- Shared Supabase runtime: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`.
- Push sender: `AMORA_PUSH_WEBHOOK_SECRET`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`.
- TURN: `TURN_KEY_ID`, `TURN_KEY_API_TOKEN`.

The available connected Supabase tools do not expose a safe secret-presence inventory. Therefore secret presence is **not verified** in this audit.

## 5. Status and deployment gate

- [x] Confirm production and development Edge Function inventories.
- [x] Retrieve and review all four development function sources.
- [x] Confirm production/development database prerequisites using read-only catalog queries.
- [x] Record JWT gateway settings and source-level authentication/authorization behavior.
- [x] Record required secret names without reading secret values.
- [ ] Install and validate required production database migrations on an isolated production-shaped test database.
- [ ] Verify production secrets are present (names/status only; never expose values).
- [x] Implemented the service-role-only TURN reservation RPC candidate with participant, mutual-block, active-session and rolling-window checks; disposable SQL assertions pass in release validation run 54.
- [ ] Run successful and unauthorized function requests against disposable test fixtures.
- [ ] Test push webhook replay and delivery failure behavior.
- [ ] Deploy each function to production only after its own prerequisites pass.
- [ ] Verify production function status, CORS, auth behavior and error responses.

**Safety decision:** No Edge Function was deployed or invoked against production during this audit. Production database and existing Paystack functions remain unchanged. Group 3 source/dependency review is complete for this checkpoint; production deployment and request testing remain blocked by missing database prerequisites, unverified secrets and pending security tests.


## Source snapshots versioned on the release branch — 2026-12-17

The three Group 3 functions that previously existed only in the development Supabase project have now been copied into the release repository from their exact active development versions:

| Function | Development version | Source SHA-256 | Release-branch path |
|---|---:|---|---|
| `send-push-notification` | 8 | `4f6128196c64265b9e461c82e271e2b3e074f00e1aa10b7e4791049d691c6bde` | `supabase/functions/send-push-notification/index.ts` |
| `manage-push-subscription` | 8 | `ce85fce39f93455eeb27b3728e6fc9dd8289a410870b938468933a7119ceff04` | `supabase/functions/manage-push-subscription/index.ts` |
| `amora-turn-credentials` | 2 | `494e215de3a55c4b06f33c5cf9840124bc25e42f9b3de702487fbca7a329cc52` | `supabase/functions/amora-turn-credentials/index.ts` |

The existing `delete-account` source was already tracked at `supabase/functions/delete-account/index.ts`. These are source snapshots only, not production deployments. The TURN source remains blocked on participant authorization and rate limiting as specified in `AMORA_GROUP_3_TURN_CREDENTIAL_AUTHORIZATION_DESIGN.md`.


## TURN function authorization candidate — 2026-12-17

The release-branch `supabase/functions/amora-turn-credentials/index.ts` has been updated beyond the development v2 snapshot:
- requires `contextType`, `contextId` and `partnerId`;
- derives caller identity only from a verified bearer token;
- calls the service-role-only `reserve_amora_turn_credentials` RPC before contacting Cloudflare;
- maps participant denial, invalid context and rate-limit outcomes to safe HTTP statuses;
- reduces Cloudflare credential TTL from six hours to one hour;
- avoids reflecting provider secrets or raw upstream error bodies.

This candidate depends on `drafts/20261217_turn_credential_rate_limit_DRAFT.sql` and the matching client request change. Deno type-check passed in release validation run 54, and the reservation SQL assertions passed in the disposable PostgreSQL fixture. It has not been deployed or request-tested against a live Supabase Auth/Realtime/Cloudflare path. Do not deploy until the RPC is staged and the client sends the new context contract.


## Account deletion source reconciliation — 2026-12-17

The release-branch `supabase/functions/delete-account/index.ts` is now the lock-aware candidate, not the older active development v9 snapshot. It:
- obtains a service-role single-flight deletion lock before inventory/cleanup;
- calls `amora_list_owned_storage_objects(uuid)` to inventory objects using Storage owner metadata plus known path fallbacks;
- removes owned objects before Auth deletion;
- cancels the deletion lock on handled failures;
- requires recent authentication and exact phrase/email confirmation;
- relies on the account-retention BEFORE DELETE trigger to anonymize report records automatically when Auth deletion occurs.

Its SQL prerequisites are already present as reviewed drafts:
- `drafts/20261216_storage_account_deletion_inventory_DRAFT.sql` creates `account_deletion_locks`, `amora_member_media_upload_allowed()`, `amora_begin_account_deletion`, `amora_cancel_account_deletion`, the service-role Storage inventory RPC and upload policy gates.
- `drafts/20261216_account_deletion_payment_retention_DRAFT.sql` changes payment/skin purchase FKs to SET NULL and installs the Auth-user BEFORE DELETE report anonymization trigger plus the admin queue's Deleted member labels.

**Disposable CI evidence:** GitHub Actions run [49810993362](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/49810993362) passed on PostgreSQL 17.12. The run applied the payment safeguards, account-retention and Storage-inventory drafts to a disposable production-shaped fixture. Assertions passed for payment retention, late captured_unapplied handling, report participant anonymization, reviewer-only deletion, admin queue labels, Storage owner/path inventory, upload lock acquisition, concurrent deletion rejection, upload blocking and lock cancellation.

**Remaining boundary:** These are PostgreSQL fixture tests, not a full Supabase project clone. The lock-aware `delete-account` Edge Function passed Deno type-check in run 49812119570, but still needs authenticated Supabase Auth/Storage integration tests. Production still lacks the SQL prerequisites and must not deploy the function until the ordered migration waves and NULL-safe webhook behavior are validated on isolated production-shaped staging.


## Account-deletion lock recovery hardening — 2026-12-17

The canonical Storage inventory draft now gives each deletion lock a 30-minute lease and adds a service-role-only renewal RPC. The upload gate ignores expired leases; a new request can replace an expired lock, and an old request ID cannot cancel a newer lock. The release-branch delete-account candidate renews the lease before each inventory page, each 100-object removal batch and the final Auth deletion. The Storage SQL assertion file now covers renewal, expiry recovery, reacquisition and request-ID isolation. The updated lease/renewal SQL assertions and lock-aware function Deno type-check passed in release validation run 54.


## Prelaunch call client contract alignment — 2026-12-17

The `amora-prelaunch` client now sends `contextType`, `contextId` and `partnerId` when requesting TURN credentials. Context is derived from the established private call channel: ordinary matched conversation channels use `conversation` plus the conversation ID; `amora-speed-date` channels use `speed_date` plus the active session ID. Both caller and receiver use the same context state. The client retains STUN fallback when the secure TURN function is unavailable. The prelaunch branch's function source and `supabase/config.toml` are aligned with the release candidate, but the function has not been deployed because the database reservation RPC is not yet applied. The prelaunch client cache is `amora-auth-v145` / `app.js?v=127`, with matching HTML and service-worker references.

## Disposable CI and prelaunch validation evidence — 2026-12-17

- GitHub Actions release validation run 54 passed all three jobs: release Edge Function Deno checks; payment, retention, Storage and notification PostgreSQL assertions; and P00/P10 feature flags, Moments, messages, tier-based skins and TURN authorization/rate-limit SQL assertions.
- The prelaunch dedicated validation workflow run 19 passed, including browser JavaScript syntax, TURN request contract, Premium skin scope, removal of the old standalone skin price label, membership-only refund wording, PWA cache alignment and Deno checks for the updated payment, TURN and account-deletion functions.
- The existing prelaunch static/database-payment checks run 432 also passed after the HTML/service-worker app version mismatch was corrected.
- No production/development Supabase schema changes or Edge Function deployments were made. Disposable PostgreSQL CI success does not remove the isolated Supabase staging and live integration-test gates.
## Edge Function request and push-subscription hardening — 2026-12-17

Release candidate updates:
- `delete-account` now bounds the confirmation payload to 4 KiB while retaining recent-authentication and exact phrase/email confirmation.
- `send-push-notification` bounds webhook payloads to 8 KiB and rejects null/array/malformed records before reading notification IDs. The webhook secret remains constant-time compared.
- `manage-push-subscription` bounds payloads to 8 KiB; requires HTTPS on the push-provider allowlist with no URL credentials and only the default/443 port; validates base64url key characters; caps each account at 20 registered devices; and replaces cross-account upsert with ownership-checked insert/update handling so a concurrent endpoint claim cannot overwrite another account.
- `amora-turn-credentials` bounds call-context payloads to 2 KiB and checks TURN provider configuration before reserving a rate-limit slot.
- The canonical Amora Vercel origin is included in the account-deletion and push-subscription CORS allowlists.

All four hardened function sources were synchronized from `production-release-2026-12-16` into `amora-prelaunch`. Both branches retain `verify_jwt = true` for `amora-turn-credentials`.

**Validation:** Release validation run 154 passed all three jobs, including Deno type-checks and static contract checks for the request limits, reauthentication, webhook secret, endpoint ownership safety, device cap and TURN reservation contract. The functions were not deployed. Authenticated Supabase, Storage and Cloudflare integration tests remain open and require the isolated staging environment.