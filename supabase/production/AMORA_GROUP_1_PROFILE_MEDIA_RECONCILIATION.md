# Profile media production reconciliation

**Status:** Draft foundation and isolated tests prepared; production remains unchanged.

## Live production facts (read-only)
- `public.profiles` exists with `id`, `username`, `display_name`, `bio`, `avatar_url`, `country`, `visibility`, `is_discoverable`, `created_at`, and `updated_at`.
- The current profile RLS policy permits a member to view their own profile or profiles that are discoverable and have visibility `public` or `members`.
- `member_profile_public_details` and `member_profile_gallery` are absent.
- `profile-media` Storage bucket is absent. Existing `avatars` is public, limited to 5 MB, and allows JPEG/PNG/WebP only. Existing `moments` bucket is private.
- Existing Storage policies only cover the avatars and moments buckets; no profile-media object policies exist.

## Source/client contract findings
- Source migration `20261214204434_better_profiles.sql` creates public profile details, gallery metadata, and a public profile-media bucket.
- Source migration constrains gallery positions to 0–5, while the client accepts up to 12 extra photos (positions 0–11). This draft corrects the bound to 0–11.
- Client voice-intro replacement reads the old path from `member_match_profiles` but writes to `member_profile_public_details`. The current production baseline has no `member_match_profiles` table. Before enabling this flow, change the lookup to `member_profile_public_details` and ensure the read/write table is the same.
- The client uses a stricter 5 MB voice upload cap than the bucket's 10 MB limit. Keep the stricter client cap or align error messaging.
- The draft now makes `profile-media` private. Authenticated Storage reads are allowed only to the owner or members whose profile is discoverable with public/members visibility. The client uses signed URLs, not public URLs. Emergency contacts, date plans, private messages, and other sensitive content must never be stored in this bucket.

## Prepared staging artifacts
- `supabase/production/drafts/20261224_profile_media_foundation_DRAFT.sql`
- `tests/sql/profile-media/bootstrap.sql`
- `tests/sql/profile-media/assertions.sql`

The test asserts owner-only metadata access for a private profile, cross-user insert/update/delete rejection, acceptance of position 11 and rejection of position 12, a concurrency-safe database cap of 12 gallery rows per member, plus private bucket, profile-visibility-aware signed-read policy and owner-folder upload/delete policies.

## Release gates
1. Fix the voice-intro old-path lookup to read `member_profile_public_details`, not `member_match_profiles`.
2. Confirm client upload cleanup on metadata insert failure and voice-intro replacement failure.
3. Keep profile media out of production until the isolated tests pass and the client change is included in the same release.
4. No production schema, bucket, policy, or data changes were made.


## Current staging-branch integration status

The staging branch now includes a dedicated profile gallery and voice-introduction panel in `index.html` and matching `app.js` handlers. The voice replacement flow reads and writes `member_profile_public_details.voice_intro_path` consistently, removes failed uploads, cleans up the previous audio after a successful replacement, and validates the 30-second duration and 5 MB limit. Gallery uploads enforce the 12-photo client cap, use owner-folder paths, remove failed uploads, and allow owners to remove their own photos.

These client changes are on the draft staging branch only. The active `main` and `amora/release-prep-2026-12-18` branches have not been updated, and production does not yet contain the required profile media tables or bucket. Do not deploy or merge the client feature until the production-specific migration has been separately approved and applied.
