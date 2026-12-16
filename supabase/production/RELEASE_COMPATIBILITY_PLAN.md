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

## Client dependency inventory

A static scan of the current development `app.js` found 56 distinct RPC names and 38 distinct `.from(...)` references (the latter includes Supabase Storage bucket names, not only database tables). The production database currently exposes six public routines; only three of those are directly used by the current client RPC call sites: `are_users_blocked`, `get_amora_public_settings`, and `get_amora_visible_profile_memberships`.

The client RPCs that need production definitions or a deliberate client-side feature gate include:

`activate_amora_profile_boost`, `admin_get_global_settings`, `admin_get_payment_overview`, `admin_list_activity_log`, `admin_list_member_reports`, `admin_list_risk_flags`, `admin_list_staff_permission_audit`, `admin_list_staff_permissions`, `admin_list_support_tickets`, `admin_list_verification_requests`, `admin_reply_support_ticket`, `admin_review_member_report`, `admin_review_risk_flag`, `admin_review_verification_request`, `admin_revoke_staff_permissions`, `admin_set_global_settings`, `admin_set_staff_permissions`, `cancel_amora_event`, `cancel_amora_group_date`, `create_amora_community`, `create_amora_community_post`, `create_amora_event`, `create_amora_group_date`, `create_amora_music_share`, `delete_amora_music_share`, `finish_amora_speed_date`, `get_amora_astrology_compatibility`, `get_amora_boosted_profile_ids`, `get_amora_community_member_counts`, `get_amora_entitlement_status`, `get_amora_event_rsvp_counts`, `get_amora_group_date_roster`, `get_amora_likes_received_priority`, `get_amora_nearby`, `get_amora_recommendations`, `get_amora_speed_date_status`, `get_amora_staff_access`, `get_amora_visible_profile_skin_selections`, `is_amora_admin`, `is_amora_username_available`, `join_amora_speed_date_queue`, `leave_amora_speed_date`, `mark_amora_conversation_read`, `respond_amora_group_date`, `respond_amora_speed_date`, `save_amora_discovery_location`, `select_amora_profile_skin`, `send_amora_like`, `send_amora_priority_like`, `send_amora_super_like`, `set_amora_nearby_sharing`, `undo_last_amora_pass`, and `unmatch_amora_member`.

This inventory is a static call-site scan, not proof that every feature is enabled at runtime. Each dependency must be mapped to its source migration, privileges, RLS/storage policy, and any required Edge Function before release.


## Production database and Edge Function verification (2026-12-16)

A fresh read-only inspection of the production database confirms the following:

- The 18 public tables are present and RLS is enabled on each.
- Existing policies are scoped to authenticated members for their own profiles, conversations/messages, notifications, payments/subscriptions, moments, likes/passes, reports, and blocks. These policies are the live baseline and must be preserved or deliberately replaced only after policy-by-policy review.
- Production exposes six public routines in total: four application/trigger routines plus the three client-callable RPCs listed above. Trigger routines are not substitutes for the newer app's RPC dependencies.
- The production Edge Function project currently has only `initialize-paystack-payment` (active, version 5) and `paystack-webhook` (active, version 4).
- Development has six active Edge Functions. The two Paystack functions have the same source hashes in production and development, so the higher development version numbers do not represent different source code for those two functions. The other four development functions (`amora-turn-credentials`, `delete-account`, `send-push-notification`, and `manage-push-subscription`) are not deployed to production.
- Production Edge Function secrets and live Paystack settlement settings were not read or changed in this audit. No secret values were exposed.

## Release gate decision

**NO-GO for replacing the production app with the current development client.** This is a compatibility decision, not a failed deployment. The production database is substantially behind the development schema and the production function set is incomplete for the development client.

The next engineering work is to create a production-specific migration sequence from the production baseline, in dependency order, including schema, functions, grants, RLS policies, storage policies, and triggers. Each feature should be enabled only after its complete backend path is present. The development-only snapshot must remain excluded. After the migration sequence and release client are reviewed together, run a clean production-compatible browser test before changing `main`.

## Deployment verification

The current GitHub Pages deployment record is run `49644364821` for production commit `9800b325219eeff4353e979ca9c84e0df504f08d`. Both the build and deploy jobs completed successfully. This verifies the existing deployment pipeline and current production commit; it does not mean the unreleased development client has been published.


## First production-specific SQL draft

A non-runnable draft has been added at:

`supabase/production/drafts/20261216_shared_table_column_delta_DRAFT.sql`

It covers only the shared-table column gaps confirmed by the production inspection: profile verification/incognito flags, message media/read metadata, and 24-hour Moment expiry. It is deliberately stored outside `supabase/migrations` and clearly marked DRAFT so it cannot be mistaken for a deployable migration.

This draft is not yet staged or executed. It does not contain the missing RPCs, supporting feature tables, notification relations, complete RLS/storage policies, or Edge Function prerequisites. It must be validated as part of the full ordered migration set before any production execution.

## Staging requirement

A Supabase staging branch was requested but the provider requires an explicit cost confirmation before it can be created. No staging branch was created and no charge was accepted. Until an isolated staging database is available, the production SQL remains unexecuted.
