# AmoraConnect — Notification Schema Contract Recheck

**Date:** 2026-12-17  
**Projects:** production `jxhisqoyacqxpgcadsom`; development `lirnvuitsjiwpumaugev`  
**Method:** Read-only live catalog inspection plus source notification-producer review.  
**Status:** Compatibility defect confirmed in both environments; correction remains DRAFT ONLY.

## Live catalog result

Both production and development still have:
- `notifications.type` constrained to exactly `new_match`;
- `notifications.match_id` NOT NULL;
- the base match-notification unique constraint `(user_id, match_id, type)`.

Development has the four nullable event-reference columns:
- `moment_id`
- `community_id`
- `event_id`
- `music_share_id`

Production does not yet have those four columns or their foreign keys.

## Current source producer inventory

The reviewed SQL producers emit exactly these eight types:
1. `new_match`
2. `new_message`
3. `moment_like`
4. `moment_comment`
5. `community_post`
6. `event_rsvp`
7. `event_cancelled`
8. `music_share`

The reviewed Edge Functions consume notifications but do not insert notification rows. Push sender routing branches for future labels are not evidence of current SQL producers.

## Consequence

The development database's notification producers are also incompatible with its live CHECK constraint. This is not only a production migration issue. Inserts for any of the seven non-match types can fail until the constraint and match_id nullability are corrected. The live development state must not be treated as a passing notification integration test.

## Existing correction draft

`supabase/production/drafts/20261216_notifications_schema_compatibility_DRAFT.sql`:
- drops NOT NULL from `match_id`;
- replaces the type check with the finite eight-type allowlist;
- preserves match-linked notices;
- documents why the existing match unique constraint permits multiple NULL match IDs;
- requires event-specific columns/FKs and partial unique indexes before their corresponding triggers are enabled.

The draft is structurally aligned with the live baseline, but it has not been executed or PostgreSQL-tested in this session. Keep it DRAFT ONLY until replayed on isolated production-shaped staging.

## Required ordered rollout

1. Apply the type/match_id compatibility correction before any non-match notification producer is installed or exercised.
2. Create the Moment, community, event and music-share target tables.
3. Add each nullable event reference column with its exact `ON DELETE SET NULL` FK.
4. Add partial unique indexes matching each trigger's `ON CONFLICT` target.
5. Install private notification preference helpers and event triggers only after their tables and columns exist.
6. Test all eight event types, recipient identity, preferences, quiet hours, duplicate delivery/upsert, deletion behavior and push routing on disposable fixtures.
7. Recheck production and development constraint definitions after staging replay.

No production or development data/schema was changed by this recheck.
