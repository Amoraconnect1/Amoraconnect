# Amora Vercel production deployment review — 2026-12-27

## Deployment observed

Read-only inspection of the current production-target deployment for Vercel project `amoraconnect`:

- Deployment ID: `dpl_4RXQT5rHpcy4m8cQPgubH1QfyNaf`
- Deployment URL: `https://amoraconnect-9rkd7avyp-amoraconnect.vercel.app`
- State: `READY`
- Target: `production`
- Git ref: `main`
- Deployment commit: `d79b1a6d2aa744b4b41ce71ffa38d6a2542458e4`
- Commit message: `Fix: keep production schema export manual-only`
- Production page fetch: HTTP 200 OK.
- The deployed `app.js?v=41` was fetched and compared byte-for-byte with the current `main` branch `app.js` (blob `9b1fd743d3bd317a8b21700997338b644dbcfc31`); the contents match exactly.

## User-facing release mismatch observed

The served production HTML/client still contains several older UI/product decisions that conflict with the current Amora release requirements:

- Main navigation includes Home, Dashboard, Moments and Membership.
- The member quick navigation also exposes a Moments-era experience.
- The dashboard is still present in the regular member UI.
- The Obsidian Diamond card describes a separate one-time KSh70 purchase.
- The terms page itself says it is an initial draft and not the final legal terms.
- The production client app.js calls only `are_users_blocked` as an RPC, and directly references `membership_payments` among its PostgREST table calls.

This is an online deployment, but it is not evidence that the current requested Amora product is fully released. HTTP 200 confirms the page responds; it does not establish feature, payment, legal, privacy, or database compatibility.

## Release decision

Do not claim the requested Amora release is complete based only on this deployment. A new reviewed client release must align with the approved product requirements and the matching database schema/RPCs. The database compatibility report is in `AMORA_LIVE_CLIENT_SCHEMA_COMPATIBILITY_REFRESH_20261227.md`.

## Safety boundary

This review only listed deployment metadata and fetched the production page/client. It did not trigger a deployment, rollback, promotion, or any production database/payment change.
