# Group 2 — Communities, Events, Group Dates and Speed Dating RPC Review

Date: 2026-12-17
Environment: development project `lirnvuitsjiwpumaugev`
Method: read-only review of selected SECURITY DEFINER function bodies.

## Communities

- Community creation requires authentication, maintenance/feature availability, bounded name/description, and a fixed topic allowlist. Creator is automatically added as a member.
- Posting requires membership and a body length of 1–1000 characters.
- Joining requires an active community and uses conflict-safe membership insertion.
- Community counts require an authenticated caller and are returned only for active communities.

## Events

- Event creation requires authentication, feature availability, bounded text, category allowlist, future start within one year, and optional capacity from 2–200. Host is automatically RSVP'd as going.
- RSVP locks the event row before checking status, start time, blocks, existing RSVP and capacity. This serializes concurrent capacity checks.
- Event cancellation is limited to the host, planned events and events that have not started.
- The host cannot leave their own event; they must cancel it.
- RSVP counts include only going RSVPs for planned future events.

## Group Dates

- Group-date creation requires authentication, feature availability, bounded fields, a future date within 90 days, and 1–5 unique invitees.
- Every invitee must be an existing match and must not be blocked in either direction.
- Host is recorded as accepted; invitees are recorded as invited.
- Invitation response is scoped to the caller's own invited row, only while the group date is planned and in the future.
- Roster lookup requires the caller to be a member of that group date.

## Speed Dating

- Queue entry requires authentication, Discover availability, a discoverable non-incognito profile, an age check of 18+, and a completed dating preference record.
- A global advisory lock serializes queue matching. Candidate selection uses the recommendation function, checks age/profile visibility and blocks, avoids prior matched/passed pairs, and avoids participants already in active sessions. Queue row selection uses `FOR UPDATE SKIP LOCKED`.
- Queue entries expire after five minutes.
- Session finish and decision functions lock the session row and verify participant identity.
- Like/Pass decisions are limited to the decision window. Mutual likes create a match and conversation; a pass closes the session.
- Status lookup handles blocked pairs, elapsed session times, expired decision windows and stale queue rows.
- Leaving the queue removes the caller's queue row and cancels any active/awaiting session involving them.

## Music sharing

- Music share creation requires authentication and feature availability, bounds title/artist/note fields, and accepts only HTTPS links within a length limit.
- Deletion is scoped to the caller's own share row.

## Follow-up checks

1. Confirm the community/event/group-date UI uses the same allowed categories, text limits, and time bounds as the database.
2. Test event capacity with concurrent RSVP attempts and host auto-RSVP.
3. Test group-date invitations against non-matches, blocked matches, duplicate IDs, and the 1–5 invitee boundary.
4. Test Speed Dating under concurrent queue joins, expired queue entries, stale sessions, mutual likes, pass decisions, blocks, and decision timeouts.
5. Review speed-date privacy and safety controls for reporting/blocking during an active video session.
6. Confirm all these feature tables, indexes, constraints, RPCs, triggers and grants are represented in the eventual production migration plan.

No schema, function, grant, policy, data, or production object was changed.
