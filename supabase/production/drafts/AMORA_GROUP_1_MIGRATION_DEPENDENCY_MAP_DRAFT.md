# AmoraConnect Group 1 — Preliminary Migration Dependency Map (DRAFT)

**Status:** Planning artifact only. Not executable SQL.  
**Source:** Development branch `amora-prelaunch`; production baseline is the live project `jxhisqoyacqxpgcadsom`.  
**Important:** Several source migration headers explicitly say they are for a separate development database and must not be applied to production. This map is for dependency analysis, not permission to replay those migrations.

## Phase 0 — Production baseline and shared-table compatibility

Start from the existing production schema, not the development core snapshot.

- Existing production foundation: profiles, private user details, likes/passes, matches, conversations/messages, membership payments/subscriptions, skin purchases/selections, Moments/comments/likes, notifications, reports, blocks, and global settings.
- Review shared-table deltas before feature work:
  - profile verification/incognito columns;
  - message type/media/read metadata;
  - Moment expiry;
  - notification event foreign keys;
  - moderation review metadata;
  - all associated checks, indexes, triggers, grants and policies.

Source candidates to inspect (do not blindly replay):
- `20261214204311_identity_verification.sql`
- `20261214204422_advanced_messaging.sql`
- `20261214204455_moments_24_hour_stories.sql`
- `20261214204449_member_report_moderation.sql`
- later incognito and policy-hardening migrations.

## Phase 1 — Shared member profile and preference foundations

Likely prerequisites for multiple later features:
- `member_match_profiles`
- `member_profile_public_details`
- `member_discovery_locations`
- `member_safety_settings`
- `member_message_preferences`
- `member_notification_preferences`
- `member_date_plans`
- `member_profile_gallery`
- membership usage/entitlement accounting

Source migrations to inspect:
- `20261214204333_compatibility_matching.sql`
- `20261214204415_advanced_discover.sql`
- `20261214204434_better_profiles.sql`
- `20261214204439_safety_tools.sql`
- `20261214204600_membership_entitlements.sql`
- `20261214204615_notification_preferences.sql`
- `20261215061648_discover_age_distance_preferences.sql`
- `20261215212822_add_incognito_profile_privacy.sql`

## Phase 2 — Messaging and Moments

Messaging:
- extend `messages` with the required message type, media metadata, duration and read receipt fields;
- add `message_reactions`;
- provision private `chat-media` storage and matched-member policies;
- verify conversation/match membership and block checks on every path.

Source migrations:
- `20261214204422_advanced_messaging.sql`
- `20261214204828_security_and_policy_hardening.sql`
- `20261215213029_tighten_media_storage_policies.sql`

Moments:
- add expiry semantics and active-only read visibility;
- preserve existing moderation state and owner visibility;
- verify Moment media bucket and object policies separately.

Source migration:
- `20261214204455_moments_24_hour_stories.sql`

## Phase 3 — Safety and verification

Objects include:
- `verification_requests`
- `amora_risk_flags`
- moderation review metadata and admin review functions.

Source migrations:
- `20261214204311_identity_verification.sql`
- `20261214204316_identity_verification_admin_review.sql`
- `20261214204321_lock_verification_member_updates.sql`
- `20261214204326_phone_and_risk_signals.sql`
- `20261214204449_member_report_moderation.sql`

Security requirement: members must not be able to self-approve verification or change moderator review metadata. Admin review paths require a trusted server-side/admin authorization model.

## Phase 4 — Social discovery extensions

Feature-specific groups and their likely source migrations:

- Group dates: `amora_group_dates`, `amora_group_date_members`; `20261214204507_group_dating.sql`.
- Communities: `amora_communities`, `amora_community_members`, `amora_community_posts`; `20261214204514_interest_communities.sql`.
- Events: `amora_events`, `amora_event_rsvps`; `20261214204519_events_group_meetups.sql`.
- Music sharing: `amora_music_shares`; `20261214204526_music_discovery.sql`.
- Boosts: `amora_profile_boosts`; entitlement and boost-related migrations.
- Priority likes: extend `profile_likes`; `20261215214101_add_priority_likes.sql`.
- Speed dating: `amora_speed_date_queue`, `amora_speed_date_sessions`; `20261215214357_add_secure_speed_dating_sessions.sql` and subsequent hardening migrations.
- Astrology compatibility: `20261215214907_add_astrology_compatibility_lookup.sql` and `20261215215104_limit_astrology_to_visible_adult_profiles.sql`.

These should be separately feature-gated until their full tables, RPCs, privileges, RLS, Realtime/storage dependencies and Edge Function paths are ready.

## Phase 5 — Admin, staff, support and global controls

Objects include:
- `amora_admins`
- `amora_admin_staff_permissions`
- `amora_admin_staff_permission_audit`
- `amora_admin_activity_log`
- `amora_support_tickets`
- `amora_support_ticket_audit`
- `amora_global_settings`
- supporting risk and verification review paths.

Source migrations:
- `20261214204659_admin_payment_reporting.sql`
- `20261214204704_admin_support_centre.sql`
- `20261214204709_admin_activity_log.sql`
- `20261214204714_admin_staff_permissions.sql`
- `20261214204721_global_platform_settings.sql`
- `20261214204726_admin_staff_permission_audit.sql`
- `20261214204828_security_and_policy_hardening.sql`
- `20261215044517_public_feature_flags_and_maintenance.sql`
- subsequent feature-flag and maintenance enforcement migrations.

Admin and staff functions must be reviewed one by one for SECURITY DEFINER use, fixed search_path, auth checks, grants, and scope checks. Do not grant staff owner privileges.

## Phase 6 — Notifications, storage and cross-cutting hardening

- notification event relationships/triggers for Moments, communities, events and music;
- push subscription storage;
- private media buckets and least-privilege object policies;
- feature/maintenance gates;
- incognito visibility rules across discovery and interactions;
- foreign-key indexes and policy consolidation.

Relevant source migrations include:
- `20261214204621_notification_event_triggers.sql`
- `20261214204625_moment_notification_events.sql`
- `20261214204631_community_event_notification_events.sql`
- `20261214204637_music_discovery_notification_events.sql`
- `20261214204648_amora_push_subscriptions.sql`
- `20261215213029_tighten_media_storage_policies.sql`
- `20261215213356_enforce_incognito_across_discovery_endpoints.sql`
- `20261215213416_remove_broad_feature_and_maintenance_rls_policies.sql`
- `20261215213452_complete_incognito_rls_visibility_rules.sql`
- `20261216063554_add_missing_foreign_key_indexes.sql`
- `20261216063710_consolidate_member_profile_and_payment_policies.sql`

## Required work before this becomes a migration plan

- [ ] Read every source migration in full, not only its filename/header.
- [ ] Extract every created/altered table, column, index, trigger, policy, grant, bucket and function.
- [ ] Compare each operation with production and mark it as absent, already present, or conflicting.
- [ ] Resolve ordering and dependencies, including functions called by policies/triggers.
- [ ] Reconcile source migration history with the production baseline; do not insert the dev migration history as if it had run on production.
- [ ] Review every SECURITY DEFINER function and public EXECUTE grant.
- [ ] Review storage bucket/object policies and realtime policies.
- [ ] Validate the complete migration sequence on an isolated staging database.
- [ ] Generate a production-specific migration sequence and test it against a client with matching feature gates.

**No production SQL has been executed as part of this planning map.**


## Source migration review — first critical tranche (2026-12-16)

The following source files were opened and read in full from `amora-prelaunch`:

- `20261214204311_identity_verification.sql`
- `20261214204422_advanced_messaging.sql`
- `20261214204455_moments_24_hour_stories.sql`
- `20261214204449_member_report_moderation.sql`
- `20261214204621_notification_event_triggers.sql`
- `20261215213029_tighten_media_storage_policies.sql`
- `20261215212822_add_incognito_profile_privacy.sql`
- `20261216063554_add_missing_foreign_key_indexes.sql`
- `20261216063710_consolidate_member_profile_and_payment_policies.sql`

Important implementation notes from those sources:

1. **Identity verification:** the source creates `verification_requests`, adds `profiles.is_verified`, enforces member-owned selfie paths, and creates a private 5 MiB `verification-selfies` bucket. Its member update policy must not be copied without the later admin-review and member-update-lock migrations. The source file itself warns not to run on production.
2. **Advanced messaging:** the source adds message metadata, reactions, a private 20 MiB `chat-media` bucket and matched-member object policies. A later section adds `read_at`, member read-receipt preferences and a SECURITY DEFINER read RPC with an empty search_path. The complete source must be reconciled as a unit, including later hardening.
3. **Moments:** the source backfills expiry to creation + 24 hours, makes it non-null, constrains expiry and replaces read policies for active Moments/comments/likes. Production has no `expires_at` yet, so backfill semantics must be included in the production plan.
4. **Report moderation:** the source adds reviewer metadata and admin-only review RPCs. The RPCs use SECURITY DEFINER and an empty search_path, and explicitly revoke public/anon execution. These access controls are required, not optional.
5. **Notification triggers:** the source creates private SECURITY DEFINER helpers with an empty search_path, creates match/message notification triggers and respects member preferences. Its event-type handling must be reconciled with the later event-specific notification migrations and the actual production notification constraints.
6. **Incognito:** the source rewrites discovery/like visibility and profile SELECT policies. It depends on the incognito column and matching visibility predicates. Policy consolidation later changes the final policy shape, so only the final reviewed policy set should be migrated.
7. **Indexes:** the listed FK-index migration refers to numerous dev-only tables/columns. It cannot be run wholesale against production; only indexes for objects that exist after their prerequisites should be included.
8. **Policy consolidation:** this migration drops/replaces multiple profile and payment policies and depends on helper functions such as app availability, feature flags and admin checks. It must be applied only after those helpers and their own authorization rules have been validated.

This tranche is a source review, not a completed security sign-off. The remaining source migrations still need full inspection, and the final function definitions/policies must be reconciled with the actual production catalog.

## Newly confirmed blockers before a safe production migration

- Production's `notifications.type` constraint currently permits only `new_match`, while development's notification workflow also uses other event types. Event-type constraints must be explicitly widened in the correct dependency order, not bypassed.
- Production currently lacks the three development storage buckets listed above. Their privacy settings and per-object policies must be created from reviewed source definitions.
- Production's existing schema is a smaller pre-feature foundation; the development core snapshot is not a safe baseline.
- The final migration cannot be validated until an isolated staging database exists. No staging database has been created and no paid staging cost has been approved.

**Current source review progress:** 9 high-priority migration files read in full; this does not satisfy the requirement to inspect every source migration.
