# AmoraConnect Group 1 — Database Compatibility Inventory

**Audit date:** 2026-12-16  
**Production Supabase project:** `jxhisqoyacqxpgcadsom`  
**Development Supabase project:** `lirnvuitsjiwpumaugev`  
**Release branch:** `production-release-2026-12-16`

## Read-only audit result

The production and development databases were inspected using read-only schema inventory queries. No schema changes, migrations, data updates, or production writes were performed.

| Inventory | Production | Development |
|---|---:|---:|
| Public base tables | 18 | 49 |
| Public routines | 6 | 74 |
| Applied migrations | 18 | 81 |

The development database therefore has **31 public tables** and **68 public routines** not present in the production inventory. This is a schema inventory comparison; each object still needs dependency, privilege, RLS and client-call-site review before it can be included in a production migration.

## Development-only public tables

- `amora_admin_activity_log`
- `amora_admin_staff_permission_audit`
- `amora_admin_staff_permissions`
- `amora_admins`
- `amora_communities`
- `amora_community_members`
- `amora_community_posts`
- `amora_event_rsvps`
- `amora_events`
- `amora_group_date_members`
- `amora_group_dates`
- `amora_music_shares`
- `amora_profile_boosts`
- `amora_push_subscriptions`
- `amora_risk_flags`
- `amora_speed_date_queue`
- `amora_speed_date_sessions`
- `amora_support_ticket_audit`
- `amora_support_tickets`
- `member_date_plans`
- `member_discovery_locations`
- `member_entitlement_usage`
- `member_match_profiles`
- `member_message_preferences`
- `member_notification_preferences`
- `member_profile_gallery`
- `member_profile_public_details`
- `member_safety_settings`
- `message_reactions`
- `profile_super_likes`
- `verification_requests`

## Development-only public routines

The development inventory contains these routines that are absent from the production inventory:

- `activate_amora_profile_boost`
- `admin_get_global_settings`
- `admin_get_payment_overview`
- `admin_list_activity_log`
- `admin_list_member_reports`
- `admin_list_risk_flags`
- `admin_list_staff_permission_audit`
- `admin_list_staff_permissions`
- `admin_list_support_tickets`
- `admin_list_verification_requests`
- `admin_reply_support_ticket`
- `admin_review_member_report`
- `admin_review_risk_flag`
- `admin_review_verification_request`
- `admin_revoke_staff_permissions`
- `admin_set_global_settings`
- `admin_set_staff_permissions`
- `amora_current_membership_plan`
- `amora_list_owned_storage_objects`
- `cancel_amora_event`
- `cancel_amora_group_date`
- `capture_amora_report_risk_signal`
- `capture_amora_staff_permission_change`
- `capture_amora_support_admin_activity`
- `create_amora_community`
- `create_amora_community_post`
- `create_amora_event`
- `create_amora_group_date`
- `create_amora_music_share`
- `delete_amora_music_share`
- `finish_amora_speed_date`
- `get_amora_astrology_compatibility`
- `get_amora_boosted_profile_ids`
- `get_amora_community_member_counts`
- `get_amora_entitlement_status`
- `get_amora_event_rsvp_counts`
- `get_amora_group_date_roster`
- `get_amora_likes_received`
- `get_amora_likes_received_priority`
- `get_amora_nearby`
- `get_amora_recommendations`
- `get_amora_speed_date_status`
- `get_amora_staff_access`
- `get_amora_visible_profile_skin_selections`
- `is_amora_admin`
- `is_amora_app_available`
- `is_amora_feature_enabled`
- `is_amora_staff_scope`
- `is_amora_username_available`
- `join_amora_community`
- `join_amora_speed_date_queue`
- `leave_amora_community`
- `leave_amora_event`
- `leave_amora_speed_date`
- `mark_amora_conversation_read`
- `protect_profile_verified_flag`
- `remove_match_after_block`
- `respond_amora_group_date`
- `respond_amora_speed_date`
- `rsvp_amora_event`
- `save_amora_discovery_location`
- `select_amora_profile_skin`
- `send_amora_like`
- `send_amora_priority_like`
- `send_amora_super_like`
- `set_amora_nearby_sharing`
- `undo_last_amora_pass`
- `unmatch_amora_member`

## Known shared-table column gaps to validate in the migration design

The production audit and current release compatibility review identify these development-client expectations:

- `profiles.is_verified`
- `profiles.incognito_enabled`
- `messages.message_type`
- `messages.media_path`
- `messages.media_mime_type`
- `messages.duration_seconds`
- `messages.read_at`
- `moments.expires_at`

Additional differences to inspect before finalizing migrations:

- notification foreign keys for Moment, community, event and music-share events;
- moderation review metadata on member reports;
- exact constraints, indexes, triggers, grants and RLS policy differences on all shared tables.

## Existing draft review

The existing file `supabase/production/drafts/20261216_shared_table_column_delta_DRAFT.sql` adds the listed profile, message and Moment fields. It is only a partial draft. It must be reviewed for constraint compatibility and integrated into a complete ordered migration plan. It is not a deployable migration and must not be run as-is.

## Next engineering steps

1. Inspect and map the 31 development-only tables to their source migrations, foreign-key dependencies, indexes, grants, RLS policies and storage use.
2. Inspect each of the 68 development-only routines, including exact signatures, security mode, search_path, grants and dependencies.
3. Compare every shared table's full column/constraint/index/trigger/policy definition.
4. Map each client RPC and table call to a required production object or a deliberate feature gate.
5. Design the migration sequence in dependency order, separating schema, functions, RLS/grants, triggers and storage.
6. Test the sequence in an isolated staging database before any production execution.

## Status

- [x] Read-only production/development inventory captured.
- [x] Counts and missing object lists recorded.
- [ ] Full shared-table definition diff completed.
- [ ] Per-object migration dependency map completed.
- [ ] Production migration sequence drafted and reviewed.
- [ ] Staging execution and validation completed.

**No production database changes were made by this audit.**


## Confirmed live schema deltas (column-level comparison)

A second read-only catalog comparison has now confirmed these exact missing columns in production relative to development:

| Production table | Missing development columns |
|---|---|
| `profiles` | `is_verified`, `incognito_enabled` |
| `messages` | `message_type`, `media_path`, `media_mime_type`, `duration_seconds`, `read_at` |
| `moments` | `expires_at` |
| `notifications` | `moment_id`, `community_id`, `event_id`, `music_share_id` |
| `profile_likes` | `is_priority` |
| `member_reports` | `reviewed_by`, `review_note` |

The comparison covered all public tables present in both environments. This is a column-name delta only; the constraints/defaults/types and dependent objects for each field still need source migration review.

## Storage configuration comparison

| Bucket | Production | Development |
|---|---|---|
| `avatars` | public, 5 MiB | public, 5 MiB |
| `moments` | private, 50 MiB | private, 50 MiB |
| `chat-media` | absent | private, 20 MiB |
| `profile-media` | absent | public, 10 MiB |
| `verification-selfies` | absent | private, 5 MiB |

Production has 7 storage object policies; development has 16. The policy names and predicates must be compared individually before any policy is promoted. In particular, do not create a public bucket or relax access simply to make a client upload work.

## RLS inventory comparison

All 18 production public tables have RLS enabled. The production inventory reports 36 public-table policies in total; the development inventory reports 69. Policy counts are not a security equivalence test: policy command, role, USING predicate, WITH CHECK predicate, and function dependencies must be compared for each shared and new table.

The catalog comparison also confirms the 6 production routines and 74 development routines. Development routines include many SECURITY DEFINER functions. Each one must be reviewed for authorization checks, fixed `search_path`, exact EXECUTE grants, and data exposure before any production counterpart is authored.

## Updated findings

- [x] Exact shared-table column-name delta captured.
- [x] Storage bucket and storage-policy count delta captured.
- [x] RLS-enabled status and public policy counts captured.
- [ ] Full policy predicate/grant/trigger/index/constraint comparison completed.
- [ ] Routine source/security review completed.
