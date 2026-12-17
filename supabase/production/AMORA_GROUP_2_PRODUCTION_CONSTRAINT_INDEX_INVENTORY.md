# AmoraConnect — Production Constraint and Index Inventory

**Snapshot:** 2026-12-16  
**Scope:** All 18 captured public base tables in the read-only production catalog snapshot.  
**Status:** Baseline inventory only; it does not imply candidate migration approval.

This inventory records exact captured columns, nullability, primary/unique/check/foreign-key constraints, and indexes. Candidate changes are tracked separately in `AMORA_GROUP_2_SHARED_TABLE_RECONCILIATION.md` and the auxiliary dependency map.

## public.amora_global_settings

**Columns:** `setting_key` NOT NULL (text), `setting_value` NOT NULL (boolean), `updated_by` (uuid), `updated_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `amora_global_settings_pkey`: PRIMARY KEY (setting_key)

**Check constraints:**
- `amora_global_settings_setting_key_check`: CHECK (setting_key = ANY (ARRAY['discover_enabled'::text, 'moments_enabled'::text, 'communities_enabled'::text, 'group_dates_enabled'::text, 'events_enabled'::text, 'music_enabled'::text, 'premium_memberships_enabled'::text, 'maintenance_mode'::text]))

**Foreign keys:**
- `amora_global_settings_updated_by_fkey`: FOREIGN KEY (updated_by) REFERENCES auth.users(id) ON DELETE SET NULL

**Indexes:**
- `amora_global_settings_pkey`: CREATE UNIQUE INDEX amora_global_settings_pkey ON public.amora_global_settings USING btree (setting_key)

## public.conversations

**Columns:** `id` NOT NULL (uuid), `match_id` NOT NULL (uuid), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `conversations_pkey`: PRIMARY KEY (id)

**Unique constraints:**
- `conversations_match_id_key`: UNIQUE (match_id)

**Foreign keys:**
- `conversations_match_id_fkey`: FOREIGN KEY (match_id) REFERENCES matches(id) ON DELETE CASCADE

**Indexes:**
- `conversations_match_id_key`: CREATE UNIQUE INDEX conversations_match_id_key ON public.conversations USING btree (match_id)
- `conversations_pkey`: CREATE UNIQUE INDEX conversations_pkey ON public.conversations USING btree (id)

## public.matches

**Columns:** `id` NOT NULL (uuid), `user_a` NOT NULL (uuid), `user_b` NOT NULL (uuid), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `matches_pkey`: PRIMARY KEY (id)

**Unique constraints:**
- `matches_one_pair`: UNIQUE (user_a, user_b)

**Check constraints:**
- `matches_distinct_users`: CHECK (user_a < user_b)

**Foreign keys:**
- `matches_user_a_fkey`: FOREIGN KEY (user_a) REFERENCES auth.users(id) ON DELETE CASCADE
- `matches_user_b_fkey`: FOREIGN KEY (user_b) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `matches_one_pair`: CREATE UNIQUE INDEX matches_one_pair ON public.matches USING btree (user_a, user_b)
- `matches_pkey`: CREATE UNIQUE INDEX matches_pkey ON public.matches USING btree (id)
- `matches_user_b_idx`: CREATE INDEX matches_user_b_idx ON public.matches USING btree (user_b)

## public.member_reports

**Columns:** `id` NOT NULL (uuid), `reporter_id` NOT NULL (uuid), `reported_user_id` NOT NULL (uuid), `reason` NOT NULL (text), `details` NOT NULL (text), `status` NOT NULL (text), `created_at` NOT NULL (timestamp with time zone), `reviewed_at` (timestamp with time zone)

**Primary key:**
- `member_reports_pkey`: PRIMARY KEY (id)

**Check constraints:**
- `member_reports_details_check`: CHECK (char_length(details) <= 1000)
- `member_reports_not_self`: CHECK (reporter_id <> reported_user_id)
- `member_reports_reason_check`: CHECK (reason = ANY (ARRAY['fake_profile'::text, 'harassment'::text, 'inappropriate_content'::text, 'spam'::text, 'underage'::text, 'scam'::text, 'other'::text]))
- `member_reports_status_check`: CHECK (status = ANY (ARRAY['pending'::text, 'reviewing'::text, 'resolved'::text, 'dismissed'::text]))

**Foreign keys:**
- `member_reports_reported_user_id_fkey`: FOREIGN KEY (reported_user_id) REFERENCES auth.users(id) ON DELETE CASCADE
- `member_reports_reporter_id_fkey`: FOREIGN KEY (reporter_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `member_reports_pkey`: CREATE UNIQUE INDEX member_reports_pkey ON public.member_reports USING btree (id)
- `member_reports_reported_user_idx`: CREATE INDEX member_reports_reported_user_idx ON public.member_reports USING btree (reported_user_id)
- `member_reports_status_created_idx`: CREATE INDEX member_reports_status_created_idx ON public.member_reports USING btree (status, created_at DESC)

## public.membership_payments

**Columns:** `id` NOT NULL (uuid), `user_id` NOT NULL (uuid), `subscription_id` (uuid), `plan` NOT NULL (text), `amount_kes` NOT NULL (integer), `currency` NOT NULL (text), `provider` NOT NULL (text), `reference` NOT NULL (text), `status` NOT NULL (text), `paid_at` (timestamp with time zone), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `membership_payments_pkey`: PRIMARY KEY (id)

**Unique constraints:**
- `membership_payments_reference_key`: UNIQUE (reference)

**Check constraints:**
- `membership_payments_amount_kes_check`: CHECK (amount_kes = ANY (ARRAY[299, 499, 799]))
- `membership_payments_currency_check`: CHECK (currency = 'KES'::text)
- `membership_payments_plan_check`: CHECK (plan = ANY (ARRAY['plus'::text, 'vip'::text, 'premium'::text]))
- `membership_payments_provider_check`: CHECK (provider = 'paystack'::text)
- `membership_payments_status_check`: CHECK (status = ANY (ARRAY['pending'::text, 'successful'::text, 'failed'::text, 'refunded'::text]))

**Foreign keys:**
- `membership_payments_subscription_id_fkey`: FOREIGN KEY (subscription_id) REFERENCES membership_subscriptions(id) ON DELETE SET NULL
- `membership_payments_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `membership_payments_pkey`: CREATE UNIQUE INDEX membership_payments_pkey ON public.membership_payments USING btree (id)
- `membership_payments_reference_key`: CREATE UNIQUE INDEX membership_payments_reference_key ON public.membership_payments USING btree (reference)
- `membership_payments_subscription_id_idx`: CREATE INDEX membership_payments_subscription_id_idx ON public.membership_payments USING btree (subscription_id)
- `membership_payments_user_created_idx`: CREATE INDEX membership_payments_user_created_idx ON public.membership_payments USING btree (user_id, created_at DESC)

## public.membership_subscriptions

**Columns:** `id` NOT NULL (uuid), `user_id` NOT NULL (uuid), `plan` NOT NULL (text), `status` NOT NULL (text), `current_period_start` (timestamp with time zone), `current_period_end` (timestamp with time zone), `created_at` NOT NULL (timestamp with time zone), `updated_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `membership_subscriptions_pkey`: PRIMARY KEY (id)

**Check constraints:**
- `membership_subscriptions_plan_check`: CHECK (plan = ANY (ARRAY['plus'::text, 'vip'::text, 'premium'::text]))
- `membership_subscriptions_status_check`: CHECK (status = ANY (ARRAY['pending'::text, 'active'::text, 'expired'::text, 'cancelled'::text]))

**Foreign keys:**
- `membership_subscriptions_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `membership_subscriptions_pkey`: CREATE UNIQUE INDEX membership_subscriptions_pkey ON public.membership_subscriptions USING btree (id)
- `membership_subscriptions_user_status_idx`: CREATE INDEX membership_subscriptions_user_status_idx ON public.membership_subscriptions USING btree (user_id, status, current_period_end DESC)

## public.messages

**Columns:** `id` NOT NULL (uuid), `conversation_id` NOT NULL (uuid), `sender_id` NOT NULL (uuid), `body` NOT NULL (text), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `messages_pkey`: PRIMARY KEY (id)

**Check constraints:**
- `messages_body_check`: CHECK (char_length(btrim(body)) >= 1 AND char_length(btrim(body)) <= 5000)

**Foreign keys:**
- `messages_conversation_id_fkey`: FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE
- `messages_sender_id_fkey`: FOREIGN KEY (sender_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `messages_conversation_created_idx`: CREATE INDEX messages_conversation_created_idx ON public.messages USING btree (conversation_id, created_at)
- `messages_pkey`: CREATE UNIQUE INDEX messages_pkey ON public.messages USING btree (id)
- `messages_sender_id_idx`: CREATE INDEX messages_sender_id_idx ON public.messages USING btree (sender_id)

## public.moment_comments

**Columns:** `id` NOT NULL (uuid), `moment_id` NOT NULL (uuid), `user_id` NOT NULL (uuid), `content` NOT NULL (text), `moderation_status` NOT NULL (text), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `moment_comments_pkey`: PRIMARY KEY (id)

**Check constraints:**
- `moment_comments_content_check`: CHECK (char_length(btrim(content)) >= 1 AND char_length(btrim(content)) <= 500)
- `moment_comments_moderation_status_check`: CHECK (moderation_status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text]))

**Foreign keys:**
- `moment_comments_moment_id_fkey`: FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE
- `moment_comments_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `moment_comments_moment_created_idx`: CREATE INDEX moment_comments_moment_created_idx ON public.moment_comments USING btree (moment_id, created_at DESC)
- `moment_comments_pkey`: CREATE UNIQUE INDEX moment_comments_pkey ON public.moment_comments USING btree (id)
- `moment_comments_user_id_idx`: CREATE INDEX moment_comments_user_id_idx ON public.moment_comments USING btree (user_id)

## public.moment_likes

**Columns:** `moment_id` NOT NULL (uuid), `user_id` NOT NULL (uuid), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `moment_likes_pkey`: PRIMARY KEY (moment_id, user_id)

**Foreign keys:**
- `moment_likes_moment_id_fkey`: FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE
- `moment_likes_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `moment_likes_pkey`: CREATE UNIQUE INDEX moment_likes_pkey ON public.moment_likes USING btree (moment_id, user_id)
- `moment_likes_user_id_idx`: CREATE INDEX moment_likes_user_id_idx ON public.moment_likes USING btree (user_id)

## public.moments

**Columns:** `id` NOT NULL (uuid), `user_id` NOT NULL (uuid), `media_path` NOT NULL (text), `media_type` NOT NULL (text), `caption` NOT NULL (text), `moderation_status` NOT NULL (text), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `moments_pkey`: PRIMARY KEY (id)

**Check constraints:**
- `moments_caption_check`: CHECK (char_length(caption) <= 500)
- `moments_media_type_check`: CHECK (media_type = ANY (ARRAY['image'::text, 'video'::text]))
- `moments_moderation_status_check`: CHECK (moderation_status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text]))

**Foreign keys:**
- `moments_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `moments_pkey`: CREATE UNIQUE INDEX moments_pkey ON public.moments USING btree (id)
- `moments_user_id_idx`: CREATE INDEX moments_user_id_idx ON public.moments USING btree (user_id)

## public.notifications

**Columns:** `id` NOT NULL (uuid), `user_id` NOT NULL (uuid), `type` NOT NULL (text), `title` NOT NULL (text), `body` NOT NULL (text), `match_id` NOT NULL (uuid), `created_at` NOT NULL (timestamp with time zone), `read_at` (timestamp with time zone)

**Primary key:**
- `notifications_pkey`: PRIMARY KEY (id)

**Unique constraints:**
- `notifications_one_match_notice`: UNIQUE (user_id, match_id, type)

**Check constraints:**
- `notifications_type_check`: CHECK (type = 'new_match'::text)

**Foreign keys:**
- `notifications_match_id_fkey`: FOREIGN KEY (match_id) REFERENCES matches(id) ON DELETE CASCADE
- `notifications_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `notifications_match_id_idx`: CREATE INDEX notifications_match_id_idx ON public.notifications USING btree (match_id)
- `notifications_one_match_notice`: CREATE UNIQUE INDEX notifications_one_match_notice ON public.notifications USING btree (user_id, match_id, type)
- `notifications_pkey`: CREATE UNIQUE INDEX notifications_pkey ON public.notifications USING btree (id)
- `notifications_user_created_idx`: CREATE INDEX notifications_user_created_idx ON public.notifications USING btree (user_id, created_at DESC)

## public.private_user_details

**Columns:** `user_id` NOT NULL (uuid), `date_of_birth` NOT NULL (date), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `private_user_details_pkey`: PRIMARY KEY (user_id)

**Check constraints:**
- `private_user_details_adult_check`: CHECK (date_of_birth <= (CURRENT_DATE - '18 years'::interval)::date)

**Foreign keys:**
- `private_user_details_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `private_user_details_pkey`: CREATE UNIQUE INDEX private_user_details_pkey ON public.private_user_details USING btree (user_id)

## public.profile_likes

**Columns:** `id` NOT NULL (uuid), `from_user_id` NOT NULL (uuid), `to_user_id` NOT NULL (uuid), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `profile_likes_pkey`: PRIMARY KEY (id)

**Unique constraints:**
- `profile_likes_one_per_pair`: UNIQUE (from_user_id, to_user_id)

**Check constraints:**
- `profile_likes_not_self`: CHECK (from_user_id <> to_user_id)

**Foreign keys:**
- `profile_likes_from_user_id_fkey`: FOREIGN KEY (from_user_id) REFERENCES auth.users(id) ON DELETE CASCADE
- `profile_likes_to_user_id_fkey`: FOREIGN KEY (to_user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `profile_likes_one_per_pair`: CREATE UNIQUE INDEX profile_likes_one_per_pair ON public.profile_likes USING btree (from_user_id, to_user_id)
- `profile_likes_pkey`: CREATE UNIQUE INDEX profile_likes_pkey ON public.profile_likes USING btree (id)
- `profile_likes_to_user_id_idx`: CREATE INDEX profile_likes_to_user_id_idx ON public.profile_likes USING btree (to_user_id)

## public.profile_passes

**Columns:** `id` NOT NULL (uuid), `from_user_id` NOT NULL (uuid), `to_user_id` NOT NULL (uuid), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `profile_passes_pkey`: PRIMARY KEY (id)

**Unique constraints:**
- `profile_passes_one_per_pair`: UNIQUE (from_user_id, to_user_id)

**Check constraints:**
- `profile_passes_not_self`: CHECK (from_user_id <> to_user_id)

**Foreign keys:**
- `profile_passes_from_user_id_fkey`: FOREIGN KEY (from_user_id) REFERENCES auth.users(id) ON DELETE CASCADE
- `profile_passes_to_user_id_fkey`: FOREIGN KEY (to_user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `profile_passes_one_per_pair`: CREATE UNIQUE INDEX profile_passes_one_per_pair ON public.profile_passes USING btree (from_user_id, to_user_id)
- `profile_passes_pkey`: CREATE UNIQUE INDEX profile_passes_pkey ON public.profile_passes USING btree (id)
- `profile_passes_to_user_id_idx`: CREATE INDEX profile_passes_to_user_id_idx ON public.profile_passes USING btree (to_user_id)

## public.profile_skin_purchases

**Columns:** `id` NOT NULL (uuid), `user_id` NOT NULL (uuid), `skin_id` NOT NULL (text), `amount_kes` NOT NULL (integer), `currency` NOT NULL (text), `provider` NOT NULL (text), `reference` NOT NULL (text), `status` NOT NULL (text), `paid_at` (timestamp with time zone), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `profile_skin_purchases_pkey`: PRIMARY KEY (id)

**Unique constraints:**
- `profile_skin_purchases_reference_key`: UNIQUE (reference)
- `profile_skin_purchases_user_id_skin_id_key`: UNIQUE (user_id, skin_id)

**Check constraints:**
- `profile_skin_purchases_amount_kes_check`: CHECK (amount_kes = 70)
- `profile_skin_purchases_currency_check`: CHECK (currency = 'KES'::text)
- `profile_skin_purchases_provider_check`: CHECK (provider = 'paystack'::text)
- `profile_skin_purchases_skin_id_check`: CHECK (skin_id = 'obsidian-diamond'::text)
- `profile_skin_purchases_status_check`: CHECK (status = ANY (ARRAY['pending'::text, 'successful'::text, 'failed'::text]))

**Foreign keys:**
- `profile_skin_purchases_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `profile_skin_purchases_pkey`: CREATE UNIQUE INDEX profile_skin_purchases_pkey ON public.profile_skin_purchases USING btree (id)
- `profile_skin_purchases_reference_key`: CREATE UNIQUE INDEX profile_skin_purchases_reference_key ON public.profile_skin_purchases USING btree (reference)
- `profile_skin_purchases_user_id_skin_id_key`: CREATE UNIQUE INDEX profile_skin_purchases_user_id_skin_id_key ON public.profile_skin_purchases USING btree (user_id, skin_id)

## public.profile_skin_selections

**Columns:** `user_id` NOT NULL (uuid), `skin_id` NOT NULL (text), `updated_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `profile_skin_selections_pkey`: PRIMARY KEY (user_id)

**Check constraints:**
- `profile_skin_selections_skin_id_format`: CHECK (skin_id ~ '^[a-z0-9-]{2,60}$'::text)

**Foreign keys:**
- `profile_skin_selections_user_id_fkey`: FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `profile_skin_selections_pkey`: CREATE UNIQUE INDEX profile_skin_selections_pkey ON public.profile_skin_selections USING btree (user_id)

## public.profiles

**Columns:** `id` NOT NULL (uuid), `username` NOT NULL (text), `display_name` NOT NULL (text), `bio` NOT NULL (text), `avatar_url` (text), `country` (text), `visibility` NOT NULL (text), `is_discoverable` NOT NULL (boolean), `created_at` NOT NULL (timestamp with time zone), `updated_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `profiles_pkey`: PRIMARY KEY (id)

**Check constraints:**
- `profiles_bio_length`: CHECK (char_length(bio) <= 300)
- `profiles_display_name_length`: CHECK (char_length(display_name) >= 1 AND char_length(display_name) <= 40)
- `profiles_username_format`: CHECK (username ~ '^[a-z0-9_]{3,20}$'::text)
- `profiles_visibility_check`: CHECK (visibility = ANY (ARRAY['public'::text, 'members'::text, 'private'::text]))

**Foreign keys:**
- `profiles_id_fkey`: FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `profiles_discovery_idx`: CREATE INDEX profiles_discovery_idx ON public.profiles USING btree (is_discoverable, visibility, created_at DESC)
- `profiles_pkey`: CREATE UNIQUE INDEX profiles_pkey ON public.profiles USING btree (id)
- `profiles_username_lower_unique`: CREATE UNIQUE INDEX profiles_username_lower_unique ON public.profiles USING btree (lower(username))

## public.user_blocks

**Columns:** `blocker_id` NOT NULL (uuid), `blocked_user_id` NOT NULL (uuid), `created_at` NOT NULL (timestamp with time zone)

**Primary key:**
- `user_blocks_pkey`: PRIMARY KEY (blocker_id, blocked_user_id)

**Check constraints:**
- `user_blocks_not_self`: CHECK (blocker_id <> blocked_user_id)

**Foreign keys:**
- `user_blocks_blocked_user_id_fkey`: FOREIGN KEY (blocked_user_id) REFERENCES auth.users(id) ON DELETE CASCADE
- `user_blocks_blocker_id_fkey`: FOREIGN KEY (blocker_id) REFERENCES auth.users(id) ON DELETE CASCADE

**Indexes:**
- `user_blocks_blocked_user_idx`: CREATE INDEX user_blocks_blocked_user_idx ON public.user_blocks USING btree (blocked_user_id)
- `user_blocks_pkey`: CREATE UNIQUE INDEX user_blocks_pkey ON public.user_blocks USING btree (blocker_id, blocked_user_id)

## Baseline notes

- The production snapshot includes 18 public application tables plus captured Storage catalog objects. This document inventories the 18 public tables only.
- The snapshot is read-only and contains no member rows, Auth identities, secrets or Storage object paths.
- Existing production FK delete actions and CHECK/UNIQUE definitions are preserved as baseline evidence; any change requires an explicit ADR and a production-specific migration.
- This inventory must be compared with the final ordered migration state in the disposable rehearsal during Group 12.
