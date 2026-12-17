# Group 2 — Storage Bucket and Object Policy Review

Date: 2026-12-17
Environment: development project `lirnvuitsjiwpumaugev`
Method: read-only inspection of `storage.buckets` and `storage.objects` RLS policies.

## Bucket configuration

| Bucket | Public | Max size | Allowed content |
|---|---:|---:|---|
| `avatars` | Yes | 5 MiB | JPEG, PNG, WebP |
| `profile-media` | Yes | 10 MiB | JPEG, PNG, WebP, selected audio |
| `chat-media` | No | 20 MiB | Images, GIF, video and audio |
| `moments` | No | 50 MiB | Images, GIF and video |
| `verification-selfies` | No | 5 MiB | JPEG, PNG, WebP |

## Verification selfies

The `verification-selfies` bucket is private. The inspected policies allow:
- a member to upload, read and replace objects only inside their own user-ID folder;
- an authenticated Amora admin to read verification selfie objects;
- no anonymous object read policy.

This matches the admin verification RPC returning a storage path: the path is not publicly readable, and Storage independently enforces access.

## Chat media

The `chat-media` bucket is private. Upload, read and delete policies bind the object path to the conversation and the caller's user ID, verify that the caller is one of the matched participants, and check that the two users are not blocked. This is a strong access boundary; preserve the folder layout and policy assumptions in migrations.

## Moments media

The `moments` bucket is private. Authenticated members can upload to their own folder, delete their own objects, and read media only when the related moment is approved or belongs to the caller. The approval condition is tied to the `moments` table and must remain aligned with moderation status values.

## Public profile imagery

The `avatars` and `profile-media` buckets are marked public. Their object write/delete policies are owner-folder scoped, but public buckets intentionally make object reads available by public URL. Confirm this is the desired privacy model for every file placed in those buckets; private/sensitive documents must never be stored there.

## Follow-up items

1. Review all upload paths in the frontend and ensure each path starts with the authenticated user's UUID where the policy expects it.
2. Confirm profile audio/media consent and visibility rules before storing sensitive voice or private content in public `profile-media`.
3. Add tests for cross-account reads, cross-account uploads, blocked chat participants, unapproved moments, owner access, and admin-only selfie access.
4. Compare production bucket configuration and policies before rollout; do not assume development policy parity.
5. Confirm account deletion enumerates and removes objects from all owned buckets while preserving financial/audit records.

No bucket, object, policy, file, or user data was changed.
