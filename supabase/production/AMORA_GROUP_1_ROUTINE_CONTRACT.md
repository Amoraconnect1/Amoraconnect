# AmoraConnect Group 1 — Exact development routine contract

**Source:** read-only PostgreSQL 17.12 catalog query against development project `lirnvuitsjiwpumaugev`, 2026-12-16.  
**Purpose:** exact overload, argument/default, return-type, security mode, search_path and EXECUTE ACL reference for the 68 routines missing from production.  
**Status:** reference contract only; not executable SQL and not proof that the release client is compatible.

All 68 routine names resolved to exactly one routine row in the current development catalog. Function body authorization and behavior still require source review and isolated actor tests.

| Routine | Full arguments (including defaults) | Returns | SECURITY DEFINER | search_path | EXECUTE ACL |
|---|---|---|---|---|---|
| `public.activate_amora_profile_boost` | `(none)` | `timestamp with time zone` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_get_global_settings` | `(none)` | `jsonb` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_get_payment_overview` | `(none)` | `jsonb` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_list_activity_log` | `p_limit integer DEFAULT 50` | `TABLE(activity_id uuid, actor_id uuid, action text, ticket_id uuid, previous_status text, new_status text, created_at timestamp with time zone)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_list_member_reports` | `(none)` | `TABLE(report_id uuid, reported_user_id uuid, reported_username text, reported_display_name text, reporter_username text, reporter_display_name text, reason text, details text, status text, created_at timestamp with time zone)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_list_risk_flags` | `(none)` | `TABLE(flag_id uuid, member_id uuid, username text, display_name text, signal_code text, signal_label text, severity text, report_count integer, signal_summary text, created_at timestamp with time zone)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_list_staff_permission_audit` | `p_limit integer DEFAULT 50` | `TABLE(id uuid, target_user_id uuid, actor_id uuid, action text, role text, permissions text[], created_at timestamp with time zone)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_list_staff_permissions` | `(none)` | `TABLE(user_id uuid, role text, permissions text[], granted_by uuid, created_at timestamp with time zone, updated_at timestamp with time zone)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_list_support_tickets` | `p_status text DEFAULT 'all'::text` | `TABLE(ticket_id uuid, member_id uuid, category text, subject text, message text, ticket_status text, staff_reply text, created_at timestamp with time zone, updated_at timestamp with time zone, member_username text, member_display_name text)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_list_verification_requests` | `(none)` | `TABLE(request_id uuid, member_id uuid, selfie_path text, submitted_at timestamp with time zone, member_username text, member_display_name text)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_reply_support_ticket` | `p_ticket_id uuid, p_reply text, p_status text DEFAULT 'in_progress'::text` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_review_member_report` | `p_report_id uuid, p_status text, p_review_note text DEFAULT NULL::text` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_review_risk_flag` | `p_flag_id uuid, p_decision text, p_review_note text DEFAULT NULL::text` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_review_verification_request` | `p_request_id uuid, p_decision text, p_review_note text DEFAULT NULL::text` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_revoke_staff_permissions` | `p_user_id uuid` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_set_global_settings` | `p_settings jsonb` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.admin_set_staff_permissions` | `p_user_id uuid, p_role text, p_permissions text[]` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.amora_current_membership_plan` | `(none)` | `text` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.amora_list_owned_storage_objects` | `p_user_id uuid` | `TABLE(bucket_id text, name text)` | yes | `search_path=pg_catalog, storage, public` | `postgres=X/postgres,service_role=X/postgres` |
| `public.cancel_amora_event` | `p_event_id uuid` | `void` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.cancel_amora_group_date` | `p_group_date_id uuid` | `void` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.capture_amora_report_risk_signal` | `(none)` | `trigger` | yes | `search_path=""` | `postgres=X/postgres` |
| `public.capture_amora_staff_permission_change` | `(none)` | `trigger` | yes | `search_path=""` | `postgres=X/postgres` |
| `public.capture_amora_support_admin_activity` | `(none)` | `trigger` | yes | `search_path=""` | `postgres=X/postgres` |
| `public.create_amora_community` | `p_name text, p_topic text, p_description text` | `uuid` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.create_amora_community_post` | `p_community_id uuid, p_body text` | `uuid` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.create_amora_event` | `p_title text, p_category text, p_venue text, p_starts_at timestamp with time zone, p_description text, p_capacity integer DEFAULT NULL::integer` | `uuid` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.create_amora_group_date` | `p_title text, p_venue text, p_starts_at timestamp with time zone, p_description text, p_invitee_ids uuid[]` | `uuid` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.create_amora_music_share` | `p_title text, p_artist text, p_music_url text DEFAULT NULL::text, p_note text DEFAULT NULL::text` | `uuid` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.delete_amora_music_share` | `p_share_id uuid` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.finish_amora_speed_date` | `p_session_id uuid` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_astrology_compatibility` | `p_user_ids uuid[]` | `TABLE(user_id uuid, zodiac_sign text, is_compatible boolean)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_boosted_profile_ids` | `(none)` | `TABLE(user_id uuid)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_community_member_counts` | `p_community_ids uuid[]` | `TABLE(community_id uuid, member_count bigint)` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_entitlement_status` | `(none)` | `jsonb` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_event_rsvp_counts` | `p_event_ids uuid[]` | `TABLE(event_id uuid, going_count bigint)` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_group_date_roster` | `p_group_date_id uuid` | `TABLE(user_id uuid, display_name text, username text, avatar_url text, status text)` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_likes_received` | `(none)` | `TABLE(id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamp with time zone)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_likes_received_priority` | `(none)` | `TABLE(id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, is_priority boolean, liked_at timestamp with time zone)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_nearby` | `p_radius_km integer DEFAULT 50` | `TABLE(id uuid, display_name text, username text, avatar_url text, country text, distance_km integer)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_recommendations` | `(none)` | `TABLE(id uuid, username text, display_name text, bio text, avatar_url text, country text, is_verified boolean, compatibility_score integer, shared_interests text[], match_reasons text[], is_daily_pick boolean, gender text, age integer)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_speed_date_status` | `(none)` | `jsonb` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_staff_access` | `(none)` | `text[]` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.get_amora_visible_profile_skin_selections` | `p_user_ids uuid[]` | `TABLE(user_id uuid, skin_id text)` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.is_amora_admin` | `(none)` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.is_amora_app_available` | `(none)` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres` |
| `public.is_amora_feature_enabled` | `p_feature text` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres` |
| `public.is_amora_staff_scope` | `p_scope text` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.is_amora_username_available` | `p_username text` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,anon=X/postgres,authenticated=X/postgres` |
| `public.join_amora_community` | `p_community_id uuid` | `void` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.join_amora_speed_date_queue` | `(none)` | `jsonb` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.leave_amora_community` | `p_community_id uuid` | `void` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.leave_amora_event` | `p_event_id uuid` | `void` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.leave_amora_speed_date` | `(none)` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.mark_amora_conversation_read` | `p_conversation_id uuid` | `integer` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.protect_profile_verified_flag` | `(none)` | `trigger` | yes | `search_path=""` | `postgres=X/postgres` |
| `public.remove_match_after_block` | `(none)` | `trigger` | yes | `search_path=""` | `postgres=X/postgres` |
| `public.respond_amora_group_date` | `p_group_date_id uuid, p_response text` | `void` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.respond_amora_speed_date` | `p_session_id uuid, p_like boolean` | `jsonb` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.rsvp_amora_event` | `p_event_id uuid` | `void` | yes | `search_path=public, auth` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.save_amora_discovery_location` | `p_latitude double precision, p_longitude double precision, p_share_approximate boolean DEFAULT false` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.select_amora_profile_skin` | `p_skin_id text` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.send_amora_like` | `p_to_user_id uuid` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.send_amora_priority_like` | `p_to_user_id uuid` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.send_amora_super_like` | `p_to_user_id uuid` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.set_amora_nearby_sharing` | `p_share boolean` | `void` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.undo_last_amora_pass` | `(none)` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |
| `public.unmatch_amora_member` | `p_match_id uuid` | `boolean` | yes | `search_path=""` | `postgres=X/postgres,authenticated=X/postgres` |

## Release validation requirements

- Compare each candidate bundle's final function definition with this identity signature and default argument list.
- Verify trigger-only functions remain non-callable through API roles.
- Verify admin RPCs enforce owner/admin or scoped staff checks internally, not only in the UI.
- Verify member RPCs reject anonymous, blocked, incognito-hidden, feature-disabled and maintenance cases as applicable.
- Verify each function's final ACL is least privilege and all SECURITY DEFINER functions have a fixed safe search_path.
- Verify client argument names and returned JSON/table shapes against `app.js`, `messages-experience.js`, and the other client modules.
