# AmoraConnect Group 9 — Moments, Communities and Social Features

**Prepared:** 2026-12-17  
**Status:** Member-facing social hub client work implemented; database deployment and final validation remain open.

## Moments improvements

- Feed query now filters out moments whose `expires_at` is not in the future.
- Moment deletion removes its private Storage object first and checks for Storage errors before deleting the row.
- The expiry policy remains based on each moment's creation/expiry timestamp, not a shared migration timestamp.

## Communities

- Added a Communities & Events member page and main navigation entry.
- Members can browse active communities, see member counts, join and leave.
- Members can read recent posts only after joining a community.
- Joined members can publish posts through the checked `create_amora_community_post` RPC.
- Community creation validates name, topic and description client-side and calls the checked `create_amora_community` RPC.
- All rendered user-generated text uses text nodes/textContent; it is not interpreted as HTML.

## Events

- Members can browse upcoming planned events.
- Members can host an event with category, public venue/meeting point, date/time, description and optional capacity.
- The event host is automatically counted as attending.
- Members can RSVP or leave an event; hosts can cancel their own upcoming events.
- Attendance counts are returned by the restricted `get_amora_event_rsvp_counts` RPC.
- Event write actions use checked RPCs; client code does not directly insert/update event tables.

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

## Event capacity UX — 2026-12-17

- Event cards now identify when a capacity-limited event is full and disable new RSVPs before the member attempts the action. Existing attendees can still leave, and the server-side event-row lock remains authoritative against concurrent signups.
- A waitlist is not implemented; full events clearly display that they are full rather than implying a waitlist exists.

## Community post owner controls — 2026-12-17

- Added a SECURITY DEFINER `delete_own_amora_community_post(uuid)` RPC that deletes only the authenticated author's own post and grants no direct table delete permission.
- The social hub now shows Delete my post only on the signed-in member's posts; other members see Report post instead. The action refreshes the feed after success.
- Candidate migration: `supabase/production/drafts/20261217_community_post_owner_delete_DRAFT.sql`. It depends on community post schema and moderation policies.

## Group-date host cancellation UX — 2026-12-17

- Hosts now see a Cancel group date control only for their own planned future group dates. It calls the existing owner-checked `cancel_amora_group_date(uuid)` RPC and refreshes the invitation list.
- Cancelled state is shown to participants; acceptance remains restricted by the server RPC to planned, future invitations.
- Rescheduling is still not implemented; it needs a dedicated host-only update RPC and explicit notification behavior.

## Event waitlist and automatic promotion — 2026-12-17

- Added candidate migration `20261217_event_waitlist_DRAFT.sql`, which adds a `waitlisted` RSVP state and a queue index.
- RSVP and leave operations lock the event row, preventing concurrent overbooking. When a full event receives an RSVP, the member joins the waitlist; when a going member leaves, the oldest waitlisted member is promoted into the open place.
- Event cards now show when a waitlist is available, let new members join it, and let waitlisted members leave it. Existing attendees can still leave a full event.
- Server-side event-row locking and queue promotion are authoritative. The promoted attendee receives an in-app `event_rsvp` notification through the existing category preference gate; the event host also receives the existing RSVP notification. Final concurrency and cancellation tests remain deferred.

## Release boundary and remaining work

- All features depend on the candidate community/event schema, RLS and RPC definitions in the reviewed migration sequence.
- No production migrations or database changes were applied.
- Community/event client integration is not production-ready until schema availability, RPC grants, RLS behavior, event capacity concurrency and moderation controls are verified.
- Remaining social work includes community reporting/moderation, event safety/reporting, pagination and final cross-account tests.
- Full regression and release testing remain reserved for the final Amora phase.

## Shell versions

- `amora-shell-v77`
- `styles.css?v=64`
- `app.js?v=61`
- service-worker registration `?v=49`


## Social content reporting extension — 2026-12-17

- Members can report communities, community posts and events using a private report dialog.
- Added candidate report and audit tables, self-report prevention, duplicate-open-report protection, controlled reason categories and moderation queue RPCs.
- Admin/moderation staff can review, resolve or dismiss reports through the scoped dashboard.
- Migration draft: `supabase/production/drafts/20261217_social_content_reporting_DRAFT.sql`.


- Added a Report music share action alongside community, post and event reporting.
- Current shell: `amora-shell-v86`, `app.js?v=70`, `styles.css?v=67`, service-worker registration `?v=58`.
