# Amora migration provenance and overlap review — 2026-12-27

## Purpose

This review records source-level warnings and overlapping definitions found while reviewing candidate production bundles 01–07. It is not approval to apply any candidate SQL.

## Critical provenance finding: bundles 01–03 contain development-only source migrations

A scan of the bundled source comments found explicit instructions to use a separate development database, prelaunch branch, or isolated development project in 25 source-migration warning occurrences across bundles 01–03. The warning-bearing migrations are:

### Candidate bundle 01

- `20261214204311_identity_verification.sql`
- `20261214204316_identity_verification_admin_review.sql`
- `20261214204321_lock_verification_member_updates.sql`
- `20261214204326_phone_and_risk_signals.sql`
- `20261214204333_compatibility_matching.sql`
- `20261214204415_advanced_discover.sql`
- `20261214204422_advanced_messaging.sql`
- `20261214204427_voice_video_calls.sql`
- `20261214204445_blocked_members_unmatching.sql`
- `20261214204449_member_report_moderation.sql`

### Candidate bundle 02

- `20261214204455_moments_24_hour_stories.sql`
- `20261214204507_group_dating.sql`
- `20261214204514_interest_communities.sql`
- `20261214204519_events_group_meetups.sql`
- `20261214204526_music_discovery.sql`
- `20261214204600_membership_entitlements.sql`
- `20261214204615_notification_preferences.sql`
- `20261214204621_notification_event_triggers.sql`
- `20261214204625_moment_notification_events.sql`
- `20261214204631_community_event_notification_events.sql`
- `20261214204637_music_discovery_notification_events.sql`

### Candidate bundle 03

- `20261214204642_notification_quiet_hours_and_grouping.sql`
- `20261214204659_admin_payment_reporting.sql`
- `20261214204704_admin_support_centre.sql`
- `20261214204709_admin_activity_log.sql`
- `20261214204714_admin_staff_permissions.sql`
- `20261214204721_global_platform_settings.sql`
- `20261214204726_admin_staff_permission_audit.sql`
- `20261215044517_public_feature_flags_and_maintenance.sql`

Some source files have more than one warning comment; the list above is unique source filenames, not a count of warning lines.

**Disposition:** These warnings are a hard provenance-review gate. Do not apply bundles 01–03 to production merely because they were concatenated into files labelled “production compatibility candidate.” Each source migration must be reviewed against production catalog state, data assumptions, ownership/ACLs, dependencies, and product scope. Confirm with the migration author/owner whether each warning is historical/stale or still an active restriction. No warning should be removed just to make a deployment appear approved.

Bundles 04–07 had no comparable source-level development-only warning in this scan; they remain unapproved drafts and still require full execution and catalog comparison.

## Overlapping definition: public.profile_super_likes

The table is created with `CREATE TABLE IF NOT EXISTS` in both:

- Bundle 01, sourced from `20261214204415_advanced_discover.sql`
- Bundle 02, sourced from `20261214204600_membership_entitlements.sql`

The two definitions have the same columns, foreign keys, self-like check, and unique pair semantics. They differ in the name/order of the unique constraint:
- Bundle 01: `profile_super_likes_once`
- Bundle 02: `profile_super_likes_unique_pair`

Because bundle 01 runs first, the bundle 02 table declaration is a no-op on an already-created table; its differently named constraint does not replace the first constraint. Bundle 02 additionally creates `profile_super_likes_from_created_idx`, enables RLS again, and revokes direct `anon` and `authenticated` table privileges. Bundle 01 initially grants authenticated SELECT/INSERT and creates policies; bundle 02's later revoke removes those direct table grants. The resulting final ACL should be asserted after applying the full sequence. The duplicate table declaration is semantically compatible but obscures single-source ownership and creates name drift.

**Disposition:** Consolidate table ownership in one reviewed migration or explicitly document the intended create-once / harden-later sequence. Add a final catalog assertion for the expected constraint name, index, RLS state, policies, and effective grants. Do not assume both constraint names exist.

## Validation state

- Transaction-boundary static check for corrected bundle 04 and 05 has been added to CI.
- Existing isolated PostgreSQL feature/privacy/skin/TURN and payment/retention/Storage tests passed in run 1241.
- The complete candidate bundles have not yet been executed as a sequence against a disposable production-shaped baseline.
- Production has 22 recorded migrations, through `20261224072218_amora_admin_dashboard_core`; no candidate bundle was applied during this review.

## Required next steps

1. Obtain source-owner disposition for every development-only warning above.
2. Build an isolated production-shaped baseline from verified production schema metadata (do not use the dev-only core schema snapshot).
3. Apply source migrations individually in their intended order with `ON_ERROR_STOP`, then apply corrected bundles to a separate identical baseline.
4. Compare resulting catalogs: tables/columns, constraints, indexes, policies, RLS, grants, triggers, function bodies/owners/config, views, storage objects, publication membership, and migration history.
5. Reconcile all differences with the live production catalog and the actual release client before requesting approval for any production change.

## Safety boundary

This review changed documentation and CI only. No live Supabase schema, rows, flags, credentials, Paystack configuration, or Vercel deployment was changed.
