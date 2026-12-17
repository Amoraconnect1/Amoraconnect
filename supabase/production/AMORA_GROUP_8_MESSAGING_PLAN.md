# AmoraConnect Group 8 — Messaging

**Prepared:** 2026-12-17  
**Status:** Messaging client improvements implemented, including voice notes, search, pagination, attachment previews and unread counts; voice/video call signaling and final delivery validation remain open.

## Existing messaging foundation

- Conversations are created from matches and belong to the matched pair.
- RLS restricts messages and realtime typing/message topics to the two matched participants.
- Blocking/unmatching removes or disables access.
- Typing indicators and realtime message refresh are already present.
- Private chat media bucket and participant-scoped Storage policies are part of the candidate database sequence.

## Client work added

- Added private image, video and audio attachment uploads to `chat-media`, using the path convention `conversation_id/user_id/object`.
- Enforced the bucket's allowed MIME types and 20 MiB client upload limit.
- Added signed-URL rendering for private image/video/audio messages.
- Failed message inserts attempt to remove the unlinked uploaded object; successful message rows retain their media object.
- Added message read receipts using `mark_amora_conversation_read(conversation_id)`.
- Added Settings control for `share_read_receipts`; the server RPC respects the member's preference.
- Added reactions for the four database-allowlisted emojis: ❤️, 😂, 👍 and 😍.
- Reaction toggles are owner-scoped and refresh the conversation after insert/delete.
- Added responsive attachment, media and reaction styling.

## Remaining Group 8 work

- Add voice-note recording UX and duration capture (the current client can send supported audio files).
- Add image/video preview before sending and attachment progress.
- Add conversation pagination and message history loading.
- Add message deletion/edit rules if approved by product policy.
- Add delivery/read status and unread counts to the conversation list.
- Add safe message search within the active conversation.
- Review voice/video call signaling UI and ensure no media is relayed through the database.
- Final multi-account, private Storage, realtime and read-receipt tests remain deferred to the final testing phase.

## Conversation list and stable history improvements — 2026-12-17

- Conversation list now displays per-conversation unread message counts from the current member's unread incoming messages; counts clear after the conversation has been opened and marked read.
- Message history pagination now uses a composite `created_at` + `id` cursor with deterministic ordering, avoiding skipped messages that share the same timestamp.
- These client changes remain dependent on the final private-message RLS and read-receipt RPC migration; multi-account and pagination boundary checks remain in the final testing phase.

## Conversation and attachment refinements — 2026-12-17

- Added unread message counts to each conversation row; opening a conversation removes its badge after the server read-receipt RPC completes.
- Message history pagination now uses a deterministic composite cursor (`created_at`, `id`) so equal timestamps do not cause gaps between pages.
- Added local image, video and audio previews before upload; object URLs are revoked when the attachment is cleared or replaced. Voice recordings use the same preview path.
- The message-history and attachment changes are source-only. Verify private bucket MIME limits, object cleanup, cursor boundaries, unread count accuracy and read receipts in the final testing phase.

## Release boundary

No production conversations, messages, reactions, Storage objects, read receipts or message preferences were changed. Client work depends on the candidate messaging schema, private Storage bucket and RLS/realtime policies.


## Additional messaging UX added

- Added in-browser voice-note recording using MediaRecorder, with a two-minute cap and microphone track cleanup.
- Added in-conversation message search.
- Added message-history pagination in batches of 50, loading older messages without replacing the current visible history.
- Updated shell to `amora-shell-v67`, `app.js?v=51`, `styles.css?v=60`, service-worker registration `?v=39`.

The client can send text, image, video and voice-note messages; all media remains in the private chat-media bucket and is rendered through signed URLs.
