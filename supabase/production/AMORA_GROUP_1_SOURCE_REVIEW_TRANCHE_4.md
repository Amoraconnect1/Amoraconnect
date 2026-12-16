# Group 1 — Source migration review tranche 4

**Reviewed:** 2026-12-16  
**Source branch:** `amora-prelaunch`  
**Scope:** Full static source review of the remaining migration families, with cross-check against the previous tranches and the current client/Edge Function code.  
**Execution:** Read-only. No SQL was run against production or development.

## Source coverage

The source directory contains 81 SQL files: one development core-schema snapshot and 80 post-baseline migrations. The core snapshot is intentionally excluded from the production candidate sequence. The 80 post-baseline migrations have now been accounted for across the source-review tranches and the four foundational feature migrations listed below.

The four foundational migrations were reviewed in this tranche:
- `20261214204507_group_dating.sql`
- `20261214204514_interest_communities.sql`
- `20261214204519_events_group_meetups.sql`
- `20261214204526_music_discovery.sql`

Additional migration files reviewed in this tranche:
- `20261214204659_admin_payment_reporting.sql`
- `20261214204704_admin_support_centre.sql`
- `20261214204709_admin_activity_log.sql`
- `20261214204714_admin_staff_permissions.sql`
- `20261214204721_global_platform_settings.sql`
- `20261214204726_admin_staff_permission_audit.sql`
- `20261214204828_security_and_policy_hardening.sql`
- `20261214204859_global_table_privilege_hardening.sql`
- `20261215044517_public_feature_flags_and_maintenance.sql`
- `20261215044703_service_role_public_settings_execute.sql`
- `20261215044803_feature_flag_row_level_enforcement.sql`
- `20261215044829_maintenance_row_level_gate.sql`
- `20261215045013_support_staff_scope_enforcement.sql`
- `20261215045345_public_flags_invoker_view.sql`
- `20261215045422_public_flags_invoker_view_rls.sql`
- `20261215045510_limit_visible_skin_lookup.sql`
- `20261215045817_member_rpc_feature_and_maintenance_guards.sql`
- `20261215045838_guard_feature_read_rpcs.sql`
- `20261215045900_guard_discover_mutations.sql`
- `20261215045937_storage_feature_and_maintenance_gates.sql`
- `20261215050528_owner_premium_preview_entitlements.sql`
- `20261215050548_group_date_feature_response_guard.sql`
- `20261215061648_discover_age_distance_preferences.sql`
- `20261215081616_visible_profile_membership_labels.sql`
- `20261215212858_enforce_incognito_on_profile_maintenance_policy.sql`
- `20261215213356_enforce_incognito_across_discovery_endpoints.sql`
- `20261215213416_remove_broad_feature_and_maintenance_rls_policies.sql`
- `20261215213452_complete_incognito_rls_visibility_rules.sql`
- `20261215213501_allow_incognito_profiles_to_liked_members.sql`
- `20261215213506_keep_initiated_incognito_likes_visible.sql`
- `20261215213519_require_server_side_like_quota_enforcement.sql`
- `20261215213602_hide_incognito_profiles_from_boost_ranking.sql`
- `20261215213630_restrict_member_discovery_helper_rpcs.sql`
- `20261215214357_add_secure_speed_dating_sessions.sql`
- `20261215214410_harden_speed_date_session_decisions.sql`
- `20261215214428_allow_early_speed_date_decisions.sql`
- `20261215214559_require_speed_date_preference_profiles.sql`
- `20261215214633_add_finish_speed_date_rpc.sql`
- `20261215214655_require_finished_speed_date_before_choice.sql`
- `20261215214727_bind_speed_date_signals_to_session_members.sql`
- `20261215214740_enforce_speed_date_decision_deadline.sql`
- `20261215214907_add_astrology_compatibility_lookup.sql`
- `20261215215104_limit_astrology_to_visible_adult_profiles.sql`
- `20261215215141_remove_duplicate_match_notifications_trigger.sql`
- `20261215215206_cancel_speed_dates_after_member_block.sql`
- `20261216063554_add_missing_foreign_key_indexes.sql`
- `20261216063710_consolidate_member_profile_and_payment_policies.sql`

The remaining post-baseline files are recorded in tranches 2 and 3. Cross-checking those lists against the source directory yields coverage of all 80 post-baseline migration filenames. This is a source-level review only; it is not proof of successful replay or runtime behavior.

## Critical source findings

### 1. Maintenance and feature gates are removed without complete replacements

The source first creates restrictive gates:
- `20261215045937_storage_feature_and_maintenance_gates.sql` adds restrictive policies to `storage.objects` for maintenance mode and the Moments feature flag.
- `20261215044829_maintenance_row_level_gate.sql` adds a restrictive maintenance policy to every then-existing RLS-enabled public table.
- `20261215044803_feature_flag_row_level_enforcement.sql` adds restrictive feature policies to Discover, Moments, communities, group dates, events, music and membership tables.

Later migrations remove these gates:
- `20261215213029_tighten_media_storage_policies.sql` drops both storage gate policies and creates no replacement.
- `20261215213416_remove_broad_feature_and_maintenance_rls_policies.sql` drops the maintenance gate from every public table except `profiles` and drops the named feature gates across the feature tables.

This is not fully compensated by RPC guards. Static client review confirms direct table writes remain in use for:
- `moments` insert/delete;
- `moment_likes` insert/delete;
- `moment_comments` insert;
- `profile_passes` upsert;
- additional direct member settings, message-reaction and date-safety operations.

The client also reads feature tables directly (including communities, events, music shares, Moments and profile extensions). Removing the restrictive table gates therefore allows some direct table operations and reads to continue while the feature is disabled or maintenance is active. The removed storage gates also leave the Moments bucket without those two explicit global restrictions.

**Disposition:** Release blocker. Reconcile the final RLS/storage policies so maintenance and feature flags are enforced for every direct client table/storage operation, or move the affected operations behind guarded RPCs. Do not restore blanket policies blindly: preserve public feature-flag reads, member-owned safety/settings operations that are intentionally allowed during maintenance, and owner/service-role paths. Verify every table and bucket against the actual client call sites.

### 2. Speed Dating session RPCs do not consistently enforce maintenance/feature switches

The queue-join RPC checks both app availability and Discover availability. The later final definitions of:
- `get_amora_speed_date_status()`
- `finish_amora_speed_date(uuid)`
- `respond_amora_speed_date(uuid, boolean)`

do not check `is_amora_app_available()` or `is_amora_feature_enabled('discover_enabled')`. The Realtime signaling policies validate participant membership, active session state, and block status, but do not check maintenance or the Discover feature flag either.

**Disposition:** Release blocker for the maintenance/feature-control contract. Add consistent server-side guards or explicitly define and test a safe drain/finish policy for already-active sessions. Do not simply prevent all session completion during maintenance if that would strand users in a live call.

### 3. Notification producer inventory is now complete at source level

Reviewed the SQL trigger producers and all six Edge Function entry points in the source branch. The SQL producers emit these eight types:
- `new_match`
- `new_message`
- `moment_like`
- `moment_comment`
- `community_post`
- `event_rsvp`
- `event_cancelled`
- `music_share`

The Edge Functions do not insert notification rows. `send-push-notification` reads an existing notification by ID and routes known types to preferences/features; it also contains future routing branches for `community_join` and `group_*` / `group_date*`, but no current SQL or Edge Function producer in the 80 migrations emits those types.

This confirms the eight-type allowlist in the existing notification compatibility draft for the current migration source set. Keep future-only types out until an actual producer and schema contract are added. The live production/development schema defect remains as recorded in tranche 3: type check only allows `new_match`, and `match_id` remains NOT NULL although non-match producers omit it.

**Disposition:** Source allowlist confirmed; still requires disposable-database event tests and production-specific FK/index reconciliation before execution.

### 4. Admin/staff and feature-flag chain

- Staff permission assignments are separate from owner-admin membership. Do not broaden `is_amora_admin()` to include staff.
- The support-scope migration grants only the support scope to support RPCs; any future staff-facing moderation, verification, payment or health RPC must check its own matching scope.
- Staff permission changes are audited through a trigger; the audit table remains service-role-only and owner-visible through its RPC.
- The public feature-flags view is narrowed to the eight public booleans and uses `security_invoker=true`; the underlying table grants only the two public columns and applies a row policy restricting visible keys.
- The global settings table has an FK delete-behavior difference from production. Keep that decision explicit.
- Admin payment reporting is read-only and owner-admin gated. It reports KES totals from the payment ledger; verify the meaning of `amount_kes` for converted non-KES payments before relying on those totals.

### 5. Incognito, priority likes and recommendation hardening

- The final source applies incognito visibility to recommendations, profile RLS, galleries/public profile details, memberships/skins, nearby discovery, boost ranking and astrology lookup.
- The intended exception is that a member who has already been liked by an incognito member can see that initiating member in Likes You; the later migration deliberately preserves this.
- The final client-facing priority-like inbox is based on a real `profile_likes` row with `is_priority=true`; its quota uses the same UTC daily window as ordinary likes.
- The direct insert policies for ordinary likes and super likes are removed so quota enforcement is server-side. The client still writes passes directly; preserve an explicit feature/maintenance policy for that table if direct pass writes remain.

### 6. Speed Dating session lifecycle and signaling

- Queue matching requires an eligible 18+ discoverable non-incognito profile and a completed preference profile.
- Queue matching is serialized with an advisory lock, locks a candidate queue row with SKIP LOCKED, and excludes blocked pairs and active/recent matched or passed pairs.
- Realtime signaling was tightened to bind payload sender/recipient to the two session participants; retain this check.
- Later migrations separate session finish from Like/Pass, bind choices to the session members, enforce a decision deadline and cancel active sessions after a block.
- Verify the Realtime publication/channel behavior and all concurrent queue/decision cases in runtime tests; SQL policy definitions alone are not a live signaling test.

### 7. Signup and index hardening

- The final DOB trigger definition uses the corrected ASCII digit regex and validates the parsed date plus adult age before creating profile/private DOB rows. Do not use the immediately preceding intermediate regex version.
- Username uniqueness errors are translated only for the expected lower-case unique constraint; unrelated unique violations are re-raised.
- The final FK index migration adds indexes for newly introduced FK columns, including notification event FKs. It must run only after all referenced tables and columns exist.

## Final source-review disposition

- [x] All 80 post-baseline migration filenames accounted for and reviewed at source level across tranches 2, 3 and 4 plus the four foundational feature migrations.
- [x] Notification SQL producers and Edge Function consumers inventoried; current emitted type allowlist confirmed.
- [x] Critical maintenance/feature-gate regression identified and documented.
- [x] Speed Dating maintenance/feature-guard gap identified and documented.
- [ ] Correct the maintenance/feature RLS and storage design in a new reviewed draft.
- [ ] Add consistent Speed Dating RPC/Realtime gate behavior in a new reviewed draft.
- [ ] Reconcile every migration operation against the production baseline and preserve the two unresolved FK retention decisions.
- [ ] Replay the corrected sequence on an isolated staging clone and run the complete client contract test matrix.

**No production or development database schema, policies, data, storage objects or auth records were changed during this review.**


## Corrective draft work — 2026-12-16

Two non-executable correction drafts have now been added:

1. `drafts/20261216_feature_maintenance_gate_repair_DRAFT.sql` — restores scoped restrictive feature/maintenance policies to feature-owned public tables and restores separate storage maintenance/Moments gates. It deliberately avoids blanket policies on all public tables and skips missing tables for later production-baseline reconciliation. It requires a table-by-table catalog and direct-client-path test before any execution.
2. `drafts/20261216_speed_dating_feature_gate_drain_DRAFT.sql` — defines explicit drain behavior: feature-off/maintenance blocks new queue joins, removes queued members who have no active session, but allows an already-created session to finish and return its terminal result. It replaces the status RPC only and leaves finish/respond available for the existing decision window. Realtime remains limited to the two participants while the session is active and unblocked.

Both files are DRAFT ONLY and have not been run against either database. The source review remains complete; Group 1 still requires exact production catalog reconciliation, review of these drafts, isolated replay/testing, and a deliberate decision on the two differing foreign-key delete behaviors.


## Live catalog cross-check of the gate defect

A fresh read-only `pg_policy` / RLS catalog query was run against both the production project and the development project after preparing the drafts.

- Production confirms RLS is enabled on the relevant existing feature tables, but the listed direct-write tables have only their ordinary member/admin permissive policies; the expected restrictive feature/maintenance gates are absent. The Moments storage bucket likewise has owner/upload/read policies but no restrictive maintenance or Moments feature gate.
- Development confirms the later source state: feature tables have their ordinary member/admin policies, with no broad restrictive feature/maintenance gates; the profile table retains its own app-availability/Discover visibility logic. The storage catalog has object ownership policies but no restrictive maintenance/Moments feature gates.
- The production catalog has no production-side community, event, group-date or music tables, so the scoped repair draft deliberately skips those absent tables. They must be installed only after their dependencies are introduced in the reviewed production migration sequence.
- The development catalog includes those feature tables and confirms RLS is enabled. The repair draft is designed to apply the matching restrictive policy when each table exists.

This is catalog evidence, not a runtime test. The two repair drafts remain unexecuted. The feature-gate draft was narrowed further so maintenance blocks only Moments and chat-media storage, leaving avatar/profile-media and verification-selfie storage workflows available; Moments also has its own feature-off gate.


## Corrective draft review refinement — live catalog and behavior

The first feature-gate repair draft was deliberately revised after comparing it against the actual policy catalog and the product's existing-data access needs.

### Confirmed catalog facts

- Production has the `amora_global_settings` table and all eight expected keys: Discover, Moments, Communities, Group Dates, Events, Music, Premium Memberships and maintenance mode.
- Production does not yet have the feature helper functions or Speed Dating routines. Development does have `is_amora_admin()`, `is_amora_app_available()`, `is_amora_feature_enabled(text)`, and the Speed Dating RPCs. Therefore, neither corrective draft can be run against production as a standalone patch; prerequisite migrations must be installed first.
- Production currently has only the `avatars` public bucket and `moments` private bucket. Development also has private `chat-media` and `verification-selfies`, and public `profile-media`.
- Both current catalogs show the Moments bucket as private. This must remain unchanged.

### Feature-gate draft refinement

The earlier draft used broad `FOR ALL` restrictions on matches, Likes You data and premium purchase history. That would have blocked members from reading existing matches/inboxes/payment history when a feature was disabled. The revised draft now:
- Leaves `matches` entirely outside the Discover gate so existing matches and conversations remain accessible.
- Gates Discover interaction mutations while preserving existing Likes You / Super Likes reads.
- Gates all operations for feature-owned Moments, community, group-date, event and music data.
- Gates only mutations for membership payment/subscription/skin-purchase tables, preserving owner/admin history reads.
- Limits maintenance storage restrictions to mutations in Moments and chat-media; existing media reads remain available.
- Keeps a separate Moments feature-off gate and leaves avatars, profile-media and verification-selfie buckets unchanged.
- Uses the admin check only as an allowance inside restrictive predicates; it does not create a permissive policy or grant privileges.

### Speed Dating draft refinement

A queue-state ordering issue was found and fixed. When Discover is enabled, a live queue entry now takes precedence over an older terminal session result. When Discover is disabled/maintenance is active, any queue row is removed while a previous terminal result is still returned to the member. Existing active/decision-pending sessions continue to drain.

### Remaining validation

These are still drafts, not executed SQL. Before they can be called ready:
1. Apply prerequisites in an isolated clone and confirm the feature helper function definitions and grants.
2. Check policy command/role behavior against the full final production policy set; restrictive policies narrow access and never grant access.
3. Test every table/bucket operation in the matrix in each draft, including existing-match reads during Discover-off and existing media reads during maintenance.
4. Verify queue/session concurrency and feature-off transitions with two authenticated test members.
5. Reconcile absent production tables and storage buckets before generating the production migration.


## Notification index compatibility cross-check

A fresh read-only index-definition query confirms:
- `notifications_one_match_notice` is a normal unique index on `(user_id, match_id, type)`, not `NULLS NOT DISTINCT`. Relaxing `match_id` to nullable therefore allows multiple non-match notification rows with NULL match IDs.
- The source's `new_message` trigger intentionally uses that index to update/reset one grouped message notification per recipient/match/type.
- Development has separate partial unique indexes for Moment, community, event and music-share notification IDs; the corresponding migrations create those indexes before their trigger upserts.
- Production currently has only the original match index. The new partial indexes arrive with the feature migrations and must precede their respective notification triggers.

The notification compatibility draft now records this index behavior. No indexes or constraints were changed in either live database.


## Foreign-key retention decision evidence

A fresh read-only FK/column-nullability query confirms:

| Reference | Production | Development | Source intent |
|---|---|---|---|
| `membership_payments.user_id` | NOT NULL, ON DELETE CASCADE | Nullable, ON DELETE SET NULL | `20261214204606_account_deletion_audit.sql` explicitly makes it nullable and preserves payment audit rows after account deletion. |
| `amora_global_settings.updated_by` | Nullable, ON DELETE SET NULL | NOT NULL, ON DELETE RESTRICT | `20261214204721_global_platform_settings.sql` defines RESTRICT in the development source. |

**Recommendation for payment records:** adopt the source migration's nullable + SET NULL behavior. It preserves transaction reference, amount, provider and status while removing the direct user foreign-key link after account deletion. This is consistent with the app's no-refund-on-account-deletion rule and avoids deleting payment history. The source migration already implements this; it must be included and validated in the production migration sequence.

**Admin attribution remains an explicit decision:** retaining production's SET NULL behavior allows an administrator account to be deleted while preserving the global setting row, but loses the actor reference. Adopting development's RESTRICT behavior preserves the actor reference but can block deleting an administrator who last changed a setting. Do not silently alter this FK; resolve the intended admin-account deletion policy before final production migration assembly.

No FK, column nullability or payment records were changed during this check.


## Storage policy name and command cross-check

The current production `storage.objects` catalog has only owner-scoped Moments and avatar policies; the development catalog adds matched chat-media, profile-media and verification-selfie policies. Neither catalog has any policy named for maintenance or feature gating. The proposed repair policy names are not currently in use. The revised maintenance policies apply to INSERT/UPDATE/DELETE only for Moments/chat-media, so existing authenticated reads of media remain possible during maintenance; the Moments feature policy remains an all-command restriction. Existing bucket privacy and owner-folder policies remain the actual access-granting layer.


## Speed Dating client-contract cross-check — 2026-12-16

A fresh read-only comparison of the development database function definitions and the development client found:

- `get_amora_speed_date_status()` is `jsonb` with no arguments; the proposed replacement preserves that signature and returns the existing `waiting`, `session`, `matched`, `passed`, `expired`, `cancelled` and `idle` states, adding `unavailable` when maintenance/Discover is off and no session needs draining.
- The development client at `app.js` polls this RPC and explicitly handles `waiting` and `session`, then handles terminal results; any other state currently falls through to the idle UI and leaves the Join button visible. Therefore the new `unavailable` state requires an explicit client branch that hides/disables Join/Leave/Start/Decision controls, stops polling/countdowns, and shows a temporary-unavailable message.
- The current `production-release-2026-12-16` `app.js` predates Speed Dating and contains no Speed Dating UI. The feature client must be integrated into the release branch with the unavailable-state handler before the RPC repair is considered client-compatible.
- The development database confirms the exact routine signatures and that these SECURITY DEFINER routines use an empty `search_path`, are owned by `postgres`, deny anon execution and grant authenticated execution. The production database currently has none of the queried helper or Speed Dating routines, so migration prerequisites remain mandatory.

This is a source/catalog contract check only. No SQL was executed and no client behavior was changed in either live database.


## Global settings correction and dependency note — 2026-12-16

A fresh exact `pg_constraint` comparison confirms production already accepts all eight settings keys, including `maintenance_mode`. The table structure also matches by column/type. The earlier dependency concern is therefore not a missing key constraint; it is the missing helper/function/policy sequence and the absence of persisted settings rows in production. Current helper semantics default feature flags to enabled and maintenance to disabled when rows are absent.

The `updated_by` FK differs: production is nullable with `ON DELETE SET NULL`; development is non-null with `ON DELETE RESTRICT`. Retain production's current semantics unless the owner explicitly approves a stricter administrator deletion rule. This decision is separate from the payment-history FK, for which source intent clearly supports `ON DELETE SET NULL`.
