# AmoraConnect production release compatibility plan

Prepared: 2026-12-16

## Release boundary

- Production branch: `main`
- Development branch: `amora-prelaunch`
- Release working branch: `production-release-2026-12-16` (created from the current production `main` head)
- Development commit audited: `d09b059fae68b60859037b812d86293d4ae97afc`
- Production database: `jxhisqoyacqxpgcadsom`
- Development database: `lirnvuitsjiwpumaugev`

The release branch is intentionally based on production so existing live-only changes are preserved. No production branch merge, database migration, or deployment has been performed.

## Verified compatibility gap

The two branches are not a simple fast-forward. GitHub reports the development branch as 787 commits ahead and 5 commits behind production, with a merge base older than both current heads.

The production database has 18 applied migrations and 18 public application tables. Development has 81 applied migrations and additional tables/functions for verification, admin/staff operations, profile enrichment, communities, events, group dating, music discovery, boosts, push subscriptions, support, notification preferences, speed dating, priority likes, and other features.

The development-only core schema snapshot at `supabase/migrations/20261214204248_amora_core_schema_snapshot.sql` explicitly says it is DEV-ONLY and must not be applied to production.

Several shared tables have additive schema differences that the new client expects, including:
- `profiles.is_verified` and `profiles.incognito_enabled`
- `messages.message_type`, `media_path`, `media_mime_type`, `duration_seconds`, and `read_at`
- `moments.expires_at`
- notification foreign keys for moment, community, event, and music-share events
- moderation review metadata on member reports

Production also lacks many development RPCs referenced by the newer app, including username availability, membership entitlement checks, recommendation/discovery helpers, priority likes, speed dating, astrology, admin/staff operations, and feature/maintenance guards.

## Release sequencing

1. Keep the release branch rooted at the production `main` head.
2. Generate a production-specific, additive migration set from the actual production schema. Do not apply the development core schema snapshot or blindly replay all 81 development migrations.
3. For every migration, check existing objects and constraints, preserve production rows, apply least-privilege grants/RLS, and verify the resulting schema and RPC signatures.
4. Deploy only the Edge Functions whose database prerequisites and required secrets are confirmed.
5. Build a release client that is compatible with the resulting production schema; feature-gate any feature whose production prerequisites are not yet deployed.
6. Run static checks and browser tests against the release branch, then merge to `main` and confirm the GitHub Pages deployment and live URL.

## Current blockers

- The newer app cannot safely replace the production client until its required tables, columns, RPCs, and storage policies are present.
- Production-specific migration SQL has not yet been generated and reviewed end-to-end.
- Push delivery secrets/VAPID configuration and TURN relay credentials are not verified.
- A fresh production signup/confirmation flow and live-mode Paystack settlement configuration have not been verified. The development Paystack test transaction succeeded, but that does not establish production settlement readiness.
- Vercel deployment API previously returned HTTP 402 due to its daily deployment limit; do not retry until its cooldown has elapsed.

## Data safety

No production database migration was run during this audit. No production member or payment rows were modified. The existing production website remains on its current `main` version until a compatible release is validated.
