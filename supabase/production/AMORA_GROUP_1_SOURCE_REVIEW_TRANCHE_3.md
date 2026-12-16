# Group 1 — Source migration review tranche 3

**Reviewed:** 2026-12-16  
**Source branch:** `amora-prelaunch`  
**Execution:** Read-only source review. No SQL executed against production or development.

## Files reviewed in full

- `20261214204326_phone_and_risk_signals.sql`
- `20261214204333_compatibility_matching.sql`
- `20261214204415_advanced_discover.sql`
- `20261214204427_voice_video_calls.sql`
- `20261214204439_safety_tools.sql`
- `20261214204445_blocked_members_unmatching.sql`
- `20261214204606_account_deletion_audit.sql`
- `20261214204642_notification_quiet_hours_and_grouping.sql`
- `20261214204648_amora_push_subscriptions.sql`
- `20261214204652_amora_support_tickets.sql`

## Dependency and compatibility findings

### Risk signals and reports
- Creates `amora_risk_flags`; depends on `member_reports.reported_user_id`, `reporter_id`, `reason`, and `created_at`, plus `public.is_amora_admin()` and `profiles`.
- The AFTER INSERT trigger aggregates independent reporters over 24 hours and writes a moderation signal. This is a review queue signal, not an automated account sanction.
- Keep the table inaccessible to anon/authenticated direct access. Admin access remains through the gated RPCs.
- Validate that the production report reason values include `underage`; otherwise that branch never fires. Confirm indexes support the 24-hour reporter aggregation.

### Compatibility matching
- Creates private `member_match_profiles` with interests, lifestyle tags, relationship intention, gender preferences and personality answers.
- Its recommendation RPC depends on `profiles.is_discoverable`, `profiles.visibility`, `profiles.is_verified`, likes, passes, blocks and the current user's preference row.
- The result includes age and profile fields; ensure the final incognito, adult-only and visibility enforcement is applied to this RPC after it is created.
- The score assigns 100 to the intention component once candidate compatibility filters pass; it does not provide a graded intention score. This is internally consistent with the current binary filter but should be documented as such.
- RLS is owner-only. The table stores sensitive dating preferences and should not be readable by other members through direct table access.

### Advanced Discover
- Creates `profile_super_likes` with IF NOT EXISTS; the later entitlement migration also creates it. Preserve one reconciled final definition and do not assume the duplicate CREATE statements imply duplicate objects.
- Adds owner-only pass deletion and RPC-based undo; the later entitlement RPC adds quota checks. The final security model must revoke direct delete if quota enforcement is intended to be exclusively server-side.
- Adds `member_discovery_locations` with exact coordinates. Direct table access is owner-only; nearby RPC returns a distance rounded to 5 km. Exact coordinates must never be returned to other members.
- `get_amora_nearby` filters visibility, blocks, likes and passes. It must be reconciled with final incognito and adult-only guards.
- `set_amora_nearby_sharing` can only change the caller's own row by auth.uid() predicate. A null auth context updates no rows.

### Voice/video calls and Realtime
- No call media is stored in the database; Realtime carries ephemeral signaling only.
- Private Realtime policies validate conversation membership through matches and block status. Confirm the Realtime publication/feature configuration is enabled separately; SQL policies alone do not prove the channel works.
- These policies are scoped by topic prefix and conversation UUID. Runtime tests must verify malformed/foreign conversation topics are denied for both send and receive.

### Safety tools
- Creates owner-only `member_safety_settings` and `member_date_plans`.
- Emergency contact phone is constrained to E.164 format; venue/name fields have bounded lengths.
- The migration grants SELECT/INSERT/UPDATE but not DELETE. Decide whether users need to remove or clear a saved contact/date plan; if so, add an explicit owner-only delete policy/grant rather than broadening access.

### Block and unmatch
- Unmatch deletes both directions of likes and then the member's match, only when caller participates in the match.
- Blocking removes likes and matches after block insertion. The final source must keep this trigger installed exactly once and ensure it does not duplicate existing match-removal logic.
- Runtime test both block directions and confirm conversations/messages retention or deletion matches the product's privacy policy.

### Account deletion / payment history
- Alters `membership_payments.user_id` to nullable and changes FK from ON DELETE CASCADE to ON DELETE SET NULL, preserving transaction audit rows without retaining a deleted member link.
- This is a material business/data-retention decision. It matches the development schema but conflicts with production's current ON DELETE CASCADE FK. It must be deliberately approved as the desired payment audit policy before production SQL is built.
- `amora_list_owned_storage_objects(uuid)` is service_role-only and checks the JWT role claim. Account deletion Edge Function must use service_role, enumerate all owned bucket objects, delete them, then remove auth user; test partial-failure/retry behavior so orphaned personal media is not left behind.

### Notification quiet hours and grouping
- Extends notification preferences with quiet-hours settings, timezone and grouping.
- Invalid timezone strings fall back to UTC; quiet-hours interval handles both daytime and overnight windows.
- Preference gating suppresses only enumerated notification categories; security, account and billing messages remain outside the quiet-hours list. Confirm this is intentional and documented.
- The migration replaces the shared private notification helper. Apply it after all notification event migrations so the final function includes every emitted event category.

### Push subscriptions
- Push endpoint and cryptographic key material is stored in `amora_push_subscriptions`; direct anon/authenticated access is revoked, service_role only.
- Keep all push subscription reads/writes inside trusted Edge Functions. Never return `p256dh` or `auth_key` to a member-facing query.
- The migration grants service_role SELECT on notifications. Verify any needed UPDATE/read-state privileges against the actual push sender; do not grant client access to subscription rows.
- Production still needs verified VAPID secrets and runtime delivery tests; schema presence is not proof of push delivery.

### Support tickets
- Members can insert and read their own tickets; staff replies/status changes are intended to be server-side.
- Later admin support migrations introduce audit and staff-scope enforcement. Apply the full admin chain before exposing staff RPCs.
- Ensure the final staff RPC checks both admin/staff scope and records an audit event; a broad admin-only gate is not a substitute for scoped staff permissions.

## Newly highlighted release gates

1. Explicitly decide payment-history retention: production currently cascades payment rows on auth-user deletion, while development preserves anonymized payment rows via SET NULL.
2. Review the final function definitions for recommendations, nearby discovery, super likes, pass undo and incognito after all later hardening migrations; do not transplant intermediate definitions.
3. Add runtime tests for exact-location privacy, Realtime call-topic isolation, both block directions, account deletion cleanup/retry, and push secret isolation.
4. Confirm whether safety contacts/date plans should support deletion.
5. Check production's report reason enum/text values and report table column names before installing the risk trigger.
6. Verify all emitted notification types are covered by the final preferences/quiet-hours helper.

## Status

This tranche documents another 10 migrations. It does not complete Group 1. Remaining work includes full semantic review of the remaining source set, production-specific migration packaging, and runtime validation. No production schema, policy, data, storage, or auth records were changed.


## Additional live catalog verification — critical notification mismatch

Read-only SQL was run against both the production and development projects after this source review.

- Both projects still have `notifications.type` constrained to exactly `new_match`.
- Both projects still declare `notifications.match_id` as NOT NULL.
- Development has the additional nullable columns `moment_id`, `community_id`, `event_id`, and `music_share_id`; production does not yet have those columns.
- Source event triggers insert `moment_like`, `moment_comment`, `community_post`, `event_rsvp`, `event_cancelled`, and `music_share` notifications without a `match_id`. The message trigger emits `new_message` and does supply a match_id.

**Impact:** In the current catalog state, the new event inserts are rejected by the type check; even after relaxing the type check, the Moment/community/event/music inserts would still fail because `match_id` is NOT NULL. This is a concrete source-to-schema incompatibility, not merely a test concern.

A clearly marked draft correction has been added at:
`supabase/production/drafts/20261216_notifications_schema_compatibility_DRAFT.sql`

The draft relaxes `match_id` nullability and replaces the one-value type check with the eight currently identified event types. It has NOT been executed. Before approval, complete an exhaustive scan of every notification producer in client code, SQL, and Edge Functions to confirm no additional type values exist, then test all event paths in a disposable database.
