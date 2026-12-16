# Group 1 — Source migration review tranche 2

**Reviewed:** 2026-12-16  
**Source branch:** `amora-prelaunch`  
**Target:** production-specific compatibility review only  
**Execution status:** No SQL from this review was executed against either database.

## Files read in full in this tranche

- `20261214204311_identity_verification.sql`
- `20261214204316_identity_verification_admin_review.sql`
- `20261214204321_lock_verification_member_updates.sql`
- `20261214204422_advanced_messaging.sql`
- `20261214204434_better_profiles.sql`
- `20261214204449_member_report_moderation.sql`
- `20261214204455_moments_24_hour_stories.sql`
- `20261214204600_membership_entitlements.sql`
- `20261214204615_notification_preferences.sql`
- `20261214204621_notification_event_triggers.sql`
- `20261214204625_moment_notification_events.sql`
- `20261214204631_community_event_notification_events.sql`
- `20261214204637_music_discovery_notification_events.sql`
- `20261215212822_add_incognito_profile_privacy.sql`
- `20261215213029_tighten_media_storage_policies.sql`
- `20261215213202_secure_membership_payment_records.sql`
- `20261215214101_add_priority_likes.sql`
- `20261216072844_prevent_duplicate_username_signup_failures.sql`
- `20261216072912_correct_signup_date_validation_regex.sql`

## Confirmed dependencies and compatibility requirements

1. **Verification:** create `verification_requests`, add `profiles.is_verified`, create the private `verification-selfies` bucket, and install member/admin policies and the verification protection trigger. The later lock migration revokes member UPDATE and retains owner DELETE only for rejected requests. The admin RPC requires the `amora_admins` foundation and a trusted, manually provisioned owner row.
2. **Messaging:** add `message_type`, `media_path`, `media_mime_type`, `duration_seconds`, and `read_at`; create `message_reactions` and `member_message_preferences`; add `mark_amora_conversation_read(uuid)`; create the private `chat-media` bucket. Its policies depend on existing `messages`, `conversations`, `matches`, and `are_users_blocked`.
3. **Profile extensions:** create `member_profile_public_details` and `member_profile_gallery`; create public `profile-media` with owner-folder upload/delete rules. The visibility policies rely on the production `profiles.is_discoverable` and `profiles.visibility` contract.
4. **Reports:** add `reviewed_by` and `review_note`; the review RPC depends on `is_amora_admin()`. Authenticated member report creation/read needs explicit table grants plus the reporter-only RLS policy from the complete policy set.
5. **Moments:** add and backfill `expires_at = created_at + interval '24 hours'`, then make it non-null and constrain it. Moment likes/comments and their notification triggers must be installed after the expiry column and notification dependencies exist.
6. **Entitlements:** creates `profile_super_likes`, `member_entitlement_usage`, and `amora_profile_boosts`; the RPCs depend on the existing membership subscription/payment and profile-skin schema.
7. **Notifications:** create `member_notification_preferences`; add event-specific notification columns only after the target tables exist; create the matching partial unique indexes before installing event triggers. The final notification type allowlist must be reconciled with every emitted type.
8. **Incognito and priority likes:** add `profiles.incognito_enabled` and `profile_likes.is_priority`; the incognito migration rewrites existing function definitions using guarded exact-text replacements and must be tested against the production function bodies before any execution.
9. **Payment security:** the policy migration assumes the relevant feature-flag and maintenance policies already exist. It must be applied as part of the final consolidated policy set, not in isolation.

## Review findings / release gates

- The first username-race migration contains a DOB regex expression that is superseded by the immediately following correction migration. The final function definition uses the explicit digit pattern `^[0-9]{4}-[0-9]{2}-[0-9]{2}$`. The production build must use the corrected final definition only; do not transplant the earlier intermediate definition.
- Verification is a multi-migration dependency chain. Do not grant members UPDATE on verification requests in the final state; the later lock migration deliberately revokes it.
- `verification-selfies` must remain private. The source creates it as private and limits member object paths to their own user ID; admin review is a separate authorized path.
- `chat-media` must remain private. Upload, read and delete paths are conversation/member scoped and require a current match with no block.
- `profile-media` is intentionally public in the source. Before production adoption, confirm that only non-sensitive profile gallery/voice assets are stored there; never place verification evidence or private chat media in it.
- The message media constraint allows text/sticker messages without media and image/video/voice messages only with a media path; voice duration is limited to 1–120 seconds when supplied. Preserve these checks.
- The Moment expiry backfill is data-changing and must be checked against production Moment rows and timestamps before deployment. Do not assume existing rows can be safely overwritten without a preflight count.
- Notification event migrations are strictly ordered: preferences → base match/message notification helpers → Moments → community/events → music. Their referenced target tables and notification columns/FKs must exist before trigger creation.
- The community/event/music notification migrations use partial unique indexes and matching partial-index conflict targets. Preserve the exact predicate/index alignment.
- Incognito function rewriting aborts if expected source text is absent. Production function definitions differ from development and must be reconciled by semantic review, not by blind replay.
- The payment policy cleanup removes prior feature/maintenance policies and replaces them with admin read policies. It must be reconciled with owner-read and service-role write paths in the complete final policy matrix.
- Priority-like and entitlement RPCs depend on several feature, maintenance, membership, block, and entitlement objects. They cannot be installed before their complete prerequisite set.

## Current decision

This tranche improves the source/dependency map but does **not** make Group 1 complete. The full 80-migration semantic review, production-specific SQL packaging, staging execution, and runtime client contract tests remain outstanding. No production schema, policy, data, or storage object was changed.
