# Group 1 — Candidate Migration Bundle Static Review

Date: 2026-12-17
Branch: production-release-2026-12-16
Scope: static inspection of the seven ordered candidate SQL bundles. No SQL was executed.

## Bundle inventory

| Bundle | Source migrations | Bytes | BEGIN/COMMIT pairs | Tables created | Functions defined | Policies created | Triggers created |
|---|---:|---:|---:|---:|---:|---:|---:|
| 01 | 01–12 | 54,478 | 14 / 14 | 12 | 18 | 35 | 3 |
| 02 | 13–24 | 78,578 | 10 / 10 | 12 | 42 | 14 | 8 |
| 03 | 25–36 | 36,281 | 12 / 12 | 7 | 16 | 15 | 2 |
| 04 | 37–48 | 89,315 | 10 / 10 | 0 | 54 | 6 | 0 |
| 05 | 49–60 | 34,267 | 1 / 1 | 0 | 9 | 13 | 0 |
| 06 | 61–72 | 47,972 | 1 / 1 | 2 | 16 | 5 | 0 |
| 07 | 73–80 | 25,847 | 1 / 1 | 0 | 6 | 5 | 0 |

Counts are static pattern matches and can include repeated CREATE OR REPLACE definitions. They are not a substitute for PostgreSQL parsing or execution.

## Static safety scan

- No standalone DROP TABLE, DROP COLUMN, DROP SCHEMA, or TRUNCATE TABLE statement was found in any of the seven bundles.
- No migration-history writes were introduced by the candidate bundle source.
- DROP POLICY and DROP TRIGGER statements are replacement operations and must be reviewed against the exact production policy/trigger names and predicates before execution.
- DELETE statements found by the scan are inside function bodies for member-requested operations, queue cleanup, membership leave, music-share deletion, pass undo/unmatch and staff permission revocation. No standalone top-level table-clearing DELETE migration was found.
- Bundles 01–07 now contain one explicit outer BEGIN/COMMIT transaction wrapper each. The missing wrappers on bundles 06 and 07 were added after checking for transaction-incompatible operations.
- The static scan of bundles 06 and 07 found no CREATE INDEX CONCURRENTLY, VACUUM, ALTER SYSTEM or CREATE DATABASE statements. This is a source-level check only; PostgreSQL replay is still required.

## Important production-baseline gates

1. The bundles are source-ordered candidates, not final production-specific migrations. The production catalog must be reconciled object-by-object before execution.
2. Existing production functions and triggers must be compared with each CREATE OR REPLACE or trigger replacement. Preserve production-specific behavior unless the source change is intentional and tested.
3. Existing production RLS policies must be reconciled by predicate, not just name. A matching policy name does not prove equivalent security.
4. Existing table constraints and grants must be reviewed before applying source ALTER, DROP POLICY, REVOKE or GRANT statements.
5. Data backfills, nullable-to-NOT-NULL changes, unique indexes, notification type expansion and event-specific foreign keys require preflight queries and explicit collision/orphan handling.
6. Preserve the production payment history retention decision: membership_payments.user_id must not cascade-delete historical financial records. Resolve the related skin-purchase and pending-payment deletion lifecycle before rollout.
7. The notification CHECK expansion must occur before installing producers that emit the new notification types. Event foreign keys must wait until their target tables exist.
8. Feature/maintenance gates must preserve safety/report/block and existing-session drain behavior while preventing new gated actions.

## Source map verification

The existing source map documents:
- 31 missing production tables and their source migration definitions;
- 68 missing public routine names and their source migration definitions;
- 32 table CREATE definitions and 83 public/private function CREATE definitions across the candidate set;
- the seven source-ordered candidate bundles;
- dynamic client RPC dispatch sites and the relevant production baseline conflicts.

The master checklist's source-definition/dependency mapping item is now marked complete on this branch. Production-specific migration construction and isolated execution remain open.

## Current safe conclusion

The static scan found no obvious top-level table/column destruction or truncate operation, but this does not establish execution safety. The bundles still contain security-sensitive policy/trigger replacements, function redefinitions, data backfills and non-transaction-wrapped tails. They remain DRAFT / STAGING ONLY.

No database, migration ledger, policy, grant, trigger, function, Storage object, or production data was changed.


## Transaction-wrapper correction — 2026-12-17

- Added explicit outer BEGIN/COMMIT wrappers to candidate bundles 06 and 07 so all seven ordered candidate bundles have consistent atomic execution boundaries.
- Rechecked the two bundles for CREATE INDEX CONCURRENTLY, VACUUM, ALTER SYSTEM and CREATE DATABASE; none were found.
- Bundle sizes and wrapper counts above reflect the updated files. No SQL was executed; all bundles remain DRAFT / STAGING ONLY.

## Fresh production policy/trigger drop reconciliation — 2026-12-17

A read-only comparison of all seven candidate bundles against the live production pg_policies/pg_trigger catalog found 98 DROP POLICY/TRIGGER statements. Fifteen statements (including repeated occurrences) match an exact existing production object name; 83 target names absent from the current production catalog. Most absent names belong to dev-only feature tables/policies that are introduced earlier in the ordered source sequence, but they still require table-existence/order validation.

Existing production policies affected by exact or later matching drops:
- `messages`: both current participant policies are replaced by the consolidated source policies.
- `profiles`: current discoverable-read and self-update policies are replaced by the final feature/maintenance-aware policy set.
- `membership_payments`, `membership_subscriptions` and `profile_skin_purchases`: current member-read policies are replaced; the candidate adds the corresponding verified-admin read path.
- `moments`, `moment_likes` and `moment_comments`: current visible-read policies are replaced; the existing member submit/delete/like/remove policies are retained unless changed by the separate direct-write gate repair.
- `profile_likes`: the current like-insert policy is replaced; the existing involved-member read and self-delete policies remain.
- `profile_passes`: the candidate's source-only undo-policy drop does not match the live production policy set. The existing pass-insert and own-pass-read policies remain; the direct-write feature/maintenance gate repair must cover pass insertion.
- `profile_skin_selections`: the current own-row read/insert/update policies remain; the maintenance-gate policy name is absent in production. The separate direct-write gate repair must be validated against these retained policies.
- Current policies on `private_user_details`, `matches`, `notifications`, `conversations`, `member_reports` and `user_blocks` are not removed by these candidate drops.

Trigger reconciliation:
- Production currently has `on_match_create_notifications` on `matches`, invoking `private.create_match_notifications()`.
- Candidate bundle 02 creates `amora_match_notification_after_insert` using the preference-aware `private.create_match_notifications()` implementation; bundle 07 later drops the old production trigger `on_match_create_notifications`. The final ordered sequence therefore leaves one match-notification trigger, but the disposable replay must continue asserting exactly one producer and no duplicate notifications.
- Other source trigger drops in the bundles target names absent from the current production trigger catalog; confirm their target tables exist at the point of each migration.

This is a name/object reconciliation only. Predicate semantics, grants, RLS actor behavior and intermediate migration ordering still require the complete isolated production-shaped replay. No live policy or trigger was changed.
## Profile skin direct-write privilege reconciliation — 2026-12-17

A fresh read-only privilege check found authenticated has SELECT/INSERT/UPDATE on production `profile_skin_selections`, while development grants SELECT only. Candidate bundle 02 contains `REVOKE INSERT, UPDATE ON public.profile_skin_selections FROM authenticated`; the tier-based selection RPC checks maintenance and membership, and the entitlement trigger independently checks tier access. The disposable skin entitlement test asserts authenticated has no direct INSERT/UPDATE and passed in release validation run 54.

Therefore no extra maintenance RLS policy is needed for this table: the intended final boundary is RPC-only writes. The live production grants remain unchanged until the ordered migration sequence is approved and replayed on isolated staging.
## Authenticated table-privilege reconciliation — 2026-12-17

A read-only comparison of `has_table_privilege` across production and development confirms these material differences:

- `profile_likes`: production currently permits authenticated INSERT; development denies it. Candidate bundle 02 revokes authenticated INSERT so likes must use the server-side quota RPC path.
- `profile_skin_selections`: production currently permits authenticated INSERT/UPDATE; development denies both. Candidate bundle 02 revokes both, leaving the maintenance-checked selection RPC as the write path; the tier trigger remains a second guard.
- `member_reports`: production currently denies authenticated SELECT/INSERT; development grants both. Candidate bundle 01 grants member SELECT/INSERT while preserving the no-UPDATE/no-DELETE boundary and admin review through the RPC.
- `member_notification_preferences` and `amora_support_tickets` are absent in production but present in development with narrow authenticated access; candidate bundles 02/03 create their member-facing contracts.
- `profile_passes`, `messages`, `moments`, `moment_comments` and `moment_likes` retain direct INSERT paths in both projects. The separate direct-write feature/maintenance gate draft applies restrictive policies to those paths and to Moment media uploads.
- `user_blocks` retains authenticated insert/delete in both projects so blocking and unblocking remain available as safety actions during maintenance.
- `membership_payments` and `membership_subscriptions` remain read-only to authenticated members; payment writes stay service-role/provider-controlled.

The direct-write gate draft and its new disposable CI assertions passed in release workflow run 76, including baseline writes, maintenance denials, admin bypass, Moments-off and Discover-off behavior. No live grants or policies were changed.

## Direct-write gate disposable CI result — 2026-12-17

The release validation workflow run 76 applied the direct-write feature/maintenance gate draft to the disposable production-shaped fixture and passed the new direct-write assertions. The fixture now includes a source-like `profile_passes` policy and a message INSERT policy so the restrictive gates are tested against actual permissive paths rather than passing only because a table had no INSERT policy. The test also confirms that avatar uploads remain available during maintenance, while Moment uploads are blocked. This is disposable PostgreSQL evidence only; production migration replay remains open.

## Expanded Discover and profile-privacy gate validation — 2026-12-17

Release validation run 118 passed all three jobs after expanding the direct-write gate draft and disposable fixture:

- Restrictive profile SELECT policy now applies Discover visibility, incognito exceptions, mutual-block denial, active Speed Date access, and shared community/group-date/event membership exceptions. Existing matches and inbound likes remain visible when Discover is disabled; blocked pairs remain hidden.
- Membership-tier and profile-skin lookup RPCs now apply the same block/incognito/context rules. Shared-context access is conditional on the corresponding community, group-date or event feature flag.
- Discover SECURITY DEFINER RPCs now check maintenance and Discover state at their entry points: normal Like, Super Like, Undo Pass, Profile Boost activation and boosted-profile lookup. Normal/Super Like targets must be discoverable, visible, non-incognito and unblocked.
- Recommendation RPC excludes incognito profiles. Astrology compatibility RPC now respects Discover and maintenance gates.
- Direct match creation is gated by Discover plus maintenance. New conversation creation is gated by maintenance only, so existing matches can still start conversations when Discover is off.
- Tests cover ordinary writes, admin bypass, maintenance, Discover-off, incognito, mutual blocks, active Speed Date, shared community/group-date/event access, and disabling those shared features.

Run 118 passed the direct-write assertions, tier-based skin/privacy assertions, TURN authorization assertions, browser static checks, Edge Function Deno checks, and the separate payment/retention/Storage job. This is isolated PostgreSQL CI evidence; production migration replay and deployment remain open.
## Feature-off read visibility coverage — 2026-12-17

Release validation run 140 passed all three jobs. The disposable SQL fixture now verifies restrictive SELECT gates as well as write gates:

- Moments, comments, likes and `moments` Storage objects are hidden from unrelated members while Moments is off; members retain access to their own moments, eligible own comments and own media for management.
- Community listings/posts, group-date listings and event listings are hidden when their respective feature flags are off; own membership/RSVP rows remain available for cleanup.
- Music shares are hidden from other members when Music is off; own shares remain available.
- The profile privacy gate and membership/skin lookup RPCs preserve access only through enabled Discover or legitimate existing social contexts (matches, inbound likes, active Speed Date, shared community, accepted group date or event RSVP), and mutual blocks override all such exceptions.

Run 140 passed the complete feature/privacy/skin/TURN PostgreSQL job, payment/retention/Storage job, and Edge Function/browser static checks. This validates the draft against the disposable release-foundation fixture, not a full production migration replay.
## Follow-up review — 2026-12-17

- [x] Added explicit transaction boundaries to candidate bundle 04 (BEGIN/COMMIT) and candidate bundle 05 (BEGIN/COMMIT); bundles 01–03 and 06–07 already have explicit wrappers.
- [x] Tightened the direct profile-read restrictive policy so non-owner/non-admin profile reads also require app availability; this closes unrelated profile reads during maintenance even when a match or shared social context exists.
- [x] Added a disposable SQL assertion that maintenance hides other members' profiles, including existing matches, while preserving access to the member's own profile.
- [x] Preserved the participant-scoped are_users_blocked helper in the disposable fixture; a duplicate unscoped helper was removed to avoid weakening the production-like authorization contract.
- [ ] Re-run the release validation workflow against the latest commit. The prior run 112 failed during the skin draft because its older fixture revision did not yet include the block helper; the helper is now present in the fixture. The latest edits have not yet been validated by a new CI run.
- [ ] Full ordered replay on isolated production-shaped Supabase staging and deployment remain blocked by the current Free-plan staging limitation. No live Supabase database was changed.
