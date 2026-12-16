# AmoraConnect — Connect • Date • Belong

AmoraConnect is a mobile-first dating and social platform, built as an installable Progressive Web App (PWA). The product is intended for a worldwide audience, starting with Kenya.

The platform supports free and paid memberships, profile skins, discovery and matching, messaging, Moments, communities, group dates, events, music discovery, notifications, and owner/staff workspaces.

## Project safety and release policy

- **Do not merge or publish this branch until the owner explicitly approves launch.**
- Active pre-launch development happens on the `amora-prelaunch` branch.
- Keep production Supabase and the live website separate from development.
- Apply schema changes and test data only in the development Supabase project unless a separately approved production release plan says otherwise.
- Never commit API keys, Supabase service-role keys, Paystack secret keys, VAPID private keys, passwords, or other credentials.
- A passing static check or CI workflow is not proof that a real payment, notification, or complete user journey has passed end-to-end testing.

## Main application files

- `index.html` — app pages, navigation, and interface.
- `app.js` — client-side application behavior and Supabase integration.
- `styles.css`, `premium.css`, and feature CSS files — responsive interface styling.
- `service-worker.js` — PWA caching and Web Push event handling.
- `manifest.webmanifest` — installable PWA metadata.
- `free-skins.svg`, `plus-skins.svg`, `vip-skins.svg`, `premium-skins.svg` — profile-skin artwork.
- `supabase/migrations/` — database migrations.
- `supabase/functions/` — server-side Edge Functions.
- `scripts/prelaunch-checks.mjs` — deeper static pre-launch integrity checks against tracked SQL and development function snapshots.
- `scripts/verify-amora.mjs` — fast HTML, navigation, asset, PWA, and JavaScript consistency checks.

## Membership pricing

| Plan | Price |
| --- | ---: |
| Free | KSh 0 |
| Plus | KSh 299 |
| VIP | KSh 499 |
| Premium | KSh 799 |

The Obsidian Diamond skin is a separate KSh 70 purchase. The verified platform owner receives Premium preview entitlements for administration and testing; this does not grant free Premium access to ordinary members.

## Development services

The application uses Supabase for authentication, database access, storage, and Edge Functions, and Paystack for payment processing.

Use the dedicated development Supabase project for pre-launch accounts, migrations, test payments, and test data. Configure its Auth redirect URLs, Edge Function secrets, and Paystack **test-mode** webhook before running integration tests.

Expected development Paystack webhook endpoint:

```text
https://lirnvuitsjiwpumaugev.supabase.co/functions/v1/paystack-webhook
```

Do not substitute the production webhook or production secret when testing.

### Secrets and configuration

Configure secrets only in the relevant provider dashboard:

- `PAYSTACK_SECRET_KEY` — development Paystack test secret in the development Supabase project.
- `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT` — Web Push configuration.
- `AMORA_PUSH_WEBHOOK_SECRET` — authenticates the database-to-function push webhook.

The public VAPID key is also required by the client application. The private key and webhook secret must never be exposed in browser code or chat.

## Pre-launch verification

Before launch, verify all of the following with development accounts and test services:

1. Registration, email confirmation, login, logout, and account deletion.
2. Owner dashboard access and owner-only Premium preview entitlements.
3. Staff workspace access and scope restrictions.
4. Discover, likes, passes, matches, and messaging.
5. Moments posting, viewing, likes, comments, and deletion.
6. Communities, group-date invitations, events, and music sharing.
7. Free, Plus, VIP, and Premium entitlements and profile skins.
8. Paystack test-mode success, failure, cancellation, duplicate webhook, and correct entitlement activation.
9. Web Push subscription, delivery, preferences, and notification navigation on two devices.
10. Maintenance mode, feature switches, RLS, storage permissions, and mobile/PWA behavior.
11. Privacy, safety, moderation, terms, and final production configuration.

Run the repository's static checks from the project root:

```bash
node scripts/prelaunch-checks.mjs
```

A successful static check only confirms the checks encoded in that script. Complete the end-to-end checklist above before calling the platform launch-ready.

## Release gate

The live website must remain unchanged while pre-launch work continues. Do not merge this branch, change production database state, or trigger a production deployment until the owner explicitly says:

**Publish AmoraConnect.**
