# Amora live client/schema compatibility refresh — 2026-12-27

## Scope and safety

Read-only inspection of the live Supabase project `jxhisqoyacqxpgcadsom` and static inspection of the `app.js` release candidate on branch `production-release-2026-12-16` (blob `3aa85ca2b00bab7d1fba711346ffc384353ef67b`). No production data, schema, flags, secrets, payments, or deployments were changed.

This is a compatibility snapshot, not an endorsement to deploy the client or apply candidate migrations.

## Live database inventory

- Supabase migration history contains 22 applied migrations; latest recorded migration is `20261224072218 amora_admin_dashboard_core`.
- Public schema contains 20 base tables; all 20 have row-level security enabled.
- Public schema contains 13 functions.
- Current Storage buckets are `avatars` and `moments`; `profile-media` and `chat-media` are absent.
- `pg_cron` extension is not installed; no expiry schedule was verified through pg_cron.
- Feature settings currently enabled: `discover_enabled`, `moments_enabled`, `communities_enabled`, `group_dates_enabled`, `events_enabled`, `music_enabled`, and `premium_memberships_enabled`. `maintenance_mode` is false.

## Release-candidate browser client compatibility

The inspected release-candidate `app.js` makes four distinct RPC calls:

- `are_users_blocked` — present in production.
- `get_amora_visible_profile_skins` — absent in production.
- `select_amora_profile_skin` — absent in production.
- `send_amora_like` — absent in production.

The client references 17 PostgREST table/bucket names. The 16 database table names it references are present in production; `avatars` is a Storage bucket and is present. The client also directly queries `membership_payments`. Live catalog inspection confirms the `authenticated` role has table-level SELECT privilege on `public.membership_payments` (anon does not). RLS is enabled, but direct table access remains a client/server contract that should be replaced with a member-scoped payment-status RPC before shipping the newer payment flow.

## Release blockers / decisions

1. Do not deploy this client build unchanged: three RPCs it calls are missing from the live database. The Discover-like and profile-skin actions that depend on those RPCs cannot be considered production-verified.
2. Do not enable the newer Community, Group Dates, Events, and Music experience against this database until the required tables, RPCs, RLS policies, Storage/Realtime configuration, and notifications are installed and verified together. Their global feature flags are currently true despite the previously identified missing feature tables.
3. Do not use direct browser SELECT against `membership_payments` as the final checkout-status design. Install and test the member-scoped status RPC and tighten grants/RLS in a reviewed migration.
4. Subscription expiry still has no verified scheduled cleanup. Current period checks may gate entitlement, but automatic status cleanup needs a supported scheduler or explicit operational process.

## Required next validation

- Reconcile the candidate browser client RPC/table contract against a complete candidate schema, not just the current live schema.
- Run the full migration sequence in a disposable PostgreSQL environment using both source migration files and corrected bundle copies, then compare catalogs, constraints, indexes, policies, grants, triggers, and function definitions.
- Reconcile the resulting candidate catalog against the 22-migration production baseline before any production change.
- Keep production migrations, flag changes, and deployment behind explicit owner approval.

## Evidence limitation

The inventory is read-only and reflects the live catalog at the time of inspection on 2026-12-27. Static transaction-marker counts and isolated CI tests are not a substitute for executing the complete candidate migration sequence against a production-shaped schema.


## Additional candidate-branch contract comparison

A fresh static extraction of RPC and `.from(...)` references from two larger candidate clients was compared against the same live catalog inventory (13 public functions, 20 public tables, Storage buckets `avatars` and `moments`):

### `amora-prelaunch` client

- `app.js` blob: `d1cb5451656901ef5d27adab6e72415b1c08bee3`
- 56 distinct RPC names; 50 are absent from production.
- 38 distinct `.from(...)` resource names; 18 database tables and 3 Storage buckets are absent.
- Missing database tables: `amora_communities`, `amora_community_members`, `amora_community_posts`, `amora_event_rsvps`, `amora_events`, `amora_group_date_members`, `amora_group_dates`, `amora_music_shares`, `amora_support_tickets`, `member_date_plans`, `member_match_profiles`, `member_message_preferences`, `member_notification_preferences`, `member_profile_gallery`, `member_profile_public_details`, `member_safety_settings`, `message_reactions`, `verification_requests`.
- Missing Storage buckets: `chat-media`, `profile-media`, `verification-selfies`.

### `production-shaped-staging-harness` client

- `app.js` blob: `e04da298c0c34dfedbe5ccd3b8fc24492f07bdbe`
- 37 distinct RPC names; 31 are absent from production.
- 30 distinct `.from(...)` resource names; 12 database tables and 2 Storage buckets are absent.
- Missing database tables: `amora_communities`, `amora_community_members`, `amora_community_posts`, `amora_event_rsvps`, `amora_events`, `amora_group_date_members`, `amora_group_dates`, `amora_music_shares`, `amora_support_tickets`, `member_profile_gallery`, `member_profile_public_details`, `message_reactions`.
- Missing Storage buckets: `chat-media`, `profile-media`.

These are static client-to-live-catalog comparisons. A resource name can be used conditionally at runtime, but it still requires its schema/API/storage contract before the corresponding feature is enabled. The mismatches are sufficient to block deployment of either larger client branch as-is. The exact candidate migration and RPC/RLS/Storage package must be reviewed and installed as a coordinated release, or unavailable feature flags must be disabled only after explicit owner approval.
