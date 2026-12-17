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

- [x] Add gallery management UI for up to six profile photos, with owner-scoped private Storage operations.
- [x] Add matching profile fields (gender, relationship intention, interests, lifestyle tags, personality answers and discovery preferences) and persist them to `member_match_profiles`; Group 6 remains responsible for matching/scoring behavior.
- [x] Add a member-facing profile preview dialog.
- [x] Add a live profile completion meter and checklist covering identity, avatar, bio, country, dating preferences, interests, personality, gallery and public details.
- [x] Verified badge is displayed from the server-controlled `profiles.is_verified` field and is not editable in the member form.
- [x] Align gallery and public-detail row/Storage access with incognito, block, Discover and visibility rules.
- [x] Remove previous owned avatars on replacement and gallery objects on owner deletion; cross-user Storage deletes remain denied by owner-folder policies.
- Complete the database compatibility migration for `profiles.incognito_enabled` before releasing this client to production.

## Release boundary

The Incognito client field requires the corresponding database migration before deployment. No production schema, profile row, avatar object or member account was changed. Final cross-member visibility and real-device testing remain in the final testing phase.


## Profile gallery privacy and management added

- Added a six-photo gallery management panel to the member profile page.
- Uploads are restricted to JPEG/PNG/WEBP images up to 10 MiB, with an optional caption.
- Gallery rows are owner-scoped; members can remove only their own photos. Failed row inserts attempt to clean up the just-uploaded object, and partial multi-photo uploads refresh the gallery to show successful additions.
- Changed the candidate `profile-media` bucket from public to private. The Storage SELECT policy now checks the gallery/public-details row and applies profile visibility, incognito, Discover, maintenance and block rules before issuing signed URLs.
- The client creates one-hour signed URLs for gallery images instead of storing/exposing public URLs. The `public_url` metadata column is nullable and new uploads store NULL there.
- Voice-intro paths in `member_profile_public_details` are covered by the same private Storage read policy.

This closes a public-bucket privacy bypass: RLS on gallery rows alone cannot protect files in a public Storage bucket. The new bucket and policies must be migrated before the gallery UI is released.


## Profile completion guidance added — 2026-12-17

- Added a live completion percentage, progress bar and checklist to the member profile page.
- Progress updates while profile, dating-preference and public-detail fields are edited, after the profile is loaded, and after gallery changes.
- The checklist uses only the member's own profile fields and does not publish or change any profile data.

## Full profile preview and discovery contract

- Added a Discover "View profile" action and a responsive profile dialog.
- The dialog loads the member's approved public profile details, verified badge, membership tier label and gallery photos using the matching visibility-aware RPCs/RLS and private Storage signed URLs.
- Corrected Discover's skin lookup to call the canonical `get_amora_visible_profile_skin_selections(uuid[])` RPC rather than the nonexistent `get_amora_visible_profile_skins` name.
- Consolidated profile SELECT visibility into the feature/maintenance-aware policy, with incognito exceptions and mutual-block denial. The older permissive discover policy is dropped so it cannot bypass feature-off or block restrictions.
- Added block and Discover/app-availability checks to gallery/public-detail and profile-media access policies.
- Moved the profile-media Storage read policy into the Group 3 shared RLS reconciliation draft, after the feature/app-availability helper functions exist, so the migration dependency order is valid.

The current Discover client still needs final end-to-end review against the exact production migration sequence. No tests were run in this implementation phase, per the agreed final-testing order.
