# Amora Web Push — pre-launch setup

This feature is staged on `amora-prelaunch` only. Its database migrations and Edge Functions are installed in the separate free development project. The isolated preview origin `https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app` is allowed for push subscription; public push delivery is still off until secrets, the database webhook, client public key and two-device tests are complete.

## What is included
- Private `amora_push_subscriptions` table. Browser endpoints and encryption keys are never readable or writable through the public Data API.
- `manage-push-subscription` Edge Function. It verifies the caller's Supabase access token, restricts browser push endpoint hosts, prevents one account from taking another account's endpoint, and supports save/remove.
- Client opt-in is explicit; no permission prompt is automatic.

## Server-side sender included

`send-push-notification` is a server-only webhook receiver. It requires a long random `AMORA_PUSH_WEBHOOK_SECRET`, validates that secret before reading a notification, loads only the recipient's stored endpoints, sends generic privacy-preserving payloads with VAPID, and removes endpoints that return HTTP 404/410. It does not accept a user ID or arbitrary endpoint from the caller.

Configure a database webhook on `public.notifications` for INSERT only, targeting the development Edge Function and sending the secret in the `x-amora-push-secret` header. Configure this only in the isolated development project. The sender function is deployed there; the database webhook is not yet configured.

## Still required before end-to-end delivery
1. Generate a VAPID key pair using a trusted Web Push implementation (for example, `npx web-push generate-vapid-keys` on a trusted computer). Keep the private key server-side only.
2. Configure server secrets in the **development** Supabase project: `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, and `VAPID_SUBJECT` (a valid `mailto:` or HTTPS contact URI).
3. The `send-push-notification` and `manage-push-subscription` Edge Functions are already deployed to development. Configure the INSERT-only `notifications` database webhook with the matching secret header. Test successful sends, expired endpoints, and transient provider failures.
4. Configure the public VAPID key in the client constant `AMORA_VAPID_PUBLIC_KEY`. The public key is not secret; never put the private key or service-role key in browser code.
5. Test notification category preferences and quiet hours, permission grant/deny, subscribe/unsubscribe, logged-out behavior, two separate accounts, and real delivery on two devices.
6. Push delivery checks platform maintenance/feature switches, the member's saved notification category preferences and quiet-hours window before sending. In-app notifications remain available when a push is skipped.
7. The service worker precache must be kept in sync with the asset versions in index.html; this branch currently uses cache `amora-auth-v107`, app script `app.js?v=96` and styles `styles.css?v=83`.
8. Transient push provider failures return HTTP 502 so the webhook caller can detect a failed delivery attempt rather than receiving a false success.

## Deployment safety
- Do not deploy this function or apply this migration to production during pre-launch.
- Deploy only to an isolated development Supabase project first.
- The repository contains no VAPID credentials. The development functions are active, but push delivery is not yet enabled. The live production project has not been changed.
