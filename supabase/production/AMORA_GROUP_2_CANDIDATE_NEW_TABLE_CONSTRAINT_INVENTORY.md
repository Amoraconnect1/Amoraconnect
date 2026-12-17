# AmoraConnect — Candidate New-Table Constraint Inventory

**Prepared:** 2026-12-17  
**Scope:** Candidate table definitions from bundles 01–07, compared with the captured 18-table production baseline.  
**Status:** Static source inventory; not an executed schema or migration approval.

The seven bundles contain 32 unique new table definitions after deduplicating the repeated profile_super_likes declaration. This includes the 31 source-migration feature tables plus the additional amora_admin_content_moderation_audit table added by the later moderation extension. The amora_global_settings declaration is excluded because it collides with an existing production table and is a CREATE TABLE IF NOT EXISTS no-op there.

## public.amora_admin_activity_log (bundle 3)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `actor_id uuid not null references auth.users(id) on delete restrict`
- `action text not null check (action in ('reply','status_change'))`
- `ticket_id uuid not null references public.amora_support_tickets(id) on delete restrict`

**Explicit indexes:**

- `amora_admin_activity_log_created_idx`: (created_at desc) (bundle 3)
- `idx_amora_admin_activity_log_actor_id`: (actor_id) (bundle 7)
- `idx_amora_admin_activity_log_ticket_id`: (ticket_id) (bundle 7)

## public.amora_admin_content_moderation_audit (bundle 7)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `actor_id uuid not null references auth.users(id) on delete restrict`
- `content_type text not null check (content_type in ('moment','moment_comment'))`
- `new_status text not null check (new_status in ('approved','rejected'))`

**Explicit indexes:**

- `amora_admin_content_moderation_audit_actor_id_idx`: (actor_id) (bundle 7)
- `amora_admin_content_moderation_audit_created_idx`: (created_at desc) (bundle 7)

## public.amora_admin_staff_permission_audit (bundle 3)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `action text not null check(action in ('granted','updated','revoked'))`

**Explicit indexes:**

- `amora_staff_permission_audit_created_idx`: (created_at desc) (bundle 3)

## public.amora_admin_staff_permissions (bundle 3)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid primary key references auth.users(id) on delete cascade`
- `role text not null check(role in ('moderator','support','trust_safety'))`
- `granted_by uuid not null references auth.users(id) on delete restrict`
- `constraint amora_staff_permissions_allowed check ( permissions <@ array['support','moderation','verification','member_lookup','payments_view','health_view']::text[] )`

**Explicit indexes:**

- `idx_amora_admin_staff_permissions_granted_by`: (granted_by) (bundle 7)

## public.amora_admins (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid primary key references auth.users(id) on delete cascade`

## public.amora_communities (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `name text not null check (char_length(trim(name)) between 3 and 60)`
- `slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$')`
- `topic text not null check (topic in ('Music','Movies & Anime','Food & Cooking','Travel','Fitness & Wellness','Books & Learning','Gaming','Photography & Art','Faith & Values','Other'))`
- `description text not null check (char_length(trim(description)) between 10 and 300)`
- `created_by uuid references auth.users(id) on delete set null`

**Explicit indexes:**

- `amora_communities_topic_idx`: (topic, is_active) (bundle 2)
- `idx_amora_communities_created_by`: (created_by) (bundle 7)
- `amora_communities_moderation_created_idx`: (moderation_status, created_at) (bundle 7)

## public.amora_community_members (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `community_id uuid not null references public.amora_communities(id) on delete cascade`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `primary key(community_id,user_id)`

**Explicit indexes:**

- `amora_community_members_user_idx`: (user_id) (bundle 2)

## public.amora_community_posts (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `community_id uuid not null references public.amora_communities(id) on delete cascade`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `body text not null check (char_length(trim(body)) between 1 and 1000)`

**Explicit indexes:**

- `amora_community_posts_feed_idx`: (community_id, created_at desc) (bundle 2)
- `idx_amora_community_posts_user_id`: (user_id) (bundle 7)
- `amora_community_posts_moderation_created_idx`: (moderation_status, created_at) (bundle 7)

## public.amora_event_rsvps (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `event_id uuid not null references public.amora_events(id) on delete cascade`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `status text not null default 'going' check (status in ('going','interested'))`
- `primary key(event_id,user_id)`

**Explicit indexes:**

- `amora_event_rsvps_user_idx`: (user_id, created_at desc) (bundle 2)
- `amora_event_rsvps_event_status_idx`: (event_id, status) (bundle 2)

## public.amora_events (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `host_user_id uuid not null references auth.users(id) on delete cascade`
- `title text not null check (char_length(trim(title)) between 3 and 80)`
- `category text not null check (category in ( 'Social & Coffee','Food & Dining','Outdoor & Adventure','Sports & Fitness', 'Music & Entertainment','Arts & Culture','Learning & Networking','Other' ))`
- `venue text not null check (char_length(trim(venue)) between 3 and 180)`
- `description text not null check (char_length(trim(description)) between 5 and 600)`
- `capacity integer check (capacity is null or capacity between 2 and 200)`
- `status text not null default 'planned' check (status in ('planned','cancelled','completed'))`
- `constraint amora_event_start_after_creation check (starts_at > created_at)`

**Explicit indexes:**

- `amora_events_upcoming_idx`: (status, starts_at) (bundle 2)
- `amora_events_host_idx`: (host_user_id, starts_at desc) (bundle 2)
- `amora_events_moderation_created_idx`: (moderation_status, created_at) (bundle 7)

## public.amora_group_date_members (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `group_date_id uuid not null references public.amora_group_dates(id) on delete cascade`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `status text not null default 'invited' check (status in ('invited','accepted','declined'))`
- `primary key (group_date_id,user_id)`

**Explicit indexes:**

- `amora_group_date_members_user_idx`: (user_id, created_at desc) (bundle 2)

## public.amora_group_dates (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `host_user_id uuid not null references auth.users(id) on delete cascade`
- `title text not null check (char_length(trim(title)) between 2 and 80)`
- `venue text not null check (char_length(trim(venue)) between 2 and 160)`
- `description text not null default '' check (char_length(description) <= 500)`
- `status text not null default 'planned' check (status in ('planned','cancelled'))`
- `constraint group_date_future check (starts_at > created_at)`

**Explicit indexes:**

- `amora_group_dates_start_idx`: (starts_at) (bundle 2)
- `idx_amora_group_dates_host_user_id`: (host_user_id) (bundle 7)

## public.amora_music_shares (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `title text not null check(char_length(trim(title)) between 1 and 100)`
- `artist text not null check(char_length(trim(artist)) between 1 and 100)`
- `music_url text check(music_url is null or (char_length(music_url)<=500 and music_url like 'https://%'))`
- `note text check(note is null or char_length(note)<=240)`

**Explicit indexes:**

- `amora_music_shares_recent_idx`: (created_at desc) (bundle 2)
- `idx_amora_music_shares_user_id`: (user_id) (bundle 7)
- `amora_music_shares_moderation_created_idx`: (moderation_status, created_at) (bundle 7)

## public.amora_profile_boosts (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `constraint amora_profile_boosts_duration check (ends_at > starts_at and ends_at <= starts_at + interval '31 minutes')`

**Explicit indexes:**

- `amora_profile_boosts_active_idx`: (ends_at desc, user_id) (bundle 2)
- `idx_amora_profile_boosts_user_id`: (user_id) (bundle 7)

## public.amora_push_subscriptions (bundle 3)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `constraint amora_push_endpoint_length check (length(endpoint) between 20 and 2048)`
- `constraint amora_push_p256dh_length check (length(p256dh) between 20 and 256)`
- `constraint amora_push_auth_key_length check (length(auth_key) between 8 and 256)`
- `constraint amora_push_user_agent_length check (user_agent is null or length(user_agent) <= 512)`

**Explicit indexes:**

- `amora_push_subscriptions_user_id_idx`: (user_id) (bundle 3)

## public.amora_risk_flags (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `member_id uuid not null references auth.users(id) on delete cascade`
- `signal_code text not null check (signal_code in ('underage_report','multiple_independent_reports'))`
- `severity text not null check (severity in ('medium','high'))`
- `report_count integer not null default 1 check (report_count > 0)`
- `status text not null default 'open' check (status in ('open','reviewed','action_required'))`
- `reviewer_id uuid references auth.users(id) on delete set null`

**Explicit indexes:**

- `amora_one_open_risk_signal_per_member`: UNIQUE (member_id, signal_code) WHERE status = 'open' (bundle 1)
- `amora_risk_flags_open_recent`: (status, created_at desc) (bundle 1)
- `idx_amora_risk_flags_reviewer_id`: (reviewer_id) (bundle 7)
- `amora_risk_flags_member_id_idx`: (member_id) (bundle 7)

## public.amora_speed_date_queue (bundle 6)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid primary key references auth.users(id) on delete cascade`

**Explicit indexes:**

- `amora_speed_date_queue_expiry_idx`: (expires_at, joined_at) (bundle 6)

## public.amora_speed_date_sessions (bundle 6)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `participant_a uuid not null references auth.users(id) on delete cascade`
- `participant_b uuid not null references auth.users(id) on delete cascade`
- `status text not null default 'active' check (status in ('active','awaiting_decision','matched','passed','expired','cancelled'))`
- `match_id uuid references public.matches(id) on delete set null`
- `constraint amora_speed_date_distinct_members check (participant_a <> participant_b)`

**Explicit indexes:**

- `amora_speed_date_sessions_a_idx`: (participant_a, created_at desc) (bundle 6)
- `amora_speed_date_sessions_b_idx`: (participant_b, created_at desc) (bundle 6)
- `idx_amora_speed_date_sessions_match_id`: (match_id) (bundle 7)

## public.amora_support_ticket_audit (bundle 3)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `ticket_id uuid not null references public.amora_support_tickets(id) on delete cascade`
- `actor_id uuid not null references auth.users(id) on delete restrict`
- `action text not null check (action in ('reply','status_change'))`

**Explicit indexes:**

- `idx_amora_support_ticket_audit_actor_id`: (actor_id) (bundle 7)
- `idx_amora_support_ticket_audit_ticket_id`: (ticket_id) (bundle 7)

## public.amora_support_tickets (bundle 3)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `category text not null check (category in ('technical','account','membership','payment','privacy','other'))`
- `subject text not null check (length(trim(subject)) between 4 and 100)`
- `message text not null check (length(trim(message)) between 15 and 3000)`
- `status text not null default 'open' check (status in ('open','in_progress','resolved','closed'))`
- `constraint amora_support_reply_length check (staff_reply is null or length(staff_reply) <= 3000)`

**Explicit indexes:**

- `amora_support_tickets_user_created_idx`: (user_id, created_at desc) (bundle 3)
- `amora_support_tickets_status_created_idx`: (status, created_at desc) (bundle 3)

## public.member_date_plans (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `status text not null default 'active' check(status in ('active','checked_in','closed'))`
- `constraint member_date_plan_future_checkin check(checkin_due_at > starts_at)`
- `constraint member_date_plan_venue_length check(char_length(venue) between 1 and 160)`
- `constraint member_date_plan_person_length check(person_name is null or char_length(person_name)<=80)`

**Explicit indexes:**

- `member_date_plans_owner_recent_idx`: (user_id, created_at desc) (bundle 1)

## public.member_discovery_locations (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid primary key references auth.users(id) on delete cascade`
- `latitude double precision not null check (latitude between -90 and 90)`
- `longitude double precision not null check (longitude between -180 and 180)`

## public.member_entitlement_usage (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid not null references auth.users(id) on delete cascade`
- `action text not null check (action in ('undo_pass'))`
- `used_count integer not null default 0 check (used_count >= 0)`
- `primary key (user_id, action, period_start)`

## public.member_match_profiles (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid primary key references auth.users(id) on delete cascade`
- `relationship_intention text check (relationship_intention in ('serious','casual','both'))`
- `gender text check (gender in ('male','female','nonbinary'))`
- `constraint member_match_intentions_valid check (preferred_intentions <@ array['serious','casual']::text[])`
- `constraint member_match_interests_limit check (cardinality(interests) <= 12)`
- `constraint member_match_lifestyle_limit check (cardinality(lifestyle_tags) <= 8)`
- `constraint member_match_answers_object check (jsonb_typeof(personality_answers) = 'object')`
- `constraint member_match_gender_preferences_valid check (preferred_genders <@ array['male','female','nonbinary']::text[])`
- `constraint member_match_birthdate_adult check (birth_date is null or birth_date <= current_date - interval '18 years')`

## public.member_message_preferences (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid primary key references auth.users(id) on delete cascade`

## public.member_notification_preferences (bundle 2)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid primary key references auth.users(id) on delete cascade`

## public.member_profile_gallery (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `position integer not null default 0 check(position between 0 and 5)`

**Explicit indexes:**

- `member_profile_gallery_user_position_idx`: (user_id, position, created_at) (bundle 1)

## public.member_profile_public_details (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid primary key references auth.users(id) on delete cascade`
- `constraint member_public_languages_limit check(cardinality(languages)<=10)`
- `constraint member_public_prompt_one_answer_limit check(char_length(prompt_one_answer)<=180)`
- `constraint member_public_prompt_two_answer_limit check(char_length(prompt_two_answer)<=180)`

## public.member_safety_settings (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `user_id uuid primary key references auth.users(id) on delete cascade`
- `constraint emergency_contact_name_length check(char_length(emergency_contact_name) between 1 and 80)`
- `constraint emergency_contact_phone_e164 check(emergency_contact_phone ~ '^\+[1-9][0-9]{7,14}$')`

## public.message_reactions (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `message_id uuid not null references public.messages(id) on delete cascade`
- `user_id uuid not null references auth.users(id) on delete cascade`
- `emoji text not null check (emoji in ('❤️','😂','👍','😍'))`
- `constraint message_reactions_once unique(message_id,user_id,emoji)`

**Explicit indexes:**

- `idx_message_reactions_user_id`: (user_id) (bundle 7)

## public.profile_super_likes (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `from_user_id uuid not null references auth.users(id) on delete cascade`
- `to_user_id uuid not null references auth.users(id) on delete cascade`
- `constraint profile_super_likes_not_self check (from_user_id <> to_user_id)`
- `constraint profile_super_likes_once unique (from_user_id,to_user_id)`

**Explicit indexes:**

- `profile_super_likes_from_created_idx`: (from_user_id, created_at desc) (bundle 2)
- `idx_profile_super_likes_to_user_id`: (to_user_id) (bundle 7)

## public.verification_requests (bundle 1)

**Primary/unique/check/foreign-key clauses:**

- `id uuid primary key default gen_random_uuid()`
- `user_id uuid not null unique references auth.users(id) on delete cascade`
- `status text not null default 'pending' check (status in ('pending','approved','rejected'))`
- `reviewer_id uuid references auth.users(id) on delete set null`
- `constraint verification_review_consistency check ( (status = 'pending' and reviewed_at is null and reviewer_id is null) or (status in ('approved','rejected') and reviewed_at is not null and reviewer_id is not null) )`

**Explicit indexes:**

- `idx_verification_requests_reviewer_id`: (reviewer_id) (bundle 7)

## Duplicate and collision findings

- profile_super_likes is declared in bundles 01 and 02. The two declarations now match exactly, including the canonical constraint names profile_super_likes_not_self and profile_super_likes_once.
- amora_global_settings is the only CREATE TABLE IF NOT EXISTS collision with an existing production table; production's eight-key CHECK and updated_by ON DELETE SET NULL remain authoritative.
- All 59 explicit candidate index signatures are documented in AMORA_GROUP_2_INDEX_RECONCILIATION.md; no duplicate signatures remain.

## Review limitations

This is a static parser-derived inventory. Complex inline expression semantics, partial-index behavior, trigger ordering, effective grants/RLS, generated constraints and PostgreSQL catalog normalization still require the final disposable baseline rehearsal in Group 12.
