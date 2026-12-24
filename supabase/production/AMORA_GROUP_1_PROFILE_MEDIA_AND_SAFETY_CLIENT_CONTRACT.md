# Profile media and personal safety — client contract findings

**Status:** Read-only development-source cross-check; no production changes.
**Date:** 2026-12-24

## Profile media

The development client calls `member_profile_gallery` and `member_profile_public_details` for profile enrichment. The gallery UI allows up to 12 extra photos, but the source table constrains `position` to 0–5. These limits must be reconciled before gallery release: either widen the DB check to 0–11 or reduce the UI cap to six.

The voice-intro replacement flow has a table mismatch: it reads the old `voice_intro_path` from `member_match_profiles`, but writes the new path to `member_profile_public_details`. Read and write must use the same canonical table or old storage objects may be orphaned.

The UI restricts voice intros to 5 MB while the bucket permits 10 MB. The stricter client limit is acceptable, but keep user-facing error text aligned.

The source migration creates `profile-media` as a public bucket. Gallery images and voice introductions are therefore intentionally public assets when URLs are known; Storage URL secrecy is not privacy. Never store private emergency-contact or date-plan information in this bucket.

## Personal safety

The client reads and writes `member_safety_settings` and `member_date_plans`. The source migration scopes both tables to `auth.uid()`, which is the required privacy boundary. Add disposable cross-user tests proving a second member cannot select, update or delete another member's emergency contact or date plan.

Date-plan sharing uses the device share sheet or clipboard. The current implementation does not send a server-side notification or automatic emergency alert to the trusted contact. Product wording must not imply that Amora has notified that person.

## Messaging

The development client selects `message_type`, `media_path`, `duration_seconds`, and `read_at`, and accesses `message_reactions` and the `chat-media` bucket. These are absent from the live production baseline. Media is uploaded before the message row is inserted; on insert failure the uploaded object must be removed. The current candidate media-message schema conflicts with production's NOT NULL `messages.body` contract for media-only messages.

## Release gates

1. Reconcile gallery photo count and voice-path table mismatch before enabling profile gallery/voice intros.
2. Validate owner-only safety RLS with two distinct authenticated users before enabling emergency contact/date-plan tools.
3. Keep message media, reactions and read receipts disabled until schema, grants, private bucket policies, cleanup behavior and the text/media body contract pass isolated PostgreSQL tests.
