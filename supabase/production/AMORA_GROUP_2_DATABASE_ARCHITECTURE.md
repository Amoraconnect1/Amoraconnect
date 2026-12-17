# AmoraConnect — Group 2 Database Architecture Blueprint

**Prepared:** 2026-12-17  
**Scope:** Group 2 — Database and architecture  
**Source of truth:** Read-only production catalog snapshot captured 2026-12-16, production/development inventory, client/source map, and reviewed migration dependency notes.  
**Status:** Architecture documentation only. No SQL was executed and no production or development database was changed.

## 1. Architectural guardrails

1. Treat the live production catalog and its 18-migration history as the production baseline. Do not replay the development core-schema snapshot or fabricate migration-history rows.
2. Treat the 80 post-baseline development migrations as source material to reconcile, not as a ready-made production migration sequence.
3. Every table in an exposed schema must have RLS enabled and an explicit, reviewed access model. RLS controls rows; SQL grants control whether the Data API can reach a table.
4. Grant only the Data API privileges the release client actually needs. Supabase's October 30, 2026 enforcement means new public tables must not be assumed to become API-visible automatically.
5. Keep authorization and quota-sensitive writes behind narrowly scoped database functions where the reviewed design requires them. Never trust user-editable Auth user metadata for authorization.
6. Keep sensitive identity data, verification media, push credentials and privileged audit data out of public read paths.
7. Keep schema changes as ordered, reviewable migrations. Do not apply drafts directly to production.

## 2. Logical data domains

The domains below describe the existing Amora model and intended ownership boundaries. They are not instructions to create duplicate tables.

| Domain | Existing / planned objects | Primary responsibility |
|---|---|---|
| Identity and profiles | `auth.users`, `profiles`, `private_user_details`, `member_profile_public_details`, `member_profile_gallery`, `verification_requests` | Account identity, public profile, private DOB, gallery and identity verification |
| Discovery and dating | `profile_likes`, `profile_passes`, `profile_super_likes`, `matches`, `conversations`, `member_match_profiles`, `member_discovery_locations` | Discovery inputs, mutual likes, match creation, recommendations and location preferences |
| Messaging | `messages`, `message_reactions`, `member_message_preferences` | Conversation messages, media metadata, read state, reactions and preferences |
| Social content | `moments`, `moment_likes`, `moment_comments`, `amora_communities`, `amora_community_members`, `amora_community_posts`, `amora_events`, `amora_event_rsvps`, `amora_group_dates`, `amora_group_date_members`, `amora_music_shares` | Ephemeral content and member-created social activities |
| Notifications | `notifications`, `member_notification_preferences`, private notification trigger helpers | Durable in-app events, preferences, quiet hours and event fan-out |
| Membership and payments | `membership_subscriptions`, `membership_payments`, `profile_skin_purchases`, `profile_skin_selections`, `member_entitlement_usage`, `amora_profile_boosts` | Paid plan state, immutable payment history, entitlements and premium actions |
| Safety and moderation | `user_blocks`, `member_reports`, `member_safety_settings`, `amora_risk_flags` | Member protection, reports, risk signals and moderation workflow |
| Administration and support | `amora_admins`, `amora_admin_staff_permissions`, `amora_admin_activity_log`, `amora_admin_staff_permission_audit`, `amora_support_tickets`, `amora_support_ticket_audit`, `amora_global_settings` | Least-privilege administration, auditability, support and feature controls |
| Platform delivery | `amora_push_subscriptions`, Storage buckets, Realtime policies and Edge Functions | Push delivery, private/public media and realtime signaling |

## 3. Core relationship and dependency flow

- `auth.users.id` is the identity anchor. A profile is created for each valid member; private DOB data remains in the private identity table.
- Dating actions reference member IDs from Auth-backed profiles. Mutual likes create one canonical match per unordered member pair.
- A conversation belongs to a match; the production catalog currently enforces one conversation per `match_id`.
- Messages belong to conversations and are visible only to the matched participants, subject to block/unmatch state.
- Moments and social activities belong to their creating member. Likes, comments, RSVPs and membership rows reference their parent content/activity and actor.
- Notifications belong to a recipient and may reference a match or a specific social event. Event-specific notification FKs can only be added after their referenced feature tables exist.
- Membership subscriptions and payment records belong to a member while active. Payment audit retention on account deletion requires nullable user references and deliberate SET NULL behavior; production currently differs from the intended retention design.
- Admin/staff actions must be authenticated through the trusted admin/staff authorization model and written to audit records. A client-supplied role or user metadata claim is not authority.

## 4. Dependency-ordered schema construction

Use the following dependency layers when turning the reviewed source into production-specific migrations:

1. **Foundation:** identity/profile base, private details, core dating tables and existing production-compatible keys.
2. **Shared-column extensions:** profile verification/incognito, message type/media/read state, Moment expiry, report review metadata, priority-like metadata and notification event columns.
3. **Feature tables:** discovery preferences/locations, message preferences/reactions, verification requests, communities/events/group dates/music, push subscriptions, support and admin audit structures.
4. **Referenced relationships:** foreign keys and check/unique constraints only after every referenced table and enum/value set exists.
5. **Functions and RPCs:** private helpers first; public RPC wrappers next, with exact argument/return signatures and explicit EXECUTE grants.
6. **RLS and SQL grants:** table-by-table policies with USING and WITH CHECK predicates; explicit Data API grants; revoke unnecessary TRUNCATE/TRIGGER/REFERENCES privileges from API roles.
7. **Triggers and event fan-out:** attach only after the target tables, constraints and helper functions are present; retain one canonical match-notification trigger.
8. **Storage and Realtime:** create buckets and object policies with correct privacy, ownership and MIME/size constraints; apply Realtime topic authorization separately.
9. **Client compatibility:** ensure every table, RPC, bucket and Edge Function used by the release client is either present and compatible or intentionally feature-gated.

## 5. Integrity invariants to preserve

- A member cannot create duplicate usernames under the agreed case-insensitive normalization rule.
- A member cannot be younger than 18; the date must be a real calendar date.
- A match represents one unordered pair only; reverse likes must not create duplicate matches.
- One conversation is associated with a match; only its two participants may read it.
- A block prevents new interaction and must clean up or disable the relevant match/conversation access consistently.
- A member cannot write another member's profile, messages, Moments, reactions, uploads, payment records or preferences.
- Membership entitlements are derived from verified subscription/payment state, never from client-submitted plan labels.
- Payment provider references are immutable per attempt; repeated callbacks are idempotent and cannot downgrade a successful payment.
- Moment expiry is derived from its actual creation timestamp and cannot exceed the 24-hour product limit.
- Notification event types and foreign keys must match the actual producers; non-match notifications must not be forced to carry a match ID.
- Account deletion must preserve the agreed payment audit history while removing or anonymizing personal data according to the approved retention rules.

## 6. Known architecture risks carried forward

| Risk | Current evidence | Required resolution |
|---|---|---|
| Production schema lags client | Production inventory: 18 public tables; original development inventory: 49; candidate bundles now contain 31 source feature tables plus one additional admin moderation audit table | Build production-specific migrations and client contract map |
| Migration histories diverge | Production: 18 records; development: 81 | Never replay all development migrations wholesale |
| Public API exposure defaults changed | Supabase enforces explicit exposure for new public tables | Add explicit grants and verify Data API exposure per table |
| Notification schema is incomplete | Production type constraint only allows `new_match`; event FKs absent | Apply dependency-ordered notification compatibility changes |
| Social notifications conflict with production schema | Production requires `notifications.match_id` and permits only `new_match`; event producers omit match_id and use additional types | Bundle 02 now makes match_id nullable and adds the eight observed notification types before producer installation; verify all event producers and unique conflict targets |
| Attachment-only messages conflict with production body check | Production `messages_body_check` requires a non-empty body, but the current client sends `body = ''` for media-only messages | Bundle 01 now relaxes only the non-empty requirement for non-text messages while retaining the 5,000-character limit; verify insert paths in rehearsal |
| Payment retention conflicts | Production `membership_payments.user_id` and `profile_skin_purchases.user_id` are NOT NULL with ON DELETE CASCADE. Account-retention draft changes both to nullable SET NULL; Group 5 adds immutable skin attempts. `member_reports` participant links are also changed to nullable SET NULL and anonymized before Auth deletion. Paystack webhook and SQL RPC retain late deleted-account charges as `captured_unapplied` without entitlements | Confirm account-retention runs before bundle 02; Group 5 owns the skin-attempt/status work, account-retention owns payment/skin/report deletion retention, and bundle 02 owns the membership captured_unapplied status/RPC guard. Verify membership/skin late callbacks, deleted-owner entitlements and anonymized report queues in isolated rehearsal |
| Sensitive media buckets missing in production | `chat-media`, `profile-media`, `verification-selfies` absent | Add only with reviewed private/public bucket and object policies |
| Admin identity not provisioned | Production admin helper/allowlist foundation absent | Resolve trusted owner identity and least-privilege model before admin rollout |
| Staging unavailable on Free plan | Supabase rejected branch creation because branching requires Pro | Use a no-cost, faithful isolated baseline only if its fidelity can be demonstrated; do not upgrade automatically |

## 7. Work sequence for Group 2

The per-table candidate constraint contract is recorded in `AMORA_GROUP_2_SHARED_TABLE_CONSTRAINT_DIFF.md`.

- [x] Establish domain boundaries and core relationship/dependency blueprint.
- [x] Convert the source inventory into machine-readable table and function reference maps (`AMORA_GROUP_2_DATABASE_DEPENDENCY_MAP.json`, `AMORA_GROUP_2_FUNCTION_DEPENDENCY_MAP.json`), including 31 source-migration table nodes plus the additional admin content moderation audit table.
- [x] Record known foreign-key delete-behavior conflicts and the approved payment-retention decision; static per-object FK/unique/check comparison is now documented for all captured and candidate tables.
- [x] Define documented naming, timestamp, status and identifier conventions from reviewed schema/source SQL.
- [x] Define a production-specific migration packaging convention that preserves production's independent history.
- [x] Add a production-safe schema drift report tool (`tests/production-baseline/compare_catalogs.py`) that compares schema-only snapshots without member data.
- [x] Perform an initial static index-overlap scan across seven candidate bundles; see `AMORA_GROUP_2_INDEX_RECONCILIATION.md`.
- [x] Perform an initial shared-table delta review across the production tables touched by candidate bundles; see `AMORA_GROUP_2_SHARED_TABLE_RECONCILIATION.md`.
- [x] Complete structural FK-supporting-index review across 77 captured/source FK definitions; no missing non-partial leading-column index remains after the two bundle 07 additions.
- [x] Capture a per-object baseline inventory of all 18 public production tables, including columns, nullability, PK/unique/check/FK constraints and index definitions (`AMORA_GROUP_2_PRODUCTION_CONSTRAINT_INDEX_INVENTORY.md`).
- [x] Map auxiliary production drafts and identify duplicate/superseded migrations (`AMORA_GROUP_2_AUXILIARY_DRAFT_DEPENDENCIES.md`).
- [x] Review all five candidate partial-index predicates and confirm no candidate expression indexes or candidate-to-candidate prefix overlaps.
- [ ] Validate partial-index semantics and actual query plans in the final production-shaped catalog; review the profile_likes prefix overlap before considering any DROP INDEX.
- [ ] Run the drift tool against a fresh candidate snapshot during the final testing phase.
- [ ] Complete remaining Group 2 architecture gates before final migration packaging: confirm account-retention precedes bundle 02, validate the static partial/expression-index review with final catalog and query-plan evidence, and confirm Group 3 RLS/grant contracts against the documented table inventory. Delayed-payment/null-owner behavior is now handled in the Group 5 SQL and Edge Function drafts, but final rehearsal remains open.

## 8. No-cost migration rehearsal path

**Selected harness:** GitHub Actions hosted runner with an ephemeral PostgreSQL 17.12 service, reconstructing the schema-only production baseline from `PRODUCTION_CATALOG_SNAPSHOT_2026-12-16.json` via `tests/production-baseline/build_baseline.py`. Candidate bundles and auxiliary drafts are applied only to disposable CI databases; no Supabase upgrade or paid staging branch is required.

**What this can validate:** PostgreSQL DDL, constraints, indexes, functions, grants, RLS policies, application triggers, migration idempotency and production-baseline drift, provided the reconstructed baseline and required extensions/helpers are complete.

**Known fidelity limits:** The generator uses a minimal `auth.users` stand-in and `auth.uid()` helper. It intentionally omits Supabase-managed Storage lifecycle triggers and does not emulate the managed Auth API, JWT issuance, Realtime server behavior, Edge Function runtime, or Paystack. These require separate final-phase integration checks using disposable test identities and provider test mode; they must not be inferred from a successful PostgreSQL replay.

**Status:** No-cost path selected and baseline reconstruction tooling exists. Full seven-bundle plus auxiliary-draft replay has not yet been run; fidelity and final assertions remain open for the final testing phase.

## 9. Release boundary

The production baseline constraint/index inventory and auxiliary draft dependency map are static review artifacts only; neither executes or authorizes a migration.

This blueprint does not create tables, alter constraints, grant API access, change RLS, provision admins, create Storage buckets, apply migrations or modify member/payment data. It documents the target architecture and the dependencies that later implementation must preserve. Final regression and end-to-end testing remain reserved for the final Amora testing phase, as requested by the owner.
