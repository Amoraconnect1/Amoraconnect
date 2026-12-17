# AmoraConnect Group 5 — Member Profiles

**Prepared:** 2026-12-17  
**Status:** Client implementation started; database release prerequisites and final validation remain open.

## Profile foundations already present

- Member-owned profile record with display name, unique username, bio, country, visibility, discoverability and avatar URL.
- Profile editing and member-owned avatar uploads to the public-read `avatars` bucket (5 MiB; JPEG/PNG/WEBP).
- Profile membership badge and tier-based decorative skin overlays.
- Member profile gallery/public-details foundations in the development schema.
- Profile visibility and incognito database fields are part of the production reconciliation candidates.

## Client improvements added

- Added an Incognito mode control to the profile privacy section.
- The profile loader reads `incognito_enabled`; the save operation persists it with the rest of the profile.
- Added safe avatar object-path extraction restricted to the signed-in user's own `avatars/{user_id}/...` folder.
- On successful profile-photo replacement, the client attempts to remove the previous owned avatar object.
- If a newly uploaded avatar cannot be committed to the profile row, the client attempts to remove that unused object.
- Revoke the temporary browser preview URL after a successful save to avoid retaining unnecessary object URLs.

## Privacy behavior

- Incognito hides a profile from general Discover results.
- Members who have already been liked by the incognito member or have a mutual match may still see the profile, following the agreed profile-visibility policy.
- Members blocked in either direction must not receive profile metadata, membership labels or skin selections.
- The original avatar remains unchanged by decorative profile skins; skin overlays are presentation-only.

## Remaining profile work

- Add gallery management UI for multiple profile photos, with owner-scoped Storage operations.
- Add matching profile fields (gender, relationship intention, interests, lifestyle tags) and map them to `member_match_profiles`.
- Add profile completion guidance and a member-facing profile preview.
- Confirm verified badge display is server-controlled and cannot be edited by members.
- Align gallery and public-detail queries with incognito, block, Discover and visibility rules.
- Ensure old avatars and gallery objects are removed on replacement/deletion without allowing cross-user deletes.
- Complete the database compatibility migration for `profiles.incognito_enabled` before releasing this client to production.

## Release boundary

The Incognito client field requires the corresponding database migration before deployment. No production schema, profile row, avatar object or member account was changed. Final cross-member visibility and real-device testing remain in the final testing phase.
