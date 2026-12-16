# AmoraConnect Group 1 — Live policy, constraints, indexes and trigger diff

**Date:** 2026-12-16  
**Compared:** production project `jxhisqoyacqxpgcadsom` vs development project `lirnvuitsjiwpumaugev`  
**Method:** read-only catalog queries against both live databases. No production writes.

## Row-level security and storage policies

The live `pg_policies` comparison returned **43 policies in production** and **86 in development** across `public` and `storage`. Keyed by schema, table and policy name, the development policy set contains 52 additional policy names, 9 production policy names are retired/replaced, and 2 same-named message policies have changed expressions.

### New/replacement policy coverage in development

- Communities: active community visibility, member-only posts and own membership visibility.
- Events and group dates: own RSVPs/memberships and participation-gated visibility.
- Music shares: member visibility.
- Admin/support: own support tickets; owner/staff-scope administration.
- Member profile extensions: gallery, public profile details, matching preferences, discovery locations, date plans, safety settings, message preferences and notification preferences.
- Message reactions: matched participants only, blocked-pair aware.
- Verification: member request lifecycle and admin-only selfie access.
- Payments and skin purchases: member + administrator visibility.
- Profile privacy: incognito-aware profile visibility, visible gallery/details, and permitted likes.
- Moments: active (not expired) Moment, like and comment visibility.
- Speed dating: session reads bound to the session participants.
- Storage: private chat media access bound to the matched conversation, profile-media ownership, and private verification-selfie member/admin access.

### Production policies replaced or retired

- `membership_payments.Members can read their own payments`
- `membership_subscriptions.Members can read their own subscriptions`
- `moment_comments.Members can view approved comments or their own`
- `moment_likes.Members can view likes on visible moments`
- `moments.Members can view approved moments or their own`
- `profile_likes.Members can like another profile once`
- `profile_skin_purchases.Users can view their own skin purchases`
- `profiles.Users can update their own profile`
- `profiles.Users can view discoverable member profiles`

These are replaced by newer policy names and predicates; the final development predicates must be preserved as a coordinated set, not applied piecemeal.

### Same-name policy predicate changes

- `messages.Matched members can read conversation messages`: development uses scalar-subquery `(select auth.uid())` form consistently while preserving matched-participant and block checks.
- `messages.Matched members can send conversation messages`: same normalization in sender and participant checks; block checks remain.

### Storage-specific result

Production has 7 storage-object policies; development has 16. The nine development-only policy names add:
- private matched-member upload/read/delete for `chat-media`;
- own-folder upload/delete for `profile-media`;
- own-folder upload/read/update for `verification-selfies`;
- administrator read access for verification selfies.

The development bucket definitions are:
- `chat-media`: private, 20 MiB;
- `profile-media`: public, 10 MiB (public read does not imply public write; writes remain owner-folder constrained);
- `verification-selfies`: private, 5 MiB.

Do not relax `moments` or `verification-selfies` to public. Do not copy any policy without its referenced tables, helper functions and grants.

## Constraints and indexes

| Catalog object | Production | Development |
|---|---:|---:|
| Public constraints | 88 | 253 |
| Public indexes | 45 | 133 |

Development has 165 constraint names and 88 index names absent from production. Most belong to the 31 development-only tables and their indexes. Two existing constraint definitions differ and require an explicit data-retention decision before promotion:

1. `amora_global_settings.updated_by`: production FK uses `ON DELETE SET NULL`; development source uses `ON DELETE RESTRICT`.
2. `membership_payments.user_id`: production FK uses `ON DELETE CASCADE`; development source uses `ON DELETE SET NULL`.

The payment FK difference is especially important: the production cascade can delete payment history when an auth user is deleted, while the development definition retains the payment row with a null user reference. This must be resolved deliberately; the release must not silently change payment-history retention.

## Triggers

The catalog comparison returned 4 non-internal public triggers in production and 16 in development. Development-only triggers include:
- staff-permission audit;
- community post, event RSVP/cancellation and music-share notifications;
- support-ticket audit;
- report risk-signal capture;
- message, Moment-comment and Moment-like notifications;
- profile verification-flag protection;
- block-triggered match removal.

Production's existing `matches.on_match_create_notifications` is a differently named match notification trigger. The later development migration removes the duplicate trigger and installs one canonical notification trigger. The final migration must avoid duplicate notifications.

## Release consequences

- Apply final profile/incognito policy rules as a coordinated unit after helper RPCs exist.
- Apply active-Moment expiry policies only after `moments.expires_at` is backfilled and constrained.
- Install storage policies only after their private/public bucket configuration is correct.
- Install event notification FKs only after the referenced community/event/music tables exist.
- Install triggers only after helper functions and target tables exist.
- Resolve the two FK definition differences before producing a final production deployment.
- Keep API-role `TRUNCATE`, `TRIGGER` and `REFERENCES` privileges revoked; production currently has residual grants on `member_reports`, `profile_passes`, `profile_skin_purchases` and `user_blocks`.

**Status:** live comparison complete; production changes not applied. Staging validation remains required.


## Table ACL comparison

The live `information_schema.role_table_grants` comparison returned 119 relevant grant rows in production and 130 in development for `anon`, `authenticated` and `service_role`.

Production-only grants include:
- Residual `REFERENCES`, `TRIGGER` and `TRUNCATE` for `anon` and `authenticated` on `member_reports`, `profile_passes`, `profile_skin_purchases` and `user_blocks`.
- Direct authenticated `INSERT` on `profile_likes`, `profile_passes` and `profile_skin_selections`; the final source model routes sensitive likes/passes/skin selection through controlled RPCs, so these must be reconciled.
- Broad `service_role` `REFERENCES`, `TRIGGER` and `TRUNCATE` rows on existing production tables; the final hardening migration explicitly removes these broad privileges.

Development-only grants include the intended member SELECT/INSERT/UPDATE/DELETE rights for the new feature tables and service-role access to audit, push, payment and other server-managed tables. The development `amora_public_feature_flags` view is SELECT-exposed to anon/authenticated, but its ACL output also shows residual `REFERENCES`, `TRIGGER` and `TRUNCATE` privileges; these should be narrowed to SELECT only when the invoker-secure view and underlying allowlisted RLS policy are installed.

**Required final ACL posture:** revoke all API-role privileges before explicitly granting only required operations; keep audit/private tables server-only; preserve SECURITY DEFINER RPC execute grants only for authenticated members/admins as appropriate; never grant member clients direct write access to security-sensitive quota, verification-review, payment, or speed-date session state.


## Exact selected policy comparison — 2026-12-16

A fresh live comparison confirms selected production/development tables have the same policy counts but not all the same policy definitions. Production `profiles` still has the older discoverable SELECT policy and owner-only UPDATE; development uses `Members can read permitted profiles` with maintenance/Discover/incognito logic and an UPDATE policy that includes admin access while respecting maintenance. This requires adding `incognito_enabled` before the replacement policy.

Production membership payment, subscription and skin purchase SELECT policies are member-own only. Development's consolidated policies additionally allow admins. Production `member_reports` has reporter SELECT/INSERT policies matching development, but lacks moderation columns `reviewed_by` and `review_note`. Messages and user-block policy scopes align on the selected SELECT/INSERT/DELETE operations; skin selection own-row policies align.

Do not infer equivalence from matching policy counts. Migration assembly must explicitly drop/replace exact old policy names, then query `pg_policies` and test member/admin/anon roles. No policies were changed.


## Safety moderation and blocking live diff

| Area | Production | Development | Required action |
|---|---|---|---|
| Report table grants | Missing authenticated SELECT/INSERT; residual dangerous grants | Authenticated SELECT/INSERT only | Correct grants |
| Admin report RPCs | Missing | Admin list/review RPCs | Add after admin helper + review columns |
| Block trigger | Missing | Removes both directional likes and match | Add trigger |
| Unmatch RPC | Missing | `unmatch_amora_member(uuid)` | Add with ownership check |
| Block ACL | Residual authenticated REFERENCES/TRIGGER/TRUNCATE | CRUD only | Narrow grants |
| Report ACL | Residual anon/authenticated REFERENCES/TRIGGER/TRUNCATE | Authenticated SELECT/INSERT | Narrow grants |

The RLS policy expressions for reporter-owned report insert/read and blocker-owned block select/insert/delete already exist in production. Do not create duplicate permissive policies. Existing report FK cascades on account deletion; retention/anonymization is an owner decision.
