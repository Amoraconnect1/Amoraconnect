# AmoraConnect Group 7 — Notifications

**Prepared:** 2026-12-17  
**Status:** Preference controls, event mapping, push lifecycle source and paginated inbox implemented; deployment wiring, retention decision and final event validation remain open.

## Existing notification architecture

- In-app notifications are stored per recipient in `notifications`.
- Match, message, Moment, community/event and music-share triggers create notifications through private server-side functions.
- `member_notification_preferences` controls likes/matches, messages, Moments, community activity, music discovery and quiet hours.
- Quiet hours use an IANA timezone and correctly handle ranges that cross midnight.
- Essential account/payment events are not disabled by member preference toggles.

## Client work added

- Added Settings controls for implemented categories: likes/matches, messages, Moments, community/events/group dates, music discovery and quiet hours.
- Added quiet-hour start/end and timezone fields, with client-side timezone validation.
- Added owner-scoped upsert to `member_notification_preferences`.
- Added Mark all as read to the Notifications page, scoped to the signed-in member.
- Notification rows now distinguish read and unread presentation.
- Removed product-update and grouping toggles from the UI because the current server event pipeline does not consume those fields; avoid presenting inactive controls as working features.

## Remaining Group 7 work

- Audit every emitted notification type against the final allowed-type constraint and preference mapping.
- Confirm payment/security alerts remain essential and cannot be silenced by quiet hours.
- Implement grouping behavior only if the product wants it and the field has a defined server/client effect.
- Complete browser push subscription registration, permission UX, unsubscribe, endpoint rotation and delivery lifecycle.
- Add notification deep links to the relevant conversation, Moment, profile or event.
- Confirm notification deletion/retention policy and pagination for long inbox histories.
- Final multi-user event and quiet-hour boundary tests remain in the final testing phase.

## Notification coverage and inbox lifecycle — 2026-12-17

- Audited the final allowed notification types: `new_match`, `new_message`, `moment_like`, `moment_comment`, `community_post`, `event_rsvp`, `event_cancelled` and `music_share`. Each has a matching in-app deep-link route and category preference mapping in the SQL trigger/helper and push sender.
- Browser push source includes permission UX, VAPID public-key retrieval, per-device registration, endpoint ownership checks, subscription refresh, unsubscribe, expired endpoint cleanup (404/410) and notification-click deep links.
- The push sender applies category preferences and local-time quiet hours. Quiet hours suppress the browser push at that time; the in-app notification remains in the inbox. UI copy now states this accurately instead of implying deferred push delivery or an unimplemented essential-alert bypass.
- Added inbox pagination in 20-item pages with a Load older notifications control; the first page remains newest-first and member-scoped.
- Final validation of notification trigger delivery, webhook secret/configuration, VAPID deployment secrets, permission lifecycle, deep links, quiet-hour boundaries and long-history paging remains deferred to the final testing phase.
- Retention/deletion policy still needs an owner decision; no destructive retention job or member notification-delete control has been added.

## Release boundary

No production notification rows, preferences, triggers or push subscriptions were changed. The client relies on the Group 2 notification schema compatibility migration and Group 7 candidate trigger migrations. Final event/quiet-hour/push tests remain deferred to the final phase.
