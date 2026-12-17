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
- The development v8 source used a lookup-then-upsert sequence with a race: two accounts could both pass the lookup and the later upsert could reassign the endpoint.
- **Source remediation committed (not deployed):** `supabase/functions/manage-push-subscription/index.ts` now calls a service-role-only atomic `save_amora_push_subscription()` RPC. Its `INSERT ... ON CONFLICT ... DO UPDATE WHERE user_id = excluded.user_id` prevents cross-account reassignment even under concurrent requests. It also rejects expired browser subscriptions and pins Supabase JS to `2.120.0`.
- New SQL draft `20261217_push_subscription_atomic_save_DRAFT.sql` adds the atomic RPC after the Group 2 push table exists. `supabase/config.toml` explicitly keeps JWT verification enabled.
- **Production blocker:** `amora_push_subscriptions` is absent. Its production schema, unique endpoint constraint, owner RLS policies and grants must be installed and tested before deployment.
- Required tests: anonymous request, invalid JWT, unsupported endpoint, malformed keys, two-account concurrent endpoint claim, same-owner refresh, own remove and cross-user deletion denial.

### `amora-turn-credentials`
- Requires a verified signed-in user; keeps TURN API key material server-side and returns short-lived ICE server credentials.
- Requires `TURN_KEY_ID` and `TURN_KEY_API_TOKEN`; uses Cloudflare's TURN credential endpoint.
- Handles missing configuration and upstream failure without returning provider secrets.
- The original development v2 endpoint authenticated any signed-in member but did not validate an active call, match participation, block state or request rate.
- **Source remediation committed (not deployed):** `supabase/functions/amora-turn-credentials/index.ts` now requires a valid `conversationId`, validates the JWT with `auth.getUser()`, calls the service-role-only `authorize_amora_turn_credentials(uuid,uuid)` RPC, rejects non-participants/blocked pairs/maintenance, limits each member to 10 credential requests per five minutes, and requests one-hour TURN credentials. `supabase/config.toml` explicitly keeps gateway JWT verification enabled.
- New SQL draft `20261217_turn_credential_authorization_DRAFT.sql` creates a private rate-limit ledger and a service-role-only authorization RPC. It validates the conversation-to-match participant relationship and two-way blocks before consuming quota.
- **Remaining blockers:** the new SQL draft is not applied or rehearsed; confirm TURN secrets exist without reading/exposing values; verify Cloudflare account/key configuration; and integrate a client call UI that sends the conversation ID. The current repository frontend has no call-credential invocation, so the new endpoint source is not yet wired into a user-facing call flow.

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
- [x] Design and commit TURN call authorization and rate-limiting source/SQL draft.
- [ ] Rehearse the TURN authorization migration and integrate the client call flow.
- [ ] Run successful and unauthorized function requests against disposable test fixtures.
- [ ] Test push webhook replay and delivery failure behavior.
- [ ] Deploy each function to production only after its own prerequisites pass.
- [ ] Verify production function status, CORS, auth behavior and error responses.

**Safety decision:** No Edge Function was deployed or invoked against production during this audit. Production database and existing Paystack functions remain unchanged. Group 3 source/dependency review is complete for this checkpoint; production deployment and request testing remain blocked by missing database prerequisites, unverified secrets and pending security tests.
