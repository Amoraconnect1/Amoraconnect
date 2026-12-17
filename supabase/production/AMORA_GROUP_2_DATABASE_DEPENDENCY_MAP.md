# Amora Group 2 — Missing Production Objects: Dependency Map

Date: 2026-12-17  
Source: read-only verbose table metadata from the development and production Supabase projects.

This map extends `AMORA_GROUP_2_DATABASE_ARCHITECTURE_GAP_AUDIT.md`. All 31 development-only tables have RLS enabled. The list below records their primary keys and the cross-table dependencies reported by Supabase. It is a planning artifact, not an applied migration.

## Dependency-aware migration batches

### Batch A — Identity, profile, discovery, and safety foundations

- `amora_admins` — PK `user_id`; FK to `auth.users(id)`.
- `member_match_profiles` — PK `user_id`; FK to `auth.users(id)`.
- `member_discovery_locations` — PK `user_id`; FK to `auth.users(id)`.
- `member_profile_public_details` — PK `user_id`; FK to `auth.users(id)`.
- `member_safety_settings` — PK `user_id`; FK to `auth.users(id)`.
- `member_message_preferences` — PK `user_id`; FK to `auth.users(id)`.
- `member_notification_preferences` — PK `user_id`; FK to `auth.users(id)`.
- `verification_requests` — PK `id`; FKs `user_id` and `reviewer_id` to `auth.users(id)`.
- `amora_risk_flags` — PK `id`; FKs `member_id` and `reviewer_id` to `auth.users(id)`.

### Batch B — Member interaction and media

- `member_profile_gallery` — PK `id`; FK `user_id` to `auth.users(id)`.
- `profile_super_likes` — PK `id`; FKs `from_user_id` and `to_user_id` to `auth.users(id)`.
- `message_reactions` — PK `id`; FKs `message_id` to existing `public.messages(id)` and `user_id` to `auth.users(id)`.
- `member_date_plans` — PK `id`; FK `user_id` to `auth.users(id)`.
- `member_entitlement_usage` — composite PK `(user_id, action, period_start)`; FK `user_id` to `auth.users(id)`.
- `amora_profile_boosts` — PK `id`; FK `user_id` to `auth.users(id)`.

### Batch C — Group experiences and communities

- `amora_group_dates` — PK `id`; FK `host_user_id` to `auth.users(id)`.
- `amora_group_date_members` — composite PK `(group_date_id, user_id)`; FKs to `amora_group_dates(id)` and `auth.users(id)`. Create after `amora_group_dates`.
- `amora_communities` — PK `id`; FK `created_by` to `auth.users(id)`.
- `amora_community_members` — composite PK `(community_id, user_id)`; FKs to `amora_communities(id)` and `auth.users(id)`. Create after `amora_communities`.
- `amora_community_posts` — PK `id`; FKs to `amora_communities(id)` and `auth.users(id)`. Create after `amora_communities`.
- `amora_events` — PK `id`; FK `host_user_id` to `auth.users(id)`.
- `amora_event_rsvps` — composite PK `(event_id, user_id)`; FKs to `amora_events(id)` and `auth.users(id)`. Create after `amora_events`.
- `amora_music_shares` — PK `id`; FK `user_id` to `auth.users(id)`.

### Batch D — Notifications and platform operations

- `amora_push_subscriptions` — PK `id`; FK `user_id` to `auth.users(id)`.
- `amora_support_tickets` — PK `id`; FK `user_id` to `auth.users(id)`. Self-referential ticket relationship metadata also exists; inspect exact source columns before migration.
- `amora_support_ticket_audit` — PK `id`; FKs to `amora_support_tickets(id)` and `auth.users(id)`.
- `amora_admin_activity_log` — PK `id`; FKs to `auth.users(id)` and `amora_support_tickets(id)`.
- `amora_admin_staff_permissions` — PK `user_id`; FKs `user_id` and `granted_by` to `auth.users(id)`.
- `amora_admin_staff_permission_audit` — PK `id`; metadata did not report a foreign key. Verify intended actor/subject references and grants before shipping.
- `amora_speed_date_queue` — PK `user_id`; FK to `auth.users(id)`.
- `amora_speed_date_sessions` — PK `id`; FKs `participant_a` and `participant_b` to `auth.users(id)`, plus `match_id` to existing `public.matches(id)`.

## Migration safety rules

1. Before copying any table, inspect its complete DDL, unique constraints, checks, indexes, triggers, grants, RLS policies, and storage references. This metadata map alone is not sufficient to recreate a secure table.
2. Create parent tables before child tables; the obvious dependencies are group dates → group-date members, communities → community members/posts, events → RSVPs, support tickets → ticket audit/activity log, and existing messages → message reactions.
3. Keep admin authorization tables and all staff audit trails inaccessible to ordinary members. Do not infer admin status from client-provided metadata.
4. Verify every SECURITY DEFINER RPC has a fixed search path, a strict caller/subject authorization check, and minimal output.
5. Do not make member-facing tables publicly readable merely to make frontend features work; preserve the exact RLS intent from the reviewed development definitions.
6. For any storage-backed media table, validate bucket privacy, object ownership, signed URL expiry, upload size/type limits, and deletion behavior.
7. Keep billing/entitlement ledgers and account deletion/audit records retained according to the approved product rules. Do not cascade-delete financial history.

## Remaining verification before a production migration

- Obtain and review full source SQL for each development migration, not just applied migration names.
- Inspect source columns for the reported self-referencing FKs in communities, events, music shares, and support tickets.
- Check orphaned references and duplicate/conflicting values before adding constraints.
- Confirm whether each feature is in the current launch scope; do not migrate all 31 tables solely because they exist in development.
- Generate one clean, ordered production migration series and validate it against a disposable database before production application.

No schema or data changes were made by producing this dependency map.


## RLS policy inventory: intentional server-only candidates

A separate read-only policy inventory found these development tables have RLS enabled but zero direct policies:

- `amora_admin_activity_log`
- `amora_admin_staff_permission_audit`
- `amora_admin_staff_permissions`
- `amora_admins`
- `amora_profile_boosts`
- `amora_push_subscriptions`
- `amora_risk_flags`
- `amora_speed_date_queue`
- `amora_support_ticket_audit`
- `member_entitlement_usage`

For the admin/staff, risk, audit, entitlement, push, and queue tables, default-deny RLS may be intentional if all access is mediated by trusted Edge Functions or tightly scoped RPCs. Before production migration, verify each table has a working server-side access path, service-role secrets are never shipped to the browser, and no client workflow expects direct PostgREST reads/writes. Do not add broad member policies merely to silence the no-policy advisory.

The development schema also has several feature tables with only SELECT policies (`amora_communities`, `amora_community_members`, `amora_community_posts`, `amora_event_rsvps`, `amora_events`, `amora_group_date_members`, `amora_group_dates`, `amora_music_shares`, `amora_speed_date_sessions`, and `profile_super_likes`). This is not automatically a defect: writes may be RPC/trigger-driven. Trace each feature's intended mutation path and verify it before declaring the module complete.
