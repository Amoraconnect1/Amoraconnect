# AmoraConnect — Public Profile Media Privacy Review

**Date:** 2026-12-17  
**Method:** Read-only comparison of live Storage bucket configuration/policies and source gallery schema/policies.  
**Status:** Risk documented; no bucket or policy changed.

## 1. Verified source and development design

The development source creates `profile-media` as a **public** bucket with a 10 MiB limit and allowed MIME types:
- JPEG, PNG, WebP;
- audio/webm, audio/ogg, audio/mpeg, audio/mp4.

The `member_profile_gallery` table stores both `storage_path` and `public_url`. Its SELECT policy permits the owner or viewers of profiles whose visibility is `public` or `members` and whose `is_discoverable` flag is true. Upload/delete object policies restrict authenticated writes to the member's own folder.

Production currently has only the public `avatars` bucket and private `moments` bucket; `profile-media` is absent.

## 2. Privacy implication

The gallery table's RLS does not protect the bytes of objects in a public Storage bucket. Once a `profile-media` object URL is known, the public bucket can serve it without evaluating the gallery table's profile-visibility policy.

Therefore a member who uploads gallery media and later switches their profile to private/non-discoverable may have the gallery metadata hidden while a previously shared/direct media URL remains publicly accessible. The same general limitation applies to public avatar URLs in the existing production bucket.

This is not evidence that any current member media has leaked: the `profile-media` bucket is not yet present in production. It is a design risk that must be resolved before deploying the gallery feature.

## 3. Safer release options

Preferred privacy-preserving design:
1. Make `profile-media` private.
2. Keep upload/delete object policies owner-folder scoped.
3. Serve gallery images/audio through short-lived signed URLs only after checking profile visibility, block status and membership rules server-side.
4. Do not persist long-lived public URLs in `member_profile_gallery`; store the object path and derive signed URLs at read time.
5. Ensure private/non-discoverable profiles and blocked viewers cannot obtain signed URLs.
6. Verify account deletion enumerates and removes every gallery object.

Alternative if the product intentionally wants public profile media:
- Make the upload screen clearly state that these specific gallery items are public to anyone with the link, even when the profile is hidden.
- Do not store private verification, chat, Moment, or sensitive media in this bucket.
- Add a separate private-media path for members who expect profile visibility controls to protect file access.

## 4. Release decision

Do not create the `profile-media` bucket or ship gallery upload until the intended privacy model is selected and implemented. The current source's public bucket setting is not equivalent to the gallery table's visibility policy.

The `avatars` bucket is already public in production. Review avatar visibility and direct URL behavior as a separate compatibility/security decision; do not silently change it in the gallery migration.

No Storage bucket, object, policy, table or data was changed by this review.
