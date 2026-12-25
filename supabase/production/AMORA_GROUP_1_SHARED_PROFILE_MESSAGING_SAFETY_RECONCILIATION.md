# Shared profile, messaging, Moments and safety — live reconciliation

**Status:** Read-only production assessment; planning only.
**Project:** `jxhisqoyacqxpgcadsom`
**Date:** 2026-12-24
**Branch:** `production-shaped-staging-harness`

## Live baseline

### Existing core relations and exact columns

- `profiles`: `id, username, display_name, bio, avatar_url, country, visibility, is_discoverable, created_at, updated_at`.
- `messages`: `id, conversation_id, sender_id, body, created_at`. `body` is NOT NULL and has a trimmed length check of 1–5000 characters.
- `moments`: `id, user_id, media_path, media_type, caption, moderation_status, created_at`.
- `moment_likes`: `moment_id, user_id, created_at`.
- `moment_comments`: `id, moment_id, user_id, content, moderation_status, created_at`.
- `member_reports`: `id, reporter_id, reported_user_id, reason, details, status, created_at, reviewed_at`.
- `profile_likes`: `id, from_user_id, to_user_id, created_at`.
- `conversations`: `id, match_id, created_at`; `matches`: `id, user_a, user_b, created_at`.

Inspected live row counts: profiles 1; messages 0; Moments 0; reports 0. No production data was modified.

### Missing relations and fields

Absent tables: `member_safety_settings`, `member_date_plans`, `member_profile_public_details`, `member_profile_gallery`, `message_reactions`, `member_message_preferences`.

Absent profile fields: `is_verified`, `incognito_enabled`.
Absent message fields: `message_type`, `media_path`, `media_mime_type`, `duration_seconds`, `read_at`.
Absent Moment field: `expires_at`.
Absent report fields: `reviewed_by`, `review_note`.

Storage buckets: `moments` exists and is private. `profile-media` and `chat-media` are absent.

All inspected core tables have RLS enabled. None had FORCE ROW LEVEL SECURITY enabled.

## Live policy observations

- Profiles: authenticated owners can update their own row. Authenticated users can read their own profile or profiles with `is_discoverable=true` and visibility public/members. Incognito is not currently represented.
- Messages: select and insert are restricted to match participants and call `are_users_blocked(user_a,user_b)`. Sender must equal `auth.uid()`.
- Moments: authenticated owners can submit pending/delete own; select currently allows owner or approved Moment without an expiry predicate.
- Moment likes/comments: policies enforce approved Moments but do not check expiry.
- Reports: authenticated members can submit reports as themselves and read only reports they submitted.

## Migration safety decisions

### 1. Profile verification and incognito

Adding `is_verified` and `incognito_enabled` with defaults false is structurally additive. However, it is NOT safe to apply alone:
- Current owner UPDATE policy would otherwise let a member update `is_verified` unless a trusted admin trigger/column grant design is installed in the same release wave.
- Incognito is not effective until every profile visibility surface and every insert path (Discover, likes, boosts, nearby and related RPCs) observes it.
- The admin helper is absent in production, so the verification guard has a hard prerequisite.

**Disposition:** prepare columns only as part of a coordinated authorization migration; keep verification and incognito UI disabled until full policy/client coverage passes.

### 2. Messages and media

The existing `messages.body` is NOT NULL and requires non-empty text. The source migration's proposed media message types do not by themselves make media-only messages possible. The initial draft also omits some MIME-type enforcement and does not fully match the more mature development source.

**Disposition:** do not install the message media type constraint yet. First decide whether every media message carries a textual body/caption or whether the client contract requires nullable body; then update insert validation, RLS, MIME/size enforcement, Storage path ownership, and client code together. Keep read receipts/reactions as separate dependent features with their own RPC and preference tests.

### 3. Moments expiry

The live table has `created_at`, moderation status and media path. It has no `expires_at`; current read/like/comment policies do not exclude expired records. The table currently has zero rows, so a backfill is simple, but policies and Storage access must be changed as a single slice.

**Disposition:** suitable for a separate candidate migration after testing: add expiry, backfill `created_at + 24 hours`, enforce NOT NULL/check, and update Moment, likes, comments and private Storage policies together. Verify owner visibility and delete behavior remain intact. No cleanup/delete job is implied by expiry; expired rows may remain retained but unreadable.

### 4. Reports and moderation

`member_reports.reviewed_at` already exists. `reviewed_by` and `review_note` are absent. Moderation metadata must not become member-writable. Add it only with admin authorization helpers, server-derived reviewer identity, audit trail, and staff-scope separation.

### 5. Personal safety and profile extensions

The emergency-contact/date-plan tables and profile details/gallery tables are absent. The development sources are individually RLS-scoped, but profile gallery additionally requires a Storage bucket and folder-bound policies. Keep safety contacts private and never expose them through profile/public settings. These are independent additive feature slices, not prerequisites for base Discover or chat.

## Proposed dependency order

1. Complete and validate admin identity/helper foundation on disposable staging. Do not seed a production admin without verified owner identity and explicit authorization.
2. Add verified-profile guard and profile fields in a coordinated migration; test member vs admin writes.
3. Apply Moment expiry migration with all dependent RLS and Storage predicates in one transaction; test owner and non-owner paths.
4. Decide the message media body contract; then build media schema + private chat bucket + path/mime/size policies + client compatibility tests.
5. Add read-receipt preferences/RPC and message reactions as independent slices.
6. Add safety contacts/date plans and profile details/gallery with independent RLS, grants and Storage tests.
7. Add report review metadata only with admin/staff scope and audit controls.

## Draft dispositions

- `20261216_shared_profile_messaging_safety_foundation_DRAFT.sql`: do not use as-is. It adds `is_priority` directly to `profile_likes` without the atomic entitlement/quota RPC, and its media constraint is weaker than the source's MIME-aware constraint. Replace with separate migration slices.
- `20261217_shared_column_and_moment_expiry_DRAFT.sql`: useful candidate for Moment expiry, but its profile verification trigger depends on the absent `is_amora_admin()`; its media metadata still conflicts with the non-null message body contract. Split Moment expiry from profile and messaging changes.
- Development profile/safety/messaging migrations are source references, not replayable production migrations. The production baseline and migration history differ.

## Next engineering action

Create an isolated disposable test fixture matching the exact live definitions above, then extract a Moment-expiry-only migration and assertions for owner visibility, non-owner approved visibility, expired reads, likes, comments, and Storage. Keep it separate from profile admin controls and message media.

## Safety statement

This work used read-only production catalog and row-count queries. No DDL, DML, RLS policy, Storage bucket, feature flag, payment setting, secret, or deployed function was changed.
