# AmoraConnect Group 9 — Moments and Social Features

**Prepared:** 2026-12-17  
**Status:** Moments feed refinements and core social hub UI implemented; final moderation/push/launch review remains open.

## Moments work

- Member feed and Discover highlights query only approved Moments/comments.
- New Moments and comments enter moderation as pending.
- The member feed now filters out expired Moments using `expires_at`.
- Moment deletion removes the private media object first and checks Storage errors before deleting the database row.
- Moment likes/comments and owner controls remain backed by RLS and server-side moderation status.

## Social hub work added

- Added a Communities & Events page and navigation item.
- Community list, join, create and member post actions use the server RPCs.
- Upcoming event list, RSVP counts and member RSVP state are loaded from the event tables/RPCs.
- Event creation validates future start time, supported category and optional capacity bounds.
- Added Group Dates: load matched members, invite selected matches, list invitations, show accepted roster and accept/decline via RPC.
- Added Music Discovery: share title/artist/HTTPS link/note with matches and delete one's own share via RPC.
- Social operations rely on database authorization and RLS; the client does not decide who is eligible to join, RSVP or receive invitations.

## Remaining Group 9 work

- Add group/community/event moderation queues and abuse-reporting actions.
- Add community member counts, pagination, post editing/deletion and notification deep links.
- Add event cancellation, waitlists/capacity handling and attendee privacy controls.
- Add group-date cancellation and rescheduling UX.
- Add music provider previews only through safe, approved embed providers; arbitrary music links remain ordinary HTTPS links.
- Add Moment viewer pagination, author/profile shortcuts and comment deletion controls.
- Final moderation, multi-account and expiry boundary tests remain deferred to the final testing phase.

## Moments feed refinements — 2026-12-17

- Added cursor-based 30-item history pagination using a stable `created_at` + `id` cursor; older Moments append without replacing the current feed.
- Added author profile shortcuts to each Moment card, using a batched public-profile lookup and the existing member profile preview.
- The active All/Photos/Videos/My Moments filter is applied to newly loaded pages as well as the first page.
- Signed media, approved moderation status and expiry filters remain in force. Final pagination, author-visibility and media-expiry tests remain deferred to the final phase.

## Moment ownership and comment controls — 2026-12-17

- Added a member-only author shortcut on each Moment card; profile details are fetched in one batch for the current page and open the existing member profile preview.
- Added a 30-item stable-cursor Load older Moments flow. The active All/Photos/Videos/My Moments filter is preserved on appended pages.
- Added an owner-scoped `delete_own_moment_comment(uuid)` SECURITY DEFINER RPC in `20261217_moment_comment_deletion_DRAFT.sql`; it deletes only the authenticated author's own comment and exposes no direct table delete privilege.
- Added a Delete control only beside the signed-in member's own comments. Other members' comments remain untouched.
- These are source and candidate-migration changes only. Confirm the new RPC migration order/grants and multi-member deletion behavior during final testing.

## Release boundary

No production Moments, communities, events, group dates, music shares or member records were changed. The new UI requires the ordered candidate schema, RLS and RPC migrations before release.


## Social content moderation gate

- Community posts, events and music shares now enter moderation as pending.
- Their authors can see their own pending content; other members only see approved content under RLS.
- The social hub continues to use RPCs for create/join/RSVP/share actions.


- New communities also default to pending review; only approved communities are discoverable/joinable by other members. The creator can see their own pending submission.
