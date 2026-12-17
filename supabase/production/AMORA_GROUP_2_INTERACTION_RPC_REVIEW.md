# Group 2 — Pass, Boost, Likes-Received and Messaging RPC Review

Date: 2026-12-17
Environment: development project `lirnvuitsjiwpumaugev`
Method: read-only function body review.

## Pass undo and boosts

- `undo_last_amora_pass()` requires a signed-in member, checks maintenance and Discover availability, serializes the member's entitlement operations with an advisory transaction lock, derives the current plan from the database, enforces daily undo limits, removes only that member's latest pass, and increments a per-day usage row.
- `activate_amora_profile_boost()` requires a signed-in member, uses the same per-member advisory lock, rejects overlapping active boosts, derives tier eligibility server-side, enforces monthly limits, and creates a 30-minute boost.
- `get_amora_boosted_profile_ids()` returns only active boosted profiles that are discoverable, not incognito, visible, not blocked with the caller, and not already liked/passed by the caller.

## Likes received

- `get_amora_likes_received()` and `get_amora_likes_received_priority()` scope results to rows where the caller is the recipient, apply feature/maintenance checks, exclude blocked pairs, and cap output at 50.
- The priority variant orders super likes and priority likes first.

Follow-up: verify the UI does not imply the sender's private location or hidden profile details from a likes-received result. Also test incognito expectations for an account that has itself initiated a like.

## Messaging read receipts

`mark_amora_conversation_read(uuid)`:
- resolves the conversation's match participants;
- requires the caller to be one of those participants;
- rejects conversations where the participants are blocked;
- respects the caller's `share_read_receipts` preference (default true);
- marks only messages sent by the other participant as read.

This is an appropriate participant-bound read-receipt operation.

## Unmatch and block cleanup

- `unmatch_amora_member(uuid)` requires authentication and deletes likes/match rows only when the caller is one of the match participants.
- `remove_match_after_block()` is a trigger function that removes likes and match rows in either direction when a block is inserted. Its source trigger and execution behavior should be included in block/unmatch integration tests.

## Notes and next tests

1. Test pass undo at each tier limit, empty pass history, concurrent calls, and UTC reset boundaries.
2. Test boost eligibility, monthly cap, overlapping boost rejection, and expiry at 30 minutes.
3. Test blocked, nonparticipant and unrelated users cannot read or mark another conversation's messages as read.
4. Test read receipts disabled, enabled, and missing preference rows.
5. Test block insertion immediately removes the relationship and that both users lose access to the old conversation/media.
6. Confirm the UI communicates privacy correctly for likes received and incognito members.

No schema, function, grant, policy, data or production object was changed.
