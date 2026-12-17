# Amora Group 2 — Production Database Architecture Gap Audit

Audit date: 2026-12-17  
Production project: `jxhisqoyacqxpgcadsom`  
Development project: `lirnvuitsjiwpumaugev`  
Baseline repository commit: `32d66cd698e0580dceafebd24b955af24965877e`

## Scope and safety

This pass used read-only Supabase metadata queries and project advisory checks. No production schema, rows, policies, migrations, billing settings, or Edge Functions were changed. No staging branch was created because Supabase branching may incur compute charges and the user has asked to avoid unnecessary costs.

## Verified environment comparison

| Item | Production | Development |
|---|---:|---:|
| Applied migration records | 18 | 81 |
| Public tables | 18 | 49 |
| Public tables with RLS enabled | 18 | 49 |
| Public tables with RLS disabled | 0 | 0 |

The difference in migration history is material: development has 63 more recorded migrations. Do not replay the development migration history directly against production.

## Production schema coverage gaps

Development contains 31 public tables not currently present in production:

- `verification_requests`
- `amora_admins`
- `amora_risk_flags`
- `member_match_profiles`
- `profile_super_likes`
- `member_discovery_locations`
- `message_reactions`
- `member_message_preferences`
- `member_profile_public_details`
- `member_profile_gallery`
- `member_safety_settings`
- `member_date_plans`
- `amora_group_dates`
- `amora_group_date_members`
- `amora_communities`
- `amora_community_members`
- `amora_community_posts`
- `amora_events`
- `amora_event_rsvps`
- `amora_music_shares`
- `member_entitlement_usage`
- `amora_profile_boosts`
- `member_notification_preferences`
- `amora_push_subscriptions`
- `amora_support_tickets`
- `amora_support_ticket_audit`
- `amora_admin_activity_log`
- `amora_admin_staff_permissions`
- `amora_admin_staff_permission_audit`
- `amora_speed_date_queue`
- `amora_speed_date_sessions`

## Column drift in shared tables

The development schema has these columns absent from the production schema:

| Table | Development-only columns |
|---|---|
| `profiles` | `incognito_enabled boolean`, `is_verified boolean` |
| `moments` | `expires_at timestamptz` |
| `profile_likes` | `is_priority boolean` |
| `notifications` | `community_id uuid`, `event_id uuid`, `moment_id uuid`, `music_share_id uuid` |
| `messages` | `duration_seconds integer`, `media_mime_type text`, `media_path text`, `message_type text`, `read_at timestamptz` |
| `member_reports` | `review_note text`, `reviewed_by uuid` |

These are candidates for staged migration only after application references, constraints, defaults, indexes, and policies have been checked.

## Security and integrity observations

- RLS is enabled on all 18 production public tables and all 49 development public tables.
- Production has 28 foreign-key constraints in the current metadata inventory.
- Production's current security advisory scan reports:
  - One RLS-enabled table with no direct policies: `amora_global_settings`. Its data is exposed through the narrow `get_amora_public_settings()` function; confirm the function is intentionally the only client read path before changing policy design.
  - Three callable SECURITY DEFINER functions are flagged. Their bodies show narrow purposes: public feature-flag retrieval, checking whether two users blocked one another (with an `auth.uid()` participant guard), and returning active plan labels only for discoverable profiles. Do not revoke or change them without checking frontend and RLS dependencies.
  - Leaked-password protection is disabled in Supabase Auth. This is an Auth dashboard setting and should be enabled during the dedicated Auth/security pass after confirming project configuration and user impact.
- The critical-severity issue query returned no findings.

## Safe next steps (ordered)

1. Inventory every development-only table's primary keys, foreign keys, unique/check constraints, indexes, triggers, grants, and RLS policies.
2. Trace application and Edge Function references for each missing table and each missing shared-table column.
3. Classify schema objects into required pre-launch, optional/later, and development-only groups.
4. Build a clean, ordered production migration set from the desired schema state. Do not replay the 81 development migration records as-is.
5. Add additive, backward-compatible changes first; backfill only where required; add constraints after checking existing rows.
6. Validate policy behavior and foreign-key/delete semantics using isolated test data.
7. Apply production changes only after the migration plan is reviewed and validated; preserve payment records and account-deletion audit requirements.

## Explicitly not done

- No production DDL or data changes.
- No migration history repair or baseline insertion.
- No table or column drops.
- No RLS policy broadening.
- No SECURITY DEFINER grant changes.
- No Auth setting changes.
- No paid staging branch creation.
