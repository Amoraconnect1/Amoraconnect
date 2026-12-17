# AmoraConnect — Live Feature-Gate Policy Reconciliation

**Date:** 2026-12-17  
**Target:** production project `jxhisqoyacqxpgcadsom`  
**Method:** Read-only live catalog queries against `pg_policies`, `pg_class`, `storage.buckets`, `amora_global_settings` and `pg_proc`.  
**Safety:** No SQL DDL, data, policy, grant, Storage or function changes were made.

## 1. Verified production feature flags

The eight expected keys are present in `amora_global_settings`:

| Key | Current value |
|---|---:|
| communities_enabled | true |
| discover_enabled | true |
| events_enabled | true |
| group_dates_enabled | true |
| maintenance_mode | false |
| moments_enabled | true |
| music_enabled | true |
| premium_memberships_enabled | true |

The feature-key names in the existing gate-repair draft therefore match the current production settings catalog. This does not prove that the corresponding enforcement helpers exist.

## 2. Production feature-table inventory

Present with RLS enabled:
- `moments`
- `moment_comments`
- `moment_likes`
- `profile_likes`
- `profile_passes`
- `membership_subscriptions`
- `profile_skin_purchases`

Present in the production schema inventory but not included in the feature-table presence subset queried for this report: `membership_payments`.

Missing from production:
- `amora_communities`
- `amora_community_members`
- `amora_community_posts`
- `amora_events`
- `amora_event_rsvps`
- `amora_group_dates`
- `amora_group_date_members`
- `amora_music_shares`
- `profile_super_likes`

The existing gate-repair draft's conditional table-presence behavior avoids issuing policies against absent relations, but it does not install these features. Their table definitions, RPCs, grants, triggers and policies must be delivered in dependency order before those features can be enabled in a release.

## 3. Current production policy findings

The live production catalog contains owner/participant policies for existing Moments and profile interaction tables. Examples include:
- Members can view approved Moments or their own Moments.
- Members can create pending Moments owned by themselves.
- Members can view approved comments or their own pending comments.
- Members can like visible Moments once and remove their own likes.
- Members can view likes involving themselves.
- Members can pass discoverable profiles and view their own passes.
- Storage policies scope Moments objects to the authenticated user's folder and approved/own Moment records.

The current catalog does not show the new `amora_release_gate_*` restrictive policies from the draft. The development policy catalog also differs: its Moments SELECT policies explicitly check `expires_at > now()`, whereas production's live Moments SELECT policy does not. This is consistent with the already documented missing production `moments.expires_at` column and confirms that expiry enforcement is not yet present in production.

## 4. Storage bucket privacy and limits

Production buckets currently returned by the live catalog:

| Bucket | Public | Max size | Allowed MIME types |
|---|---:|---:|---|
| avatars | yes | 5 MiB | JPEG, PNG, WebP |
| moments | no | 50 MiB | JPEG, PNG, WebP, GIF, MP4, WebM, QuickTime |

The Moments bucket is private. Keep it private; do not switch it public to work around access issues. No `chat-media`, `profile-media` or `verification-selfies` bucket appeared in this query result; their absence must be reconciled against the final release scope before enabling message media or verification uploads.

## 5. Critical prerequisite: feature-gate helpers are absent in production

The live function catalog query found only `get_amora_public_settings()` among:
- `is_amora_admin()`
- `is_amora_app_available()`
- `is_amora_feature_enabled(text)`
- `get_amora_public_settings()`
- `get_amora_speed_date_status()`

The first three helpers and the Speed Dating status RPC were not found in production. The current feature-gate repair draft calls the first three functions and therefore cannot run safely on production as-is. The draft's precondition already requires these functions, but this live recheck now confirms that the prerequisite is not satisfied.

The Speed Dating status draft also cannot be applied to production: its tables and helper routines are absent, and the client release branch must implement its `unavailable` response before the RPC is shipped.

## 6. Draft disposition and required changes

1. Keep `20261216_feature_maintenance_gate_repair_DRAFT.sql` marked DRAFT ONLY. Do not execute it in production or development.
2. Build and validate the feature-flag/maintenance helper dependency set first, including the invoker-safe public settings view and least-privilege grants.
3. Apply the table/policy/storage gate repair only after the helper definitions, feature tables and exact current permissive policies have been reconciled on an isolated production-shaped staging database.
4. Add the missing Moments expiry column, backfill and active-only policy in one tested migration wave.
5. Preserve the private Moments bucket and current owner-folder policies; add chat-media and verification buckets only with their own explicit privacy, MIME/size, owner/participant and moderation rules.
6. Keep all currently absent feature tables disabled until their schema, RPC, policy, grants, notification and client contracts are validated.
7. Re-run the live catalog query after any approved staging migration and compare the effective policies, not just policy names.

## 7. Outcome

This is a completed live policy/dependency reconciliation checkpoint. It closes the question of whether the existing feature-gate draft matches the live production flags and policy baseline. It does **not** complete the production migration, staging, integration-test or release gates.
