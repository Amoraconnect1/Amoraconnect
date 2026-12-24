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
- `profile-media` is intentionally public. Do not store emergency contacts, date plans, private messages, or any sensitive content in it. The Storage folder policy protects upload/delete ownership, not retrieval privacy once an object is public.

## Prepared staging artifacts
- `supabase/production/drafts/20261224_profile_media_foundation_DRAFT.sql`
- `tests/sql/profile-media/bootstrap.sql`
- `tests/sql/profile-media/assertions.sql`

The test asserts owner-only metadata access for a private profile, cross-user insert/update/delete rejection, acceptance of position 11 and rejection of position 12, a concurrency-safe database cap of 12 gallery rows per member, plus public bucket and owner-folder policy configuration.

## Release gates
1. Fix the voice-intro old-path lookup to read `member_profile_public_details`, not `member_match_profiles`.
2. Confirm client upload cleanup on metadata insert failure and voice-intro replacement failure.
3. Keep profile media out of production until the isolated tests pass and the client change is included in the same release.
4. No production schema, bucket, policy, or data changes were made.


## Current staging-branch integration status

The staging branch's current `app.js` does not contain the profile-gallery or voice-intro client calls found on the older `amora-prelaunch` source branch. The production-specific schema draft is therefore not sufficient to enable the feature: the UI/client implementation must be deliberately ported and reconciled as a separate release change. Do not assume the old branch's client code is already in the staged release.
