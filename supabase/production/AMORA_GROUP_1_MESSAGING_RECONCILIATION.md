# Messaging and private chat media reconciliation

**Status:** Production-specific draft and isolated test fixture prepared; no production changes applied.

## Read-only production baseline
- `public.messages` contains only `id`, `conversation_id`, `sender_id`, `body` (NOT NULL), and `created_at`.
- Existing message RLS restricts reads and inserts to matched participants and blocks access when either participant has blocked the other.
- `public.message_reactions` is absent.
- The `chat-media` Storage bucket is absent. Current buckets are public `avatars` (5 MB, image-only) and private `moments`.
- Existing public `are_users_blocked(uuid,uuid)` is a security boundary and is reused unchanged.
- Production has no `mark_amora_conversation_read(uuid)` function.

## Older client expectations
The older `amora-prelaunch` client selects `message_type`, `media_path`, `duration_seconds`, and `read_at`; it inserts `media_mime_type`; it uses `message_reactions`, private `chat-media`, and calls `mark_amora_conversation_read`.
The client preserves the production NOT NULL `messages.body` contract by inserting labels such as Photo, Video, and Voice message. The draft keeps this contract; no media-only NULL body is introduced.
Uploads are removed when message-row insertion fails. That cleanup behavior should remain.

## Prepared staging artifacts
- `supabase/production/drafts/20261224_private_chat_media_reactions_DRAFT.sql`
- `tests/sql/messaging/bootstrap.sql`
- `tests/sql/messaging/assertions.sql`

The draft adds typed message metadata, a private 20 MB chat-media bucket, participant-only Storage policies, reactions restricted to the four client emoji, and a SECURITY DEFINER read-receipt RPC. It does not weaken or replace `are_users_blocked`.

## Release gates
1. Pass isolated SQL/RLS/Storage tests.
2. Confirm active release client branch and deliberately port the old chat UI only after schema and RPC compatibility is validated.
3. Keep production unchanged until separately approved.

## Active release client status

The current `main` and `amora/release-prep-2026-12-18` `app.js` files do not contain the richer media/reaction/read-receipt client calls found on `amora-prelaunch`. The draft staging branch now contains the chat attachment/voice controls, private signed-media rendering, reactions, read receipts, upload cleanup, and PWA cache updates. These changes remain on the draft staging branch and have not been merged into the active release branch. Do not assume the older prelaunch client is already part of the release candidate.
