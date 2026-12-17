# AmoraConnect Group 1 — Client dependency and source-definition map

**Date:** 2026-12-16  
**Client branch:** `amora-prelaunch`  
**Release branch:** `production-release-2026-12-16`  
**Method:** static scan of all five JavaScript/MJS files in the client branch and extraction of CREATE TABLE / CREATE FUNCTION definitions from the seven staging candidate bundles.

## Client references

- Literal `supabase.from(...)` table references (26): `amora_communities`, `amora_community_members`, `amora_community_posts`, `amora_event_rsvps`, `amora_events`, `amora_group_date_members`, `amora_group_dates`, `amora_music_shares`, `amora_support_tickets`, `matches`, `member_date_plans`, `member_match_profiles`, `member_message_preferences`, `member_notification_preferences`, `member_profile_gallery`, `member_profile_public_details`, `member_safety_settings`, `membership_subscriptions`, `message_reactions`, `messages`, `notifications`, `profile_skin_purchases`, `profile_skin_selections`, `profiles`, `user_blocks`, `verification_requests`
- Literal `supabase.rpc(...)` RPC references (56): `activate_amora_profile_boost`, `admin_get_global_settings`, `admin_get_payment_overview`, `admin_list_activity_log`, `admin_list_member_reports`, `admin_list_risk_flags`, `admin_list_staff_permission_audit`, `admin_list_staff_permissions`, `admin_list_support_tickets`, `admin_list_verification_requests`, `admin_reply_support_ticket`, `admin_review_member_report`, `admin_review_risk_flag`, `admin_review_verification_request`, `admin_revoke_staff_permissions`, `admin_set_global_settings`, `admin_set_staff_permissions`, `are_users_blocked`, `cancel_amora_event`, `cancel_amora_group_date`, `create_amora_community`, `create_amora_community_post`, `create_amora_event`, `create_amora_group_date`, `create_amora_music_share`, `delete_amora_music_share`, `finish_amora_speed_date`, `get_amora_astrology_compatibility`, `get_amora_boosted_profile_ids`, `get_amora_community_member_counts`, `get_amora_entitlement_status`, `get_amora_event_rsvp_counts`, `get_amora_group_date_roster`, `get_amora_likes_received_priority`, `get_amora_nearby`, `get_amora_public_settings`, `get_amora_recommendations`, `get_amora_speed_date_status`, `get_amora_staff_access`, `get_amora_visible_profile_memberships`, `get_amora_visible_profile_skin_selections`, `is_amora_admin`, `is_amora_username_available`, `join_amora_speed_date_queue`, `leave_amora_speed_date`, `mark_amora_conversation_read`, `respond_amora_group_date`, `respond_amora_speed_date`, `save_amora_discovery_location`, `select_amora_profile_skin`, `send_amora_like`, `send_amora_priority_like`, `send_amora_super_like`, `set_amora_nearby_sharing`, `undo_last_amora_pass`, `unmatch_amora_member`
- Literal storage buckets (4): `chat-media`, `moments`, `profile-media`, `verification-selfies`
- Literal Edge Function invocations (4): `amora-turn-credentials`, `delete-account`, `initialize-paystack-payment`, `manage-push-subscription`

Dynamic RPC call sites were found and require runtime-path testing:
- `app.js`: `joined ? "leave_amora_community" : "join_amora_community"` — k = async () => { memberButton.disabled = true; const { error } = await supabase.rpc(joined ? "leave_amora_community" : "join_amora_community", { p_community_id: community.id }); if (error) { showToast(error.message || "Could not update membership.
- `app.js`: `rpc` — t.id } : { p_event_id: event.id }; const { error: actionError } = await supabase.rpc(rpc, args); if (actionError) { showToast(actionError.message || "Could not update your RSVP."); rsvp.disabled = false; return; } showToast(currentStatu

The static scan is complete for the five tracked JS/MJS files. This is not proof that every dynamic expression or server-side integration has been exercised; dynamic RPC dispatch and edge calls must be validated with authenticated test accounts.

## Source migration object map

The candidate bundles contain CREATE TABLE definitions for 32 distinct tables and CREATE FUNCTION definitions for 83 distinct public/private routines. The development-only schema inventory contains 31 tables and 68 public routines missing from production; `amora_global_settings` and some function definitions are redefinitions of objects that already exist in production.

### Table definitions and source migration
- `amora_admin_activity_log` — `supabase/migrations/20261214204709_admin_activity_log.sql`
- `amora_admin_staff_permission_audit` — `supabase/migrations/20261214204726_admin_staff_permission_audit.sql`
- `amora_admin_staff_permissions` — `supabase/migrations/20261214204714_admin_staff_permissions.sql`
- `amora_admins` — `supabase/migrations/20261214204316_identity_verification_admin_review.sql`
- `amora_communities` — `supabase/migrations/20261214204514_interest_communities.sql`
- `amora_community_members` — `supabase/migrations/20261214204514_interest_communities.sql`
- `amora_community_posts` — `supabase/migrations/20261214204514_interest_communities.sql`
- `amora_event_rsvps` — `supabase/migrations/20261214204519_events_group_meetups.sql`
- `amora_events` — `supabase/migrations/20261214204519_events_group_meetups.sql`
- `amora_global_settings` — `supabase/migrations/20261214204721_global_platform_settings.sql`
- `amora_group_date_members` — `supabase/migrations/20261214204507_group_dating.sql`
- `amora_group_dates` — `supabase/migrations/20261214204507_group_dating.sql`
- `amora_music_shares` — `supabase/migrations/20261214204526_music_discovery.sql`
- `amora_profile_boosts` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `amora_push_subscriptions` — `supabase/migrations/20261214204648_amora_push_subscriptions.sql`
- `amora_risk_flags` — `supabase/migrations/20261214204326_phone_and_risk_signals.sql`
- `amora_speed_date_queue` — `supabase/migrations/20261215214357_add_secure_speed_dating_sessions.sql`
- `amora_speed_date_sessions` — `supabase/migrations/20261215214357_add_secure_speed_dating_sessions.sql`
- `amora_support_ticket_audit` — `supabase/migrations/20261214204704_admin_support_centre.sql`
- `amora_support_tickets` — `supabase/migrations/20261214204652_amora_support_tickets.sql`
- `member_date_plans` — `supabase/migrations/20261214204439_safety_tools.sql`
- `member_discovery_locations` — `supabase/migrations/20261214204415_advanced_discover.sql`
- `member_entitlement_usage` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `member_match_profiles` — `supabase/migrations/20261214204333_compatibility_matching.sql`
- `member_message_preferences` — `supabase/migrations/20261214204422_advanced_messaging.sql`
- `member_notification_preferences` — `supabase/migrations/20261214204615_notification_preferences.sql`
- `member_profile_gallery` — `supabase/migrations/20261214204434_better_profiles.sql`
- `member_profile_public_details` — `supabase/migrations/20261214204434_better_profiles.sql`
- `member_safety_settings` — `supabase/migrations/20261214204439_safety_tools.sql`
- `message_reactions` — `supabase/migrations/20261214204422_advanced_messaging.sql`
- `profile_super_likes` — `supabase/migrations/20261214204415_advanced_discover.sql`
- `verification_requests` — `supabase/migrations/20261214204311_identity_verification.sql`

### Function definitions and source migration
- `private.amora_notification_allowed` — `supabase/migrations/20261214204615_notification_preferences.sql`
- `private.amora_notification_quiet_hours` — `supabase/migrations/20261214204642_notification_quiet_hours_and_grouping.sql`
- `private.create_match_notifications` — `supabase/migrations/20261214204615_notification_preferences.sql`
- `private.create_message_notification` — `supabase/migrations/20261214204621_notification_event_triggers.sql`
- `private.handle_new_amora_user` — `supabase/migrations/20261216072844_prevent_duplicate_username_signup_failures.sql`
- `private.notify_amora_community_post` — `supabase/migrations/20261214204631_community_event_notification_events.sql`
- `private.notify_amora_event_cancelled` — `supabase/migrations/20261214204631_community_event_notification_events.sql`
- `private.notify_amora_event_rsvp` — `supabase/migrations/20261214204631_community_event_notification_events.sql`
- `private.notify_amora_moment_comment` — `supabase/migrations/20261214204625_moment_notification_events.sql`
- `private.notify_amora_moment_like` — `supabase/migrations/20261214204625_moment_notification_events.sql`
- `private.notify_amora_music_share` — `supabase/migrations/20261214204637_music_discovery_notification_events.sql`
- `public.activate_amora_profile_boost` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.admin_get_global_settings` — `supabase/migrations/20261214204721_global_platform_settings.sql`
- `public.admin_get_payment_overview` — `supabase/migrations/20261214204659_admin_payment_reporting.sql`
- `public.admin_list_activity_log` — `supabase/migrations/20261214204709_admin_activity_log.sql`
- `public.admin_list_member_reports` — `supabase/migrations/20261214204449_member_report_moderation.sql`
- `public.admin_list_risk_flags` — `supabase/migrations/20261214204326_phone_and_risk_signals.sql`
- `public.admin_list_staff_permission_audit` — `supabase/migrations/20261214204726_admin_staff_permission_audit.sql`
- `public.admin_list_staff_permissions` — `supabase/migrations/20261214204714_admin_staff_permissions.sql`
- `public.admin_list_support_tickets` — `supabase/migrations/20261214204704_admin_support_centre.sql`
- `public.admin_list_verification_requests` — `supabase/migrations/20261214204316_identity_verification_admin_review.sql`
- `public.admin_reply_support_ticket` — `supabase/migrations/20261214204704_admin_support_centre.sql`
- `public.admin_review_member_report` — `supabase/migrations/20261214204449_member_report_moderation.sql`
- `public.admin_review_risk_flag` — `supabase/migrations/20261214204326_phone_and_risk_signals.sql`
- `public.admin_review_verification_request` — `supabase/migrations/20261214204316_identity_verification_admin_review.sql`
- `public.admin_revoke_staff_permissions` — `supabase/migrations/20261214204714_admin_staff_permissions.sql`
- `public.admin_set_global_settings` — `supabase/migrations/20261214204721_global_platform_settings.sql`
- `public.admin_set_staff_permissions` — `supabase/migrations/20261214204714_admin_staff_permissions.sql`
- `public.amora_current_membership_plan` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.amora_list_owned_storage_objects` — `supabase/migrations/20261214204606_account_deletion_audit.sql`
- `public.cancel_amora_event` — `supabase/migrations/20261214204519_events_group_meetups.sql`
- `public.cancel_amora_group_date` — `supabase/migrations/20261214204507_group_dating.sql`
- `public.capture_amora_report_risk_signal` — `supabase/migrations/20261214204326_phone_and_risk_signals.sql`
- `public.capture_amora_staff_permission_change` — `supabase/migrations/20261214204726_admin_staff_permission_audit.sql`
- `public.capture_amora_support_admin_activity` — `supabase/migrations/20261214204709_admin_activity_log.sql`
- `public.create_amora_community` — `supabase/migrations/20261214204514_interest_communities.sql`
- `public.create_amora_community_post` — `supabase/migrations/20261214204514_interest_communities.sql`
- `public.create_amora_event` — `supabase/migrations/20261214204519_events_group_meetups.sql`
- `public.create_amora_group_date` — `supabase/migrations/20261214204507_group_dating.sql`
- `public.create_amora_music_share` — `supabase/migrations/20261214204526_music_discovery.sql`
- `public.delete_amora_music_share` — `supabase/migrations/20261214204526_music_discovery.sql`
- `public.enforce_profile_skin_membership` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.finish_amora_speed_date` — `supabase/migrations/20261215214633_add_finish_speed_date_rpc.sql`
- `public.get_amora_astrology_compatibility` — `supabase/migrations/20261215214907_add_astrology_compatibility_lookup.sql`
- `public.get_amora_boosted_profile_ids` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.get_amora_community_member_counts` — `supabase/migrations/20261214204514_interest_communities.sql`
- `public.get_amora_entitlement_status` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.get_amora_event_rsvp_counts` — `supabase/migrations/20261214204519_events_group_meetups.sql`
- `public.get_amora_group_date_roster` — `supabase/migrations/20261214204507_group_dating.sql`
- `public.get_amora_likes_received` — `supabase/migrations/20261214204415_advanced_discover.sql`
- `public.get_amora_likes_received_priority` — `supabase/migrations/20261215214101_add_priority_likes.sql`
- `public.get_amora_nearby` — `supabase/migrations/20261214204415_advanced_discover.sql`
- `public.get_amora_public_settings` — `supabase/migrations/20261215044517_public_feature_flags_and_maintenance.sql`
- `public.get_amora_recommendations` — `supabase/migrations/20261214204333_compatibility_matching.sql`
- `public.get_amora_speed_date_status` — `supabase/migrations/20261215214357_add_secure_speed_dating_sessions.sql`
- `public.get_amora_staff_access` — `supabase/migrations/20261215045013_support_staff_scope_enforcement.sql`
- `public.get_amora_visible_profile_memberships` — `supabase/migrations/20261215081616_visible_profile_membership_labels.sql`
- `public.get_amora_visible_profile_skin_selections` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.is_amora_admin` — `supabase/migrations/20261214204316_identity_verification_admin_review.sql`
- `public.is_amora_app_available` — `supabase/migrations/20261215044829_maintenance_row_level_gate.sql`
- `public.is_amora_feature_enabled` — `supabase/migrations/20261215044803_feature_flag_row_level_enforcement.sql`
- `public.is_amora_staff_scope` — `supabase/migrations/20261215045013_support_staff_scope_enforcement.sql`
- `public.is_amora_username_available` — `supabase/migrations/20261216072844_prevent_duplicate_username_signup_failures.sql`
- `public.join_amora_community` — `supabase/migrations/20261214204514_interest_communities.sql`
- `public.join_amora_speed_date_queue` — `supabase/migrations/20261215214357_add_secure_speed_dating_sessions.sql`
- `public.leave_amora_community` — `supabase/migrations/20261214204514_interest_communities.sql`
- `public.leave_amora_event` — `supabase/migrations/20261214204519_events_group_meetups.sql`
- `public.leave_amora_speed_date` — `supabase/migrations/20261215214357_add_secure_speed_dating_sessions.sql`
- `public.mark_amora_conversation_read` — `supabase/migrations/20261214204422_advanced_messaging.sql`
- `public.process_amora_membership_payment` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.protect_profile_verified_flag` — `supabase/migrations/20261214204316_identity_verification_admin_review.sql`
- `public.remove_match_after_block` — `supabase/migrations/20261214204445_blocked_members_unmatching.sql`
- `public.respond_amora_group_date` — `supabase/migrations/20261214204507_group_dating.sql`
- `public.respond_amora_speed_date` — `supabase/migrations/20261215214357_add_secure_speed_dating_sessions.sql`
- `public.rsvp_amora_event` — `supabase/migrations/20261214204519_events_group_meetups.sql`
- `public.save_amora_discovery_location` — `supabase/migrations/20261214204415_advanced_discover.sql`
- `public.select_amora_profile_skin` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.send_amora_like` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.send_amora_priority_like` — `supabase/migrations/20261215214101_add_priority_likes.sql`
- `public.send_amora_super_like` — `supabase/migrations/20261214204600_membership_entitlements.sql`
- `public.set_amora_nearby_sharing` — `supabase/migrations/20261214204415_advanced_discover.sql`
- `public.undo_last_amora_pass` — `supabase/migrations/20261214204415_advanced_discover.sql`
- `public.unmatch_amora_member` — `supabase/migrations/20261214204445_blocked_members_unmatching.sql`

## Candidate bundle sequence

1. `supabase/production/drafts/20261216_candidate_bundle_01_DRAFT.sql`
2. `supabase/production/drafts/20261216_candidate_bundle_02_DRAFT.sql`
3. `supabase/production/drafts/20261216_candidate_bundle_03_DRAFT.sql`
4. `supabase/production/drafts/20261216_candidate_bundle_04_DRAFT.sql`
5. `supabase/production/drafts/20261216_candidate_bundle_05_DRAFT.sql`
6. `supabase/production/drafts/20261216_candidate_bundle_06_DRAFT.sql`
7. `supabase/production/drafts/20261216_candidate_bundle_07_DRAFT.sql`

Together these preserve the source order of all 80 post-baseline development migrations. The development core schema snapshot is intentionally excluded because production already has its own baseline and its own migration history. The bundles are staging candidates, not an approved production deployment.

## Known production baseline differences to resolve before staging sign-off

- Production has 18 applied migrations; development has 81.
- Two existing foreign keys have different delete behavior:
  - `amora_global_settings.updated_by`: production `ON DELETE SET NULL`, development `ON DELETE RESTRICT`.
  - `membership_payments.user_id`: production `ON DELETE CASCADE`, development `ON DELETE SET NULL`.
- Notification event columns and foreign keys depend on community, event and music-share tables created later in the candidate sequence.
- Production's notification type check currently allows only `new_match`; event-specific notification types and triggers require the later notification migrations.
- The development source removes the duplicate match-notification trigger; final production trigger state must contain one canonical match notification trigger.
- Residual API-role `TRUNCATE`, `TRIGGER` and `REFERENCES` grants remain on four production tables and must be revoked in the final hardening sequence.
- RLS/storage policies, indexes, constraints and triggers are summarized in `AMORA_GROUP_1_POLICY_AND_CATALOG_DIFF.md`.

## Status

- [x] Static client dependency scan across all five JS/MJS files.
- [x] Dynamic RPC dispatch sites recorded.
- [x] Missing table/function source definitions mapped to candidate source migration files.
- [x] Seven ordered staging-only candidate bundles created.
- [ ] Full semantic review of every migration operation and production-baseline interaction.
- [ ] Resolve FK delete-behavior decisions.
- [ ] Run staging bundles against a production clone and verify all client journeys.


## Identity verification client and storage notes

- Member flow checks current request; pending/approved cannot submit again; rejected can submit a replacement.
- Current replacement sequence uploads new object, deletes old rejected DB row, then inserts the new row. It does not delete the old selfie object, leaving an orphan.
- On failed request insert, the client attempts to remove the newly uploaded object, but dev storage policies have no owner DELETE rule; this cleanup may fail.
- Admin queue uses `admin_list_verification_requests()`, creates 90-second signed URLs, and submits approve/reject decisions through `admin_review_verification_request()`.
- Fix client replacement to read old `selfie_path`, delete old object before deleting row, and check cleanup errors. Add storage owner DELETE policy, plus safe cleanup for failed insert and account deletion.
- Never expose raw selfie paths as public URLs. Bucket remains private.


## Account deletion and safety UI cross-check — 2026-12-16

- The production-release `app.js` contains direct member report INSERT and block INSERT calls, so it needs the production report grants and block cleanup trigger described in the safety draft.
- The release branch's `app.js` does not contain the `unmatch_amora_member` RPC call/button, while the development client does. Do not assume the release UI has the newer unmatch flow; port and test it as a separate client release change.
- The development `delete-account` Edge Function requires a fresh auth session (auth_time within 10 minutes), matching typed email and confirmation phrase, enumerates all owned storage objects, deletes them in batches, then deletes the Auth user. It fails closed if storage enumeration/deletion fails. Production currently has no deployed `delete-account` function (from prior production Edge Function inventory), so the account deletion UI cannot be considered production-ready until deployed with required secrets and tested.
- The source account-deletion migration preserves payment audit records by setting `membership_payments.user_id` NULL on account deletion. Production still cascades; a separate production draft was created.
- Report rows currently cascade when either party's Auth user is deleted. Product owner approved anonymized retention on 2026-12-16; the production draft replaces both participant FKs with ON DELETE SET NULL and clears BOTH participant IDs plus free text when either participant deletes their account.


## Production-release safety UI gap — verified 2026-12-16

Exact scan of release-branch `index.html` and `app.js` confirms the current release has basic Discover report/block actions (direct inserts), but it does not contain the blocked-members management panel, admin report queue UI, identity-verification admin UI, account-deletion UI, or the development unmatch RPC call. The development branch contains these newer UI components/calls. Therefore backend migrations alone will not make the full safety/moderation/account-deletion experience available in the current release. Port these client components with their matching HTML/CSS and test them as a separate release change after the database dependencies are ready.


## Anonymized moderation queue compatibility — 2026-12-16

The development admin queue explicitly labels reports with NULL `reported_user_id` as “Anonymized report”; it also uses a generic reporter label when `reporter_display_name` and `reporter_username` are NULL. The approved deletion trigger now clears both participant IDs, so the queue does not resolve either participant's profile. The release branch still lacks this admin queue and must receive a tested client port separately.

## Direct client RPC parity recheck — 2026-12-17

A fresh scan of the prelaunch browser client found 56 literal `supabase.rpc(...)` names. A read-only comparison against the development schema found all 56 routines present there. The production schema currently contains only three of these names: `are_users_blocked`, `get_amora_public_settings`, and `get_amora_visible_profile_memberships`; the remaining 53 direct client RPCs are absent from production.

The 52 absent routine names covered by candidate bundles 01–07 were checked against their source definitions; the additional `get_amora_visible_profile_skin_selections` routine is covered by the separate tier-based skin entitlement draft. The three existing production routines still require their previously documented body/security reconciliation, not blind replacement. This is source-coverage evidence only: no production or development SQL was applied.
