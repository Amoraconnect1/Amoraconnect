# Group 1 — Shared Production Column Contract

Date: 2026-12-17
Projects: production jxhisqoyacqxpgcadsom; development lirnvuitsjiwpumaugev
Method: read-only live column catalog comparison plus exact candidate-source migration inspection.

## Live comparison

A fresh query against production returned zero rows for the 15 known shared-table column gaps. The same query against development confirmed all 15 columns and their final types/defaults.

| Table | Missing production column | Development type / default | Source location |
|---|---|---|---|
| profiles | is_verified | boolean NOT NULL DEFAULT false | bundle 01, identity verification |
| profiles | incognito_enabled | boolean NOT NULL DEFAULT false | bundle 05, incognito privacy |
| messages | message_type | text NOT NULL DEFAULT 'text' | bundle 01; final allowlist extended in bundle 01 later tranche |
| messages | media_path | text NULL | bundle 01 |
| messages | media_mime_type | text NULL | bundle 01 |
| messages | duration_seconds | integer NULL | bundle 01 |
| messages | read_at | timestamptz NULL | bundle 01 later tranche |
| moments | expires_at | timestamptz NOT NULL DEFAULT now() + 24 hours | bundle 02 |
| profile_likes | is_priority | boolean NOT NULL DEFAULT false | bundle 06 |
| notifications | moment_id | uuid NULL, FK to moments(id) ON DELETE SET NULL | bundle 02 |
| notifications | community_id | uuid NULL, FK to amora_communities(id) ON DELETE SET NULL | bundle 02 |
| notifications | event_id | uuid NULL, FK to amora_events(id) ON DELETE SET NULL | bundle 02 |
| notifications | music_share_id | uuid NULL, FK to amora_music_shares(id) ON DELETE SET NULL | bundle 02 |
| member_reports | reviewed_by | uuid NULL, FK to auth.users(id) ON DELETE SET NULL | bundle 01 |
| member_reports | review_note | text NULL | bundle 01 |

## Final source constraints and behavior

### Messages
- Final message types: text, image, video, voice, sticker.
- Text and sticker messages must not carry media_path or duration_seconds.
- Image/video/voice messages require media_path; duration_seconds, if present, must be between 1 and 120.
- read_at is optional and updated through the participant-scoped read-receipt RPC.
- The source does not add a database CHECK for media_mime_type; validate MIME type at the upload/message boundary and retain strict Storage content-type/size policies.

### Moments
- Existing rows are backfilled to created_at + 24 hours before expires_at becomes NOT NULL.
- New rows default to now() + 24 hours.
- expires_at must be after created_at and no later than created_at + 24 hours + 1 minute.
- Read policies must require active, non-expired Moments; expiry is not merely a UI filter.

### Member reports
- review_note is nullable and capped at 500 characters.
- reviewed_by is nullable and references auth.users with ON DELETE SET NULL.
- Admin review RPC must set reviewer identity from auth.uid(), not accept an arbitrary client identity.

### Notifications
- Event-specific foreign keys depend on the corresponding target tables. Apply them only after moments, communities, events and music shares exist.
- The notification type CHECK must be expanded before installing any producer that emits the new event types.
- Partial unique indexes and upsert conflict targets must be installed in the same dependency wave as their producers.

### Incognito and priority likes
- incognito_enabled defaults false and must be enforced across recommendation, nearby, boost ranking, likes visibility and profile visibility paths; adding the column alone is not sufficient.
- is_priority defaults false and must be used consistently by the inbox ordering and server-side entitlement/quota RPCs.

## Production-specific rollout order

1. Add is_verified and reviewed_by/review_note with their exact source constraints; preserve existing report RLS and grant intent.
2. Add message metadata/read-receipt columns and final message constraints before deploying media/read-receipt client behavior.
3. Add Moment expiry, backfill existing rows, then enforce NOT NULL and active-only visibility.
4. Create required target feature tables before adding notification foreign keys.
5. Add notification event columns/FKs/indexes and expand the type constraint before enabling event producers.
6. Add incognito and priority-like columns in the same release slice as all associated RPC and policy changes.

## Release status

This contract is a verified source mapping, not an applied migration. All 15 columns are absent from production and present in development. The seven candidate bundles already contain the source operations, but they have not been reconciled into final production-specific migrations or executed against an isolated production baseline.

No schema, data, grants, policies, functions, triggers or migration ledger was changed.


## Sequencing note — Priority Like metadata deferred

`profile_likes.is_priority` remains a confirmed production/development column difference, but it is intentionally excluded from the shared profile/message/Moment field wave. Do not add a directly writable priority flag by itself. Add it only in the same atomic feature migration as the authenticated Priority Like RPC, active membership/entitlement check, quota reservation and inbox ordering/index contract. The 2026-12-17 shared-column draft therefore omits this column pending that feature wave.
