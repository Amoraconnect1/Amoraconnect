# AmoraConnect Group 1 — Database Compatibility Inventory

**Audit date:** 2026-12-16  
**Production Supabase project:** `jxhisqoyacqxpgcadsom`  
**Development Supabase project:** `lirnvuitsjiwpumaugev`  
**Release branch:** `production-release-2026-12-16`

## Read-only audit result

The production and development databases were inspected using read-only schema inventory queries. No schema changes, migrations, data updates, or production writes were performed.

| Inventory | Production | Development |
|---|---:|---:|
| Public base tables | 18 | 49 |
| Public routines | 6 | 74 |
| Applied migrations | 18 | 81 |

The development database therefore has **31 public tables** and **68 public routines** not present in the production inventory. This is a schema inventory comparison; each object still needs dependency, privilege, RLS and client-call-site review before it can be included in a production migration.

## Development-only public tables

- `amora_admin_activity_log`
- `amora_admin_staff_permission_audit`
- `amora_admin_staff_permissions`
- `amora_admins`
- `amora_communities`
- `amora_community_members`
- `amora_community_posts`
- `amora_event_rsvps`
- `amora_events`
- `amora_group_date_members`
- `amora_group_dates`
- `amora_music_shares`
- `amora_profile_boosts`
- `amora_push_subscriptions`
- `amora_risk_flags`
- `amora_speed_date_queue`
- `amora_speed_date_sessions`
- `amora_support_ticket_audit`
- `amora_support_tickets`
- `member_date_plans`
- `member_discovery_locations`
- `member_entitlement_usage`
- `member_match_profiles`
- `member_message_preferences`
- `member_notification_preferences`
- `member_profile_gallery`
- `member_profile_public_details`
- `member_safety_settings`
- `message_reactions`
- `profile_super_likes`
- `verification_requests`

## Development-only public routines

The development inventory contains these routines that are absent from the production inventory:

- `activate_amora_profile_boost`
- `admin_get_global_settings`
- `admin_get_payment_overview`
- `admin_list_activity_log`
- `admin_list_member_reports`
- `admin_list_risk_flags`
- `admin_list_staff_permission_audit`
- `admin_list_staff_permissions`
- `admin_list_support_tickets`
- `admin_list_verification_requests`
- `admin_reply_support_ticket`
- `admin_review_member_report`
- `admin_review_risk_flag`
- `admin_review_verification_request`
- `admin_revoke_staff_permissions`
- `admin_set_global_settings`
- `admin_set_staff_permissions`
- `amora_current_membership_plan`
- `amora_list_owned_storage_objects`
- `cancel_amora_event`
- `cancel_amora_group_date`
- `capture_amora_report_risk_signal`
- `capture_amora_staff_permission_change`
- `capture_amora_support_admin_activity`
- `create_amora_community`
- `create_amora_community_post`
- `create_amora_event`
- `create_amora_group_date`
- `create_amora_music_share`
- `delete_amora_music_share`
- `finish_amora_speed_date`
- `get_amora_astrology_compatibility`
- `get_amora_boosted_profile_ids`
- `get_amora_community_member_counts`
- `get_amora_entitlement_status`
- `get_amora_event_rsvp_counts`
- `get_amora_group_date_roster`
- `get_amora_likes_received`
- `get_amora_likes_received_priority`
- `get_amora_nearby`
- `get_amora_recommendations`
- `get_amora_speed_date_status`
- `get_amora_staff_access`
- `get_amora_visible_profile_skin_selections`
- `is_amora_admin`
- `is_amora_app_available`
- `is_amora_feature_enabled`
- `is_amora_staff_scope`
- `is_amora_username_available`
- `join_amora_community`
- `join_amora_speed_date_queue`
- `leave_amora_community`
- `leave_amora_event`
- `leave_amora_speed_date`
- `mark_amora_conversation_read`
- `protect_profile_verified_flag`
- `remove_match_after_block`
- `respond_amora_group_date`
- `respond_amora_speed_date`
- `rsvp_amora_event`
- `save_amora_discovery_location`
- `select_amora_profile_skin`
- `send_amora_like`
- `send_amora_priority_like`
- `send_amora_super_like`
- `set_amora_nearby_sharing`
- `undo_last_amora_pass`
- `unmatch_amora_member`

## Known shared-table column gaps to validate in the migration design

The production audit and current release compatibility review identify these development-client expectations:

- `profiles.is_verified`
- `profiles.incognito_enabled`
- `messages.message_type`
- `messages.media_path`
- `messages.media_mime_type`
- `messages.duration_seconds`
- `messages.read_at`
- `moments.expires_at`

Additional differences to inspect before finalizing migrations:

- notification foreign keys for Moment, community, event and music-share events;
- moderation review metadata on member reports;
- exact constraints, indexes, triggers, grants and RLS policy differences on all shared tables.

## Existing draft review

The existing file `supabase/production/drafts/20261216_shared_table_column_delta_DRAFT.sql` adds the listed profile, message and Moment fields. It is only a partial draft. It must be reviewed for constraint compatibility and integrated into a complete ordered migration plan. It is not a deployable migration and must not be run as-is.

## Next engineering steps

1. Inspect and map the 31 development-only tables to their source migrations, foreign-key dependencies, indexes, grants, RLS policies and storage use.
2. Inspect each of the 68 development-only routines, including exact signatures, security mode, search_path, grants and dependencies.
3. Compare every shared table's full column/constraint/index/trigger/policy definition.
4. Map each client RPC and table call to a required production object or a deliberate feature gate.
5. Design the migration sequence in dependency order, separating schema, functions, RLS/grants, triggers and storage.
6. Test the sequence in an isolated staging database before any production execution.

## Status

- [x] Read-only production/development inventory captured.
- [x] Counts and missing object lists recorded.
- [ ] Full shared-table definition diff completed.
- [ ] Per-object migration dependency map completed.
- [ ] Production migration sequence drafted and reviewed.
- [ ] Staging execution and validation completed.

**No production database changes were made by this audit.**


## Confirmed live schema deltas (column-level comparison)

A second read-only catalog comparison has now confirmed these exact missing columns in production relative to development:

| Production table | Missing development columns |
|---|---|
| `profiles` | `is_verified`, `incognito_enabled` |
| `messages` | `message_type`, `media_path`, `media_mime_type`, `duration_seconds`, `read_at` |
| `moments` | `expires_at` |
| `notifications` | `moment_id`, `community_id`, `event_id`, `music_share_id` |
| `profile_likes` | `is_priority` |
| `member_reports` | `reviewed_by`, `review_note` |

The comparison covered all public tables present in both environments. This is a column-name delta only; the constraints/defaults/types and dependent objects for each field still need source migration review.

## Storage configuration comparison

| Bucket | Production | Development |
|---|---|---|
| `avatars` | public, 5 MiB | public, 5 MiB |
| `moments` | private, 50 MiB | private, 50 MiB |
| `chat-media` | absent | private, 20 MiB |
| `profile-media` | absent | public, 10 MiB |
| `verification-selfies` | absent | private, 5 MiB |

Production has 7 storage object policies; development has 16. The policy names and predicates must be compared individually before any policy is promoted. In particular, do not create a public bucket or relax access simply to make a client upload work.

## RLS inventory comparison

All 18 production public tables have RLS enabled. The production inventory reports 36 public-table policies in total; the development inventory reports 69. Policy counts are not a security equivalence test: policy command, role, USING predicate, WITH CHECK predicate, and function dependencies must be compared for each shared and new table.

The catalog comparison also confirms the 6 production routines and 74 development routines. Development routines include many SECURITY DEFINER functions. Each one must be reviewed for authorization checks, fixed `search_path`, exact EXECUTE grants, and data exposure before any production counterpart is authored.

## Updated findings

- [x] Exact shared-table column-name delta captured.
- [x] Storage bucket and storage-policy count delta captured.
- [x] RLS-enabled status and public policy counts captured.
- [ ] Full policy predicate/grant/trigger/index/constraint comparison completed.
- [ ] Routine source/security review completed.


## Privilege audit — newly identified production hardening issue

A direct `information_schema.role_table_grants` comparison shows that production has residual table-level privileges that should not be granted to API roles:

- `anon` currently has `REFERENCES`, `TRIGGER`, and `TRUNCATE` on `member_reports`, `profile_passes`, `profile_skin_purchases`, and `user_blocks`.
- `authenticated` also has `REFERENCES`, `TRIGGER`, and `TRUNCATE` on those same four tables.
- Production authenticated role has direct `INSERT` on `profile_likes`, `profile_passes` and `profile_skin_selections`. Final development grants show that `profile_passes` INSERT is intentionally retained because the client upserts passes directly; undo is RPC-based. In contrast, `profile_likes` INSERT and all direct `profile_skin_selections` writes are absent from final development grants and must be revoked so likes and skin selection use their quota/entitlement-aware RPCs.
- Production's `member_reports` does not show a direct authenticated INSERT or SELECT grant in this catalog output, although the source moderation migration expects member report creation and privileged admin review. This mismatch needs to be corrected deliberately in the release migration.
- Development still has one anon-exposed table/view, `amora_public_feature_flags`, with SELECT plus residual REFERENCES/TRIGGER/TRUNCATE grants; it should be checked for view security-invoker behavior and narrowed to SELECT only.

These are table-level ACL findings, not proof that a role can bypass RLS for every operation. Nevertheless, the unnecessary TRUNCATE/TRIGGER/REFERENCES privileges should be explicitly revoked in the production-specific hardening plan. No privileges have been changed in production.

## Full RLS/ACL comparison caveats

- Production has RLS enabled on all 18 public tables.
- Policy predicates are not interchangeable by name or count. In particular, production's profile and messaging policies predate the development feature/maintenance gates and final incognito visibility rules.
- The final development migration set revokes direct writes for several security-sensitive actions and moves them behind SECURITY DEFINER RPCs (likes, passes, super-likes, skin selection, verification review). Production must match the final effective ACLs and RPC grants, not the intermediate migration state.
- Production grants broad service_role table-level REFERENCES/TRIGGER/TRUNCATE privileges by default across its 18 tables. service_role is trusted server-side only, but the release plan will make explicit only where necessary rather than treating those defaults as an application-role contract.


## Client dependency inventory — app.js

A static scan of the current `amora-prelaunch` client (`app.js`, 325,305 characters) extracted direct Supabase table/bucket and RPC references.

### Client tables and storage buckets referenced

`amora_communities, amora_community_members, amora_community_posts, amora_event_rsvps, amora_events, amora_group_date_members, amora_group_dates, amora_music_shares, amora_support_tickets, avatars, chat-media, conversations, matches, member_date_plans, member_match_profiles, member_message_preferences, member_notification_preferences, member_profile_gallery, member_profile_public_details, member_reports, member_safety_settings, membership_payments, membership_subscriptions, message_reactions, messages, moment_comments, moment_likes, moments, notifications, profile-media, profile_likes, profile_passes, profile_skin_purchases, profile_skin_selections, profiles, user_blocks, verification-selfies, verification_requests.`

### Client RPC references

`activate_amora_profile_boost, admin_get_global_settings, admin_get_payment_overview, admin_list_activity_log, admin_list_member_reports, admin_list_risk_flags, admin_list_staff_permission_audit, admin_list_staff_permissions, admin_list_support_tickets, admin_list_verification_requests, admin_reply_support_ticket, admin_review_member_report, admin_review_risk_flag, admin_review_verification_request, admin_revoke_staff_permissions, admin_set_global_settings, admin_set_staff_permissions, are_users_blocked, cancel_amora_event, cancel_amora_group_date, create_amora_community, create_amora_community_post, create_amora_event, create_amora_group_date, create_amora_music_share, delete_amora_music_share, finish_amora_speed_date, get_amora_astrology_compatibility, get_amora_boosted_profile_ids, get_amora_community_member_counts, get_amora_entitlement_status, get_amora_event_rsvp_counts, get_amora_group_date_roster, get_amora_likes_received_priority, get_amora_nearby, get_amora_public_settings, get_amora_recommendations, get_amora_speed_date_status, get_amora_staff_access, get_amora_visible_profile_memberships, get_amora_visible_profile_skin_selections, is_amora_admin, is_amora_username_available, join_amora_speed_date_queue, leave_amora_speed_date, mark_amora_conversation_read, respond_amora_group_date, respond_amora_speed_date, save_amora_discovery_location, select_amora_profile_skin, send_amora_like, send_amora_priority_like, send_amora_super_like, set_amora_nearby_sharing, undo_last_amora_pass, unmatch_amora_member.`

The RPC scan finds **57 direct RPC names** in the client. A complete client-to-database contract still requires checking dynamically constructed calls and other JS modules; this is not yet the final mapping.

### Release compatibility implications

- Most of these client dependencies are development-only tables, buckets, or routines and are absent from production.
- Production's 6 routines are insufficient for the current release client.
- The client expects `chat-media`, `profile-media`, and `verification-selfies`, which do not exist in production.
- Do not publish this release client against the current production database until every referenced object is either migrated safely or the feature is gated off in the release client.

## Migration review progress

In addition to the first 9 high-priority files, a second tranche of 12 migration files has been inspected for object creation, policy, trigger, and grant behavior. Reviewed in this tranche:

- `20261214204427_voice_video_calls.sql`
- `20261214204434_better_profiles.sql`
- `20261214204439_safety_tools.sql`
- `20261214204445_blocked_members_unmatching.sql`
- `20261214204507_group_dating.sql`
- `20261214204514_interest_communities.sql`
- `20261214204519_events_group_meetups.sql`
- `20261214204526_music_discovery.sql`
- `20261214204600_membership_entitlements.sql`
- `20261214204625_moment_notification_events.sql`
- `20261214204631_community_event_notification_events.sql`
- `20261214204637_music_discovery_notification_events.sql`

Key source-derived dependencies:
- Group dates depend on their date and member tables plus membership/feature authorization helpers.
- Communities/events/music sharing each create dedicated tables and server-side RPCs; their client write privileges are intentionally restricted.
- Membership entitlements move quota-sensitive likes, passes, boosts and skin selection behind server-side RPCs; direct table writes are revoked.
- Notification event migrations progressively add event-specific foreign keys/types and private trigger helpers. The initial notification type constraint must be updated before those triggers can run.
- Voice/video calling depends on Realtime `realtime.messages` policies, not just public-schema migrations.
- Better profiles adds a private profile-media bucket and member gallery tables; these must preserve per-user storage object ownership and profile visibility rules.


## Production catalog definition diff — 2026-12-16

A second read-only catalog pass inspected production foreign keys, constraints, indexes, triggers, policies and actual shared-table column definitions. The production schema confirms the following:

### Confirmed notification incompatibility

- Production notifications has no moment_id, community_id, event_id or music_share_id columns.
- Production has only the notifications_match_id_fkey and notifications_user_id_fkey relationships. The event-specific foreign keys are absent.
- Production's notifications_type_check is exactly CHECK (type = 'new_match'). It must be replaced with the reviewed final allowlist before event-specific notification triggers are installed.
- The event foreign keys cannot be added until the referenced community, event and music-share tables exist. The migration must create these dependencies first and use the final source-defined ON DELETE behavior.

### Confirmed production shared-column baseline

Production's actual catalog shows that the missing columns recorded above are genuinely absent, not just differently named. In particular:
- moments.expires_at is absent, so the 24-hour backfill and not-null/check constraints remain required.
- messages currently contains only the base text-message fields; message metadata, media and read-receipt support is not installed.
- member_reports currently has reviewed_at but lacks reviewed_by and review_note; the reviewer FK and length/status constraints must follow the reviewed moderation source.
- profile_likes.is_priority is absent; priority-like support also depends on its entitlement and RPC path, not merely adding a boolean.

### Foreign-key dependency check

Production's current foreign keys reference only existing production foundation objects (including Auth users, matches, conversations, moments and subscriptions). The notification FKs to communities, events and music shares are not present in production. This confirms the dependency order must create the referenced feature tables before adding notification relationships.

### Important release implication

The 18-table production database is not compatible with the current full-feature release client. Do not promote the client or execute the development migrations wholesale. The safe path is a production-specific, dependency-ordered migration set, tested on an isolated staging database, with each feature's final RLS, grants, storage and RPC behavior included.

Scope of this pass: production catalog definitions were captured directly. The full production-vs-development predicate-by-predicate diff for every shared table, including trigger bodies and storage object policy expressions, is still outstanding. No production writes were performed.


## Trigger inventory comparison — 2026-12-16

A read-only information_schema trigger inventory confirms that production currently has only these public-table trigger actions:

- matches INSERT: on_match_create_notifications -> private.create_match_notifications()
- profile_likes INSERT: on_profile_like_create_match -> create_match_after_profile_like()
- profile_skin_selections INSERT and UPDATE: enforce_profile_skin_membership_trigger -> enforce_profile_skin_membership()
- profiles UPDATE: set_profiles_updated_at -> private.set_profile_updated_at()

The development schema contains additional trigger families for admin/staff audit trails, communities, events, music shares, notification events, and other feature workflows. This confirms that promoting only table definitions or only RPCs would leave important automatic behavior missing. The final plan must install each trigger only after its target columns/tables and private helper functions exist, and must remove or replace obsolete duplicate notification triggers where the reviewed source specifies that.

This is an inventory-level trigger finding. Trigger function bodies, exact trigger ordering, and a complete predicate-by-predicate RLS comparison are still outstanding. No production triggers or policies were changed.


## Global-settings production compatibility cross-check — 2026-12-16

A fresh read-only catalog comparison corrected an earlier assumption: production's `amora_global_settings` key CHECK already permits `maintenance_mode`, as does development. The table's four columns also match by name/type. No new column or key-constraint migration is required for maintenance mode.

However, the FK/nullability behavior differs:

| Property | Production | Development source |
|---|---|---|
| `updated_by` nullable | YES | NO |
| FK delete action | `ON DELETE SET NULL` | `ON DELETE RESTRICT` |

The production setting table currently has no rows (read-only check). With no rows, helper defaults determine behavior: feature flags default enabled and maintenance defaults disabled. This is safe as a default but means an owner must explicitly persist settings to disable a feature or enable maintenance. Do not assume the empty table means maintenance is active.

The development source migration `20261214204721_global_platform_settings.sql` initially creates the seven feature keys; `20261215044517_public_feature_flags_and_maintenance.sql` later expands the allowlist to include maintenance mode. The production constraint already contains all eight values, so only function/helper and policy migration ordering remains relevant here.

**Unresolved policy choice:** production currently permits the `updated_by` reference to become NULL if an admin account is deleted; development blocks deletion while referenced. Keep production's existing behavior unless the owner explicitly chooses stricter admin-attribution retention. Do not silently change this FK or nullability as part of a feature migration.

No settings rows, constraints, FKs or data were changed.


## Applied migration-history reconciliation — 2026-12-16

Fresh read-only queries of `supabase_migrations.schema_migrations` confirm production has 18 applied migration records and development has 81. The histories are not interchangeable: production contains its own 18 baseline/payment/privacy migrations, while development contains the dev-only core snapshot plus the 80 post-baseline feature/security migrations. Production's last recorded version is `20261215205605`; the development sequence includes a later `20261216072912` migration. No production migration history rows were added or edited.

**Release rule:** the seven candidate bundles are source material only. Do not insert the development migration versions into production's history or use a blanket `db push` to force parity. Build new production-specific migrations from the audited production baseline, with fresh CLI-generated timestamps and explicit dependency order. Before each deployment, compare the actual catalog—not only migration history—to the expected prior state, because the existing production migrations have their own names and object definitions.

This check confirms migration-history counts and entries only; it does not prove that every migration's effects are present or absent. Catalog reconciliation remains authoritative.


## Shared-table policy reconciliation — 2026-12-16

Fresh exact `pg_policies` comparison for `profiles`, `messages`, `member_reports`, `user_blocks`, membership tables and skin-purchase tables shows policy counts match for these selected tables, but names and expressions differ where development has newer protections:

- `profiles`: production still uses the earlier discoverable-profile SELECT policy and owner-only UPDATE. Development replaces these with a unified SELECT policy that enforces app availability, Discover flag, discoverability, visibility and incognito exceptions for prior likes/matches; UPDATE is maintenance-gated and permits admins. Production is missing `incognito_enabled` at this point, so the dev policy cannot be copied before the column and helper prerequisites exist.
- `membership_payments`, `membership_subscriptions`, `profile_skin_purchases`: production has member-own SELECT policies; development's consolidated policies additionally allow `is_amora_admin()`. Production admin reporting access is therefore not equivalent yet.
- `messages` and `user_blocks`: selected policy expressions are functionally aligned for participant/blocker scope and block checks, although formatting differs.
- `member_reports`: selected reporter-only SELECT and self-report INSERT policies match. Production still lacks moderation columns `reviewed_by` and `review_note` required by admin review routines.
- `profile_skin_selections`: own-row read/insert/update policies match.

**Important:** same policy counts do not establish equivalence. The release migration must replace policies by exact known names and verify expressions afterward; do not add duplicate permissive policies. For profile visibility, preserve self/admin access and liked/matched incognito exceptions while ensuring a disabled Discover feature does not hide existing member data unintentionally. Validate with authenticated member A, member B, admin and anon roles.


## Shared profile / messaging / safety foundation — 2026-12-16

Fresh production catalog inspection confirms the existing core tables are present with their original columns and useful indexes. Production currently lacks these development fields:

- profiles: `is_verified`, `incognito_enabled`.
- messages: `message_type`, `media_path`, `media_mime_type`, `duration_seconds`, `read_at`.
- moments: `expires_at`.
- profile_likes: `is_priority`.
- member_reports: `reviewed_by`, `review_note`.

The production catalog already has `messages_conversation_created_idx`, so that index is an idempotent no-op if retained in the draft. Existing messages have no media metadata; backfill as text. Existing profiles must default to unverified and non-incognito. Existing likes must default to ordinary. Existing Moments need an explicit expiry backfill from `created_at + 24 hours` before enforcing NOT NULL. Moderation review fields remain nullable. A production-specific additive draft was created at `supabase/production/drafts/20261216_shared_profile_messaging_safety_foundation_DRAFT.sql`.

**Review warning:** the draft is not approved or executable. It still requires production-shaped test data, check-constraint validation, client compatibility review, and post-migration assertions. No SQL was executed.


## Identity verification and private selfie-storage audit — 2026-12-16

Live production confirms no `verification_requests` table, no `amora_admins` table and no `verification-selfies` bucket or related storage policies. The development project has the full feature: `verification-selfies` is private, 5 MiB maximum, JPEG/PNG/WEBP; members can upload/read/replace only within their own user-id folder; admins can read through `is_amora_admin()`. `verification_requests` has one request per user, pending/approved/rejected states, reviewer consistency checks and owner-scoped member policies. Authenticated members have SELECT/INSERT/DELETE only; UPDATE is revoked. Admin RPCs are SECURITY DEFINER, postgres-owned, empty search_path, and granted to authenticated; the RPC checks `is_amora_admin()`. Development currently has one provisioned admin and zero verification requests; do not copy its user ID or data into production.

**Client issue found:** when a rejected member resubmits, `app.js` uploads a new selfie, deletes the rejected request row, and inserts a new request, but never deletes the old selfie object. Also, the current storage policies do not include an owner DELETE policy, so the app's cleanup call after request-insert failure can itself be denied. The production draft adds owner-only DELETE and documents the client fix: select old `selfie_path`, remove that old object, then delete the rejected row; ensure failed insert cleanup is allowed. Account deletion and orphan-object retention need a separate cleanup policy.

A consolidated production-specific draft is at `supabase/production/drafts/20261216_identity_verification_private_storage_admin_DRAFT.sql`. It depends on the shared-profile foundation's `profiles.is_verified` column. DRAFT ONLY; no SQL executed.


## Safety moderation and blocking reconciliation — 2026-12-16

Fresh production/dev catalog comparison:

- Both databases have the same core `member_reports`, `user_blocks`, `matches`, `profile_likes` columns except production is missing report review fields (covered by the shared foundation draft).
- Production has reporter-only SELECT and reporter-owned INSERT report policies, but the authenticated role lacks table SELECT/INSERT grants. The RLS policies alone therefore do not make the report form usable.
- Development grants authenticated SELECT/INSERT on reports and its admin list/review RPCs are postgres-owned SECURITY DEFINER with empty search_path and call `is_amora_admin()`. Production has neither admin report RPC.
- Production `user_blocks` has owner-scoped SELECT/INSERT/DELETE policies but no `user_blocks_remove_existing_match` trigger. Development has that trigger; blocking deletes both directional likes and the match.
- Production authenticated ACL on `user_blocks` includes residual REFERENCES/TRIGGER/TRUNCATE. Authenticated ACL on `member_reports` includes residual REFERENCES/TRIGGER/TRUNCATE; anon has residual REFERENCES/TRIGGER/TRUNCATE. Development already narrows report ACL to authenticated SELECT/INSERT and block ACL to authenticated SELECT/INSERT/DELETE.
- Production does not have `unmatch_amora_member(uuid)`; development does.

A production-specific safety moderation/blocking draft is at `supabase/production/drafts/20261216_safety_moderation_blocking_DRAFT.sql`. It depends on the shared report-review columns and identity admin helper. It adds report admin RPCs, corrects grants, installs block-trigger unmatching and adds secure unmatch RPC. DRAFT ONLY.

Retention decision remains open: `member_reports.reporter_id` and `reported_user_id` both cascade on auth-user deletion. Decide whether moderation evidence should be retained/anonymized before changing that behavior. No production SQL was executed.


## Account-deletion retention follow-up — 2026-12-16

The source migration `20261214204606_account_deletion_audit.sql` changes `membership_payments.user_id` to nullable and its FK to `ON DELETE SET NULL`, preserving transaction audit rows without a deleted member link. Production currently differs (FK is `ON DELETE CASCADE`). A production-specific draft now exists at `supabase/production/drafts/20261216_account_deletion_payment_retention_DRAFT.sql`. DRAFT ONLY. It does not issue refunds or change subscriptions.

Report evidence remains a deliberate hold: `member_reports.reporter_id` and `reported_user_id` currently cascade on auth deletion. Do not silently change this into retained identifying data. Decide whether reports should be deleted, retained with both identities anonymized, or retained only for a defined period before changing those FKs.


## Safety draft hardening and release UI compatibility — 2026-12-16

The safety moderation draft now also revokes direct EXECUTE from public/anon/authenticated on the SECURITY DEFINER block-trigger helper; the trigger can still invoke it. The unmatch RPC body was aligned to the reviewed development source implementation to keep its match ownership predicate within the delete statement.

A fresh exact release-source scan found the production-release client contains basic Discover report and block actions, but lacks the blocked-members list/unblock panel, admin report queue, identity admin UI, account-deletion UI and unmatch RPC interface. These must be ported with matching markup/styles in a separate tested client release. The backend draft alone does not make those screens appear.


## Owner-approved report retention policy — 2026-12-16

The product owner selected **retain reports in anonymized form** when an account is deleted. The production account-deletion draft now changes both participant FKs to `ON DELETE SET NULL`, makes those columns nullable, and installs a BEFORE DELETE Auth trigger. For any report involving the deleted account, the trigger removes both participant links, clears free-text `details` and moderator `review_note`, clears `reviewed_by`, and sets `anonymized_at`. It retains only the report category, status and timestamps. No username/email/phone/profile snapshots or reversible identifiers are retained. This depends on the shared foundation adding `review_note` / `reviewed_by` first. DRAFT ONLY; no production SQL has been run.


## Anonymization draft source-validation correction — 2026-12-16

Read-only dev catalog and migration-source checks confirm the report fields are `reporter_id`, `reported_user_id`, `reason`, `details`, `status`, `created_at`, `reviewed_at`, `reviewed_by`, and `review_note`. The reason CHECK allows only the existing seven categories; status CHECK allows pending/reviewing/resolved/dismissed. The production FK names match the draft's explicit replacement names and both participant FKs currently cascade. The anonymization trigger was tightened so deletion of EITHER participant sets BOTH participant IDs NULL, clears details/review_note/reviewed_by, and stamps anonymized_at. It also clears a reviewer-authored note if only the reviewer account is deleted. The dev admin queue already renders a NULL reported_user_id as “Anonymized report” and uses generic reporter fallback text. No production SQL executed.


## Final shared-policy and ACL reconciliation findings — 2026-12-16

- Current live public policy counts are production 36 and development 70.
- Exact predicate comparison identified outdated production policies for profiles, messages, Moments/comments/likes, membership payment/subscription reads and skin-purchase reads. The final replacement definitions are in `20261216_shared_rls_policy_reconciliation_DRAFT.sql`.
- The production direct `profile_likes` INSERT privilege and obsolete INSERT policy must be removed; current client calls `send_amora_like(uuid)`.
- The production direct INSERT/UPDATE/DELETE privileges on `profile_skin_selections` must be removed; the client calls `select_amora_profile_skin(text)`. Preserve SELECT.
- Keep authenticated `profile_passes` INSERT: the current client intentionally upserts passes directly, while undo uses `undo_last_amora_pass()`.
- Notification CHECK is currently `type='new_match'` in both environments despite eight event types emitted by the source triggers. A dedicated CHECK compatibility draft is required before event triggers.
- Realtime publication needs `public.notifications` added because the current client subscribes to it.
