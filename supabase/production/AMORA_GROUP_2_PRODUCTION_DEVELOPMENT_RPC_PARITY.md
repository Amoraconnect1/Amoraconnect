# Group 2 — Production vs Development RPC Parity Audit

Date: 2026-12-17
Projects:
- Production: `jxhisqoyacqxpgcadsom`
- Development: `lirnvuitsjiwpumaugev`

Method: read-only comparison of public PostgreSQL function catalogs and execute ACLs. No production or development objects were modified.

## Inventory

- Production exposes 6 public functions.
- Development exposes 60 public functions.
- Only 6 function names are shared between environments.
- Development therefore contains 54 additional function names that are not present in production.

## Shared function names

| Function | Production | Development | Note |
|---|---|---|---|
| `are_users_blocked(uuid,uuid)` | SECURITY DEFINER | Invoker | Security mode drift; inspect body and caller/RLS behavior before migration. |
| `create_match_after_profile_like()` | Invoker | Invoker | Trigger function exists in both. Verify trigger attachment and exact body parity. |
| `enforce_profile_skin_membership()` | Invoker | Invoker | Trigger function exists in both. Verify trigger attachment and exact body parity. |
| `get_amora_public_settings()` | SECURITY DEFINER | Invoker | Security mode drift; review grants, underlying table policy and exact body. |
| `get_amora_visible_profile_memberships(uuid[])` | SECURITY DEFINER | SECURITY DEFINER | Shared but body/ACL parity still needs verification. |
| `process_amora_membership_payment(text,timestamptz)` | SECURITY DEFINER | SECURITY DEFINER | Shared critical payment RPC; verify body, ACL, schema and trigger parity before any deployment. |

## Development-only public functions

The following development function families have no matching production function name in the current catalog:
- Administration and staff: `admin_get_global_settings`, `admin_get_payment_overview`, `admin_list_activity_log`, `admin_list_member_reports`, `admin_list_risk_flags`, `admin_list_staff_permission_audit`, `admin_list_staff_permissions`, `admin_list_support_tickets`, `admin_list_verification_requests`, `admin_reply_support_ticket`, `admin_review_member_report`, `admin_review_risk_flag`, `admin_review_verification_request`, `admin_revoke_staff_permissions`, `admin_set_global_settings`, `admin_set_staff_permissions`, `get_amora_staff_access`, `is_amora_admin`, `is_amora_staff_scope`.
- Membership/discovery/dating: `activate_amora_profile_boost`, `amora_current_membership_plan`, `get_amora_boosted_profile_ids`, `get_amora_entitlement_status`, `get_amora_likes_received`, `get_amora_likes_received_priority`, `get_amora_nearby`, `get_amora_recommendations`, `is_amora_app_available`, `is_amora_feature_enabled`, `is_amora_username_available`, `save_amora_discovery_location`, `select_amora_profile_skin`, `send_amora_like`, `send_amora_priority_like`, `send_amora_super_like`, `set_amora_nearby_sharing`, `undo_last_amora_pass`, `unmatch_amora_member`.
- Communities/events/group dates/speed dating/music: `cancel_amora_event`, `cancel_amora_group_date`, `create_amora_community`, `create_amora_community_post`, `create_amora_event`, `create_amora_group_date`, `create_amora_music_share`, `delete_amora_music_share`, `finish_amora_speed_date`, `get_amora_community_member_counts`, `get_amora_event_rsvp_counts`, `get_amora_group_date_roster`, `get_amora_speed_date_status`, `join_amora_community`, `join_amora_speed_date_queue`, `leave_amora_community`, `leave_amora_event`, `leave_amora_speed_date`, `mark_amora_conversation_read`, `respond_amora_group_date`, `respond_amora_speed_date`, `rsvp_amora_event`.
- Internal helpers/triggers: `amora_list_owned_storage_objects`, `capture_amora_report_risk_signal`, `capture_amora_staff_permission_change`, `capture_amora_support_admin_activity`, `get_amora_astrology_compatibility`, `protect_profile_verified_flag`, `remove_match_after_block`.

## Deployment conclusion

Production is not functionally or structurally in parity with development. It is unsafe to promote all development functions or replay development migrations as a single batch.

The production rollout must be feature-staged and dependency-ordered:
1. Shared core schema and identity/profile dependencies.
2. Member visibility, blocks, matching and discovery RPCs.
3. Membership entitlements, payments and profile cosmetics.
4. Messaging, moments, notifications and private media.
5. Communities, events, group dates, music and Speed Dating.
6. Admin/staff controls, audit/risk triggers and support operations.
7. Edge Functions and provider secrets only after their schema and RPC dependencies are deployed.

Each stage requires source DDL, constraints/indexes, trigger attachments, function bodies, function ACLs, table RLS policies, Storage policies and application call-site verification. Preserve the existing production payment RPC contract and historical payment records.

## Explicit drift warnings

- `are_users_blocked` has different SECURITY DEFINER modes across environments. Do not change either mode until both function bodies, grants and all call paths are compared.
- `get_amora_public_settings` has different SECURITY DEFINER modes. The development version's search path and public return shape must be reviewed before considering parity.
- Shared function names do not prove shared behavior; body hashes or exact definition comparisons are still required.

No migrations were applied, no functions/grants were changed, and no data was modified.
