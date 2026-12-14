-- DEV-ONLY schema snapshot for AmoraConnect. Copies schema and policies only; no member rows or auth users.
-- Do not apply this snapshot to production. Use the ordered migrations in supabase/migrations for production changes.
create schema if not exists private;
grant usage on schema private to authenticated;


create table public."private_user_details" (
  "user_id" uuid not null,
  "date_of_birth" date not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."profiles" (
  "id" uuid not null,
  "username" text not null,
  "display_name" text not null,
  "bio" text default ''::text not null,
  "avatar_url" text,
  "country" text,
  "visibility" text default 'members'::text not null,
  "is_discoverable" boolean default true not null,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null
);

create table public."membership_subscriptions" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "plan" text not null,
  "status" text default 'pending'::text not null,
  "current_period_start" timestamp with time zone,
  "current_period_end" timestamp with time zone,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null
);

create table public."membership_payments" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "subscription_id" uuid,
  "plan" text not null,
  "amount_kes" integer not null,
  "currency" text default 'KES'::text not null,
  "provider" text default 'paystack'::text not null,
  "reference" text not null,
  "status" text default 'pending'::text not null,
  "paid_at" timestamp with time zone,
  "created_at" timestamp with time zone default now() not null
);

create table public."profile_skin_selections" (
  "user_id" uuid not null,
  "skin_id" text not null,
  "updated_at" timestamp with time zone default now() not null
);

create table public."moment_likes" (
  "moment_id" uuid not null,
  "user_id" uuid not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."moment_comments" (
  "id" uuid default gen_random_uuid() not null,
  "moment_id" uuid not null,
  "user_id" uuid not null,
  "content" text not null,
  "moderation_status" text default 'pending'::text not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."moments" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "media_path" text not null,
  "media_type" text not null,
  "caption" text default ''::text not null,
  "moderation_status" text default 'pending'::text not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."profile_likes" (
  "id" uuid default gen_random_uuid() not null,
  "from_user_id" uuid not null,
  "to_user_id" uuid not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."matches" (
  "id" uuid default gen_random_uuid() not null,
  "user_a" uuid not null,
  "user_b" uuid not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."notifications" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "type" text not null,
  "title" text not null,
  "body" text not null,
  "match_id" uuid not null,
  "created_at" timestamp with time zone default now() not null,
  "read_at" timestamp with time zone
);

create table public."conversations" (
  "id" uuid default gen_random_uuid() not null,
  "match_id" uuid not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."messages" (
  "id" uuid default gen_random_uuid() not null,
  "conversation_id" uuid not null,
  "sender_id" uuid not null,
  "body" text not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."member_reports" (
  "id" uuid default gen_random_uuid() not null,
  "reporter_id" uuid not null,
  "reported_user_id" uuid not null,
  "reason" text not null,
  "details" text default ''::text not null,
  "status" text default 'pending'::text not null,
  "created_at" timestamp with time zone default now() not null,
  "reviewed_at" timestamp with time zone
);

create table public."user_blocks" (
  "blocker_id" uuid not null,
  "blocked_user_id" uuid not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."profile_passes" (
  "id" uuid default gen_random_uuid() not null,
  "from_user_id" uuid not null,
  "to_user_id" uuid not null,
  "created_at" timestamp with time zone default now() not null
);

create table public."profile_skin_purchases" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "skin_id" text not null,
  "amount_kes" integer default 70 not null,
  "currency" text default 'KES'::text not null,
  "provider" text default 'paystack'::text not null,
  "reference" text not null,
  "status" text default 'pending'::text not null,
  "paid_at" timestamp with time zone,
  "created_at" timestamp with time zone default now() not null
);

alter table public."private_user_details" add constraint "private_user_details_adult_check" CHECK (date_of_birth <= (CURRENT_DATE - '18 years'::interval)::date);

alter table public."private_user_details" add constraint "private_user_details_pkey" PRIMARY KEY (user_id);

alter table public."private_user_details" add constraint "private_user_details_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profiles" add constraint "profiles_bio_length" CHECK (char_length(bio) <= 300);

alter table public."profiles" add constraint "profiles_display_name_length" CHECK (char_length(display_name) >= 1 AND char_length(display_name) <= 40);

alter table public."profiles" add constraint "profiles_id_fkey" FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profiles" add constraint "profiles_pkey" PRIMARY KEY (id);

alter table public."profiles" add constraint "profiles_username_format" CHECK (username ~ '^[a-z0-9_]{3,20}$'::text);

alter table public."profiles" add constraint "profiles_visibility_check" CHECK (visibility = ANY (ARRAY['public'::text, 'members'::text, 'private'::text]));

alter table public."membership_subscriptions" add constraint "membership_subscriptions_pkey" PRIMARY KEY (id);

alter table public."membership_subscriptions" add constraint "membership_subscriptions_plan_check" CHECK (plan = ANY (ARRAY['plus'::text, 'vip'::text, 'premium'::text]));

alter table public."membership_subscriptions" add constraint "membership_subscriptions_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'active'::text, 'expired'::text, 'cancelled'::text]));

alter table public."membership_subscriptions" add constraint "membership_subscriptions_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."membership_payments" add constraint "membership_payments_amount_kes_check" CHECK (amount_kes = ANY (ARRAY[299, 499, 799]));

alter table public."membership_payments" add constraint "membership_payments_currency_check" CHECK (currency = 'KES'::text);

alter table public."membership_payments" add constraint "membership_payments_pkey" PRIMARY KEY (id);

alter table public."membership_payments" add constraint "membership_payments_plan_check" CHECK (plan = ANY (ARRAY['plus'::text, 'vip'::text, 'premium'::text]));

alter table public."membership_payments" add constraint "membership_payments_provider_check" CHECK (provider = 'paystack'::text);

alter table public."membership_payments" add constraint "membership_payments_reference_key" UNIQUE (reference);

alter table public."membership_payments" add constraint "membership_payments_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'successful'::text, 'failed'::text, 'refunded'::text]));

alter table public."membership_payments" add constraint "membership_payments_subscription_id_fkey" FOREIGN KEY (subscription_id) REFERENCES membership_subscriptions(id) ON DELETE SET NULL;

alter table public."membership_payments" add constraint "membership_payments_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profile_skin_selections" add constraint "profile_skin_selections_pkey" PRIMARY KEY (user_id);

alter table public."profile_skin_selections" add constraint "profile_skin_selections_skin_id_format" CHECK (skin_id ~ '^[a-z0-9-]{2,60}$'::text);

alter table public."profile_skin_selections" add constraint "profile_skin_selections_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."moment_likes" add constraint "moment_likes_moment_id_fkey" FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE;

alter table public."moment_likes" add constraint "moment_likes_pkey" PRIMARY KEY (moment_id, user_id);

alter table public."moment_likes" add constraint "moment_likes_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."moment_comments" add constraint "moment_comments_content_check" CHECK (char_length(btrim(content)) >= 1 AND char_length(btrim(content)) <= 500);

alter table public."moment_comments" add constraint "moment_comments_moderation_status_check" CHECK (moderation_status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text]));

alter table public."moment_comments" add constraint "moment_comments_moment_id_fkey" FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE;

alter table public."moment_comments" add constraint "moment_comments_pkey" PRIMARY KEY (id);

alter table public."moment_comments" add constraint "moment_comments_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."moments" add constraint "moments_caption_check" CHECK (char_length(caption) <= 500);

alter table public."moments" add constraint "moments_media_type_check" CHECK (media_type = ANY (ARRAY['image'::text, 'video'::text]));

alter table public."moments" add constraint "moments_moderation_status_check" CHECK (moderation_status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text]));

alter table public."moments" add constraint "moments_pkey" PRIMARY KEY (id);

alter table public."moments" add constraint "moments_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profile_likes" add constraint "profile_likes_from_user_id_fkey" FOREIGN KEY (from_user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profile_likes" add constraint "profile_likes_not_self" CHECK (from_user_id <> to_user_id);

alter table public."profile_likes" add constraint "profile_likes_one_per_pair" UNIQUE (from_user_id, to_user_id);

alter table public."profile_likes" add constraint "profile_likes_pkey" PRIMARY KEY (id);

alter table public."profile_likes" add constraint "profile_likes_to_user_id_fkey" FOREIGN KEY (to_user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."matches" add constraint "matches_distinct_users" CHECK (user_a < user_b);

alter table public."matches" add constraint "matches_one_pair" UNIQUE (user_a, user_b);

alter table public."matches" add constraint "matches_pkey" PRIMARY KEY (id);

alter table public."matches" add constraint "matches_user_a_fkey" FOREIGN KEY (user_a) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."matches" add constraint "matches_user_b_fkey" FOREIGN KEY (user_b) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."notifications" add constraint "notifications_match_id_fkey" FOREIGN KEY (match_id) REFERENCES matches(id) ON DELETE CASCADE;

alter table public."notifications" add constraint "notifications_one_match_notice" UNIQUE (user_id, match_id, type);

alter table public."notifications" add constraint "notifications_pkey" PRIMARY KEY (id);

alter table public."notifications" add constraint "notifications_type_check" CHECK (type = 'new_match'::text);

alter table public."notifications" add constraint "notifications_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."conversations" add constraint "conversations_match_id_fkey" FOREIGN KEY (match_id) REFERENCES matches(id) ON DELETE CASCADE;

alter table public."conversations" add constraint "conversations_match_id_key" UNIQUE (match_id);

alter table public."conversations" add constraint "conversations_pkey" PRIMARY KEY (id);

alter table public."messages" add constraint "messages_body_check" CHECK (char_length(btrim(body)) >= 1 AND char_length(btrim(body)) <= 5000);

alter table public."messages" add constraint "messages_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE;

alter table public."messages" add constraint "messages_pkey" PRIMARY KEY (id);

alter table public."messages" add constraint "messages_sender_id_fkey" FOREIGN KEY (sender_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."member_reports" add constraint "member_reports_details_check" CHECK (char_length(details) <= 1000);

alter table public."member_reports" add constraint "member_reports_not_self" CHECK (reporter_id <> reported_user_id);

alter table public."member_reports" add constraint "member_reports_pkey" PRIMARY KEY (id);

alter table public."member_reports" add constraint "member_reports_reason_check" CHECK (reason = ANY (ARRAY['fake_profile'::text, 'harassment'::text, 'inappropriate_content'::text, 'spam'::text, 'underage'::text, 'scam'::text, 'other'::text]));

alter table public."member_reports" add constraint "member_reports_reported_user_id_fkey" FOREIGN KEY (reported_user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."member_reports" add constraint "member_reports_reporter_id_fkey" FOREIGN KEY (reporter_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."member_reports" add constraint "member_reports_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'reviewing'::text, 'resolved'::text, 'dismissed'::text]));

alter table public."user_blocks" add constraint "user_blocks_blocked_user_id_fkey" FOREIGN KEY (blocked_user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."user_blocks" add constraint "user_blocks_blocker_id_fkey" FOREIGN KEY (blocker_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."user_blocks" add constraint "user_blocks_not_self" CHECK (blocker_id <> blocked_user_id);

alter table public."user_blocks" add constraint "user_blocks_pkey" PRIMARY KEY (blocker_id, blocked_user_id);

alter table public."profile_passes" add constraint "profile_passes_from_user_id_fkey" FOREIGN KEY (from_user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profile_passes" add constraint "profile_passes_not_self" CHECK (from_user_id <> to_user_id);

alter table public."profile_passes" add constraint "profile_passes_one_per_pair" UNIQUE (from_user_id, to_user_id);

alter table public."profile_passes" add constraint "profile_passes_pkey" PRIMARY KEY (id);

alter table public."profile_passes" add constraint "profile_passes_to_user_id_fkey" FOREIGN KEY (to_user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profile_skin_purchases" add constraint "profile_skin_purchases_amount_kes_check" CHECK (amount_kes = 70);

alter table public."profile_skin_purchases" add constraint "profile_skin_purchases_currency_check" CHECK (currency = 'KES'::text);

alter table public."profile_skin_purchases" add constraint "profile_skin_purchases_pkey" PRIMARY KEY (id);

alter table public."profile_skin_purchases" add constraint "profile_skin_purchases_provider_check" CHECK (provider = 'paystack'::text);

alter table public."profile_skin_purchases" add constraint "profile_skin_purchases_reference_key" UNIQUE (reference);

alter table public."profile_skin_purchases" add constraint "profile_skin_purchases_skin_id_check" CHECK (skin_id = 'obsidian-diamond'::text);

alter table public."profile_skin_purchases" add constraint "profile_skin_purchases_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'successful'::text, 'failed'::text]));

alter table public."profile_skin_purchases" add constraint "profile_skin_purchases_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profile_skin_purchases" add constraint "profile_skin_purchases_user_id_skin_id_key" UNIQUE (user_id, skin_id);

CREATE UNIQUE INDEX profiles_username_lower_unique ON public.profiles USING btree (lower(username));

CREATE INDEX profiles_discovery_idx ON public.profiles USING btree (is_discoverable, visibility, created_at DESC);

CREATE INDEX membership_subscriptions_user_status_idx ON public.membership_subscriptions USING btree (user_id, status, current_period_end DESC);

CREATE INDEX membership_payments_user_created_idx ON public.membership_payments USING btree (user_id, created_at DESC);

CREATE INDEX moment_likes_user_id_idx ON public.moment_likes USING btree (user_id);

CREATE INDEX moment_comments_moment_created_idx ON public.moment_comments USING btree (moment_id, created_at DESC);

CREATE INDEX notifications_user_created_idx ON public.notifications USING btree (user_id, created_at DESC);

CREATE INDEX messages_conversation_created_idx ON public.messages USING btree (conversation_id, created_at);

CREATE INDEX matches_user_b_idx ON public.matches USING btree (user_b);

CREATE INDEX membership_payments_subscription_id_idx ON public.membership_payments USING btree (subscription_id);

CREATE INDEX messages_sender_id_idx ON public.messages USING btree (sender_id);

CREATE INDEX moment_comments_user_id_idx ON public.moment_comments USING btree (user_id);

CREATE INDEX moments_user_id_idx ON public.moments USING btree (user_id);

CREATE INDEX notifications_match_id_idx ON public.notifications USING btree (match_id);

CREATE INDEX profile_likes_to_user_id_idx ON public.profile_likes USING btree (to_user_id);

CREATE INDEX user_blocks_blocked_user_idx ON public.user_blocks USING btree (blocked_user_id);

CREATE INDEX profile_passes_to_user_id_idx ON public.profile_passes USING btree (to_user_id);

CREATE INDEX member_reports_status_created_idx ON public.member_reports USING btree (status, created_at DESC);

CREATE INDEX member_reports_reported_user_idx ON public.member_reports USING btree (reported_user_id);

CREATE OR REPLACE FUNCTION private.set_profile_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  new.updated_at := now();
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.handle_new_amora_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_username text;
  v_display_name text;
  v_dob date;
  v_dob_text text;
begin
  v_username := lower(btrim(coalesce(new.raw_user_meta_data ->> 'username', '')));
  v_display_name := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  v_dob_text := btrim(coalesce(new.raw_user_meta_data ->> 'date_of_birth', ''));

  if v_username !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'Choose a username of 3–20 characters using letters, numbers, or underscores.';
  end if;

  if char_length(v_display_name) < 1 or char_length(v_display_name) > 40 then
    raise exception 'Display name must be between 1 and 40 characters.';
  end if;

  if v_dob_text !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'Date of birth is required in YYYY-MM-DD format.';
  end if;

  begin
    v_dob := v_dob_text::date;
  exception when others then
    raise exception 'Enter a valid date of birth.';
  end;

  if v_dob > (current_date - interval '18 years')::date then
    raise exception 'Amora is for adults aged 18 and over.';
  end if;

  insert into public.profiles (id, username, display_name)
  values (new.id, v_username, v_display_name);

  insert into public.private_user_details (user_id, date_of_birth)
  values (new.id, v_dob);

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.create_match_after_profile_like()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  first_user uuid;
  second_user uuid;
begin
  if exists (
    select 1 from public.profile_likes reverse_like
    where reverse_like.from_user_id = new.to_user_id
      and reverse_like.to_user_id = new.from_user_id
  ) then
    if new.from_user_id < new.to_user_id then
      first_user := new.from_user_id;
      second_user := new.to_user_id;
    else
      first_user := new.to_user_id;
      second_user := new.from_user_id;
    end if;

    insert into public.matches (user_a, user_b)
    values (first_user, second_user)
    on conflict (user_a, user_b) do nothing;
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.create_match_notifications()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  insert into public.notifications (user_id, type, title, body, match_id)
  values
    (new.user_a, 'new_match', 'It’s a match!', 'You and another member liked each other. You can now start a conversation.', new.id),
    (new.user_b, 'new_match', 'It’s a match!', 'You and another member liked each other. You can now start a conversation.', new.id)
  on conflict (user_id, match_id, type) do nothing;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_profile_skin_membership()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  active_plan text;
  required_plan text;
  active_rank integer;
  required_rank integer;
begin
  select ms.plan
    into active_plan
  from public.membership_subscriptions as ms
  where ms.user_id = new.user_id
    and ms.status = 'active'
  order by ms.created_at desc
  limit 1;

  active_plan := coalesce(active_plan, 'free');

  required_plan := case
    when new.skin_id in (
      'classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal'
    ) then 'free'
    when new.skin_id in (
      'pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom'
    ) then 'plus'
    when new.skin_id in (
      'royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury'
    ) then 'vip'
    when new.skin_id in (
      'crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora'
    ) then 'premium'
    else null
  end;

  if required_plan is null then
    raise exception 'This profile skin is not available.';
  end if;

  active_rank := case active_plan
    when 'plus' then 2
    when 'vip' then 3
    when 'premium' then 4
    else 1
  end;

  required_rank := case required_plan
    when 'plus' then 2
    when 'vip' then 3
    when 'premium' then 4
    else 1
  end;

  if active_rank < required_rank then
    raise exception 'Your current membership does not include this skin.';
  end if;

  new.updated_at := now();
  return new;
end;
$function$;


-- Restrict block-status checks to pairs that include the signed-in caller.
create or replace function private.are_users_blocked(user_one uuid, user_two uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null
     or ((select auth.uid()) <> user_one and (select auth.uid()) <> user_two) then
    raise exception 'You may only check block status involving your own account.' using errcode = '42501';
  end if;
  return exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = user_one and b.blocked_user_id = user_two)
       or (b.blocker_id = user_two and b.blocked_user_id = user_one)
  );
end;
$$;
revoke all on function private.are_users_blocked(uuid,uuid) from public, anon;
grant execute on function private.are_users_blocked(uuid,uuid) to authenticated;

create or replace function public.are_users_blocked(user_one uuid, user_two uuid)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select private.are_users_blocked(user_one,user_two);
$$;
revoke all on function public.are_users_blocked(uuid,uuid) from public, anon;
grant execute on function public.are_users_blocked(uuid,uuid) to authenticated;


alter table public."private_user_details" enable row level security;

alter table public."profiles" enable row level security;

alter table public."membership_subscriptions" enable row level security;

alter table public."membership_payments" enable row level security;

alter table public."profile_skin_selections" enable row level security;

alter table public."moment_likes" enable row level security;

alter table public."moment_comments" enable row level security;

alter table public."moments" enable row level security;

alter table public."profile_likes" enable row level security;

alter table public."matches" enable row level security;

alter table public."notifications" enable row level security;

alter table public."conversations" enable row level security;

alter table public."messages" enable row level security;

alter table public."member_reports" enable row level security;

alter table public."user_blocks" enable row level security;

alter table public."profile_passes" enable row level security;

alter table public."profile_skin_purchases" enable row level security;

create policy "Users can view discoverable member profiles" on public."profiles" for select to "authenticated" using (((( SELECT auth.uid() AS uid) = id) OR ((is_discoverable = true) AND (visibility = ANY (ARRAY['public'::text, 'members'::text])))));

create policy "Users can update their own profile" on public."profiles" for update to "authenticated" using ((( SELECT auth.uid() AS uid) = id)) with check ((( SELECT auth.uid() AS uid) = id));

create policy "Users can view their own private details" on public."private_user_details" for select to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id));

create policy "Members can read their own subscriptions" on public."membership_subscriptions" for select to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id));

create policy "Members can read their own payments" on public."membership_payments" for select to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id));

create policy "Members can upload their own profile photos" on storage."objects" for insert to "authenticated" with check (((bucket_id = 'avatars'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));

create policy "Members can update their own profile photos" on storage."objects" for update to "authenticated" using (((bucket_id = 'avatars'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text))) with check (((bucket_id = 'avatars'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));

create policy "Members can select their own profile photo objects" on storage."objects" for select to "authenticated" using (((bucket_id = 'avatars'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));

create policy "Members can delete their own profile photos" on storage."objects" for delete to "authenticated" using (((bucket_id = 'avatars'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));

create policy "Members can read their own selected skin" on public."profile_skin_selections" for select to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id));

create policy "Signed-in members can upload their own moments" on storage."objects" for insert to "authenticated" with check (((bucket_id = 'moments'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));

create policy "Members can insert their own selected skin" on public."profile_skin_selections" for insert to "authenticated" with check ((( SELECT auth.uid() AS uid) = user_id));

create policy "Members can update their own selected skin" on public."profile_skin_selections" for update to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id)) with check ((( SELECT auth.uid() AS uid) = user_id));

create policy "Members can view approved moments or their own" on public."moments" for select to "authenticated" using (((( SELECT auth.uid() AS uid) = user_id) OR (moderation_status = 'approved'::text)));

create policy "Members can submit their own pending moments" on public."moments" for insert to "authenticated" with check (((( SELECT auth.uid() AS uid) = user_id) AND (moderation_status = 'pending'::text)));

create policy "Members can view likes on visible moments" on public."moment_likes" for select to "authenticated" using ((EXISTS ( SELECT 1
   FROM moments m
  WHERE (m.id = moment_likes.moment_id))));

create policy "Members can remove their own likes" on public."moment_likes" for delete to "authenticated" using ((user_id = ( SELECT auth.uid() AS uid)));

create policy "Members can delete their own comments" on public."moment_comments" for delete to "authenticated" using ((user_id = ( SELECT auth.uid() AS uid)));

create policy "Members can delete their own moments" on public."moments" for delete to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id));

create policy "Members can delete their own moments media" on storage."objects" for delete to "authenticated" using (((bucket_id = 'moments'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));

create policy "Members can view likes involving themselves" on public."profile_likes" for select to "authenticated" using (((( SELECT auth.uid() AS uid) = from_user_id) OR (( SELECT auth.uid() AS uid) = to_user_id)));

create policy "Members can like another profile once" on public."profile_likes" for insert to "authenticated" with check (((( SELECT auth.uid() AS uid) = from_user_id) AND (from_user_id <> to_user_id) AND (EXISTS ( SELECT 1
   FROM profiles p
  WHERE ((p.id = profile_likes.to_user_id) AND (p.is_discoverable = true) AND (p.visibility = ANY (ARRAY['public'::text, 'members'::text])))))));

create policy "Members can remove their own profile likes" on public."profile_likes" for delete to "authenticated" using ((( SELECT auth.uid() AS uid) = from_user_id));

create policy "Members can view their own matches" on public."matches" for select to "authenticated" using (((( SELECT auth.uid() AS uid) = user_a) OR (( SELECT auth.uid() AS uid) = user_b)));

create policy "Mutual likes can create a match" on public."matches" for insert to "authenticated" with check ((((( SELECT auth.uid() AS uid) = user_a) OR (( SELECT auth.uid() AS uid) = user_b)) AND (EXISTS ( SELECT 1
   FROM profile_likes l1
  WHERE ((l1.from_user_id = matches.user_a) AND (l1.to_user_id = matches.user_b)))) AND (EXISTS ( SELECT 1
   FROM profile_likes l2
  WHERE ((l2.from_user_id = matches.user_b) AND (l2.to_user_id = matches.user_a))))));

create policy "Users can read their own notifications" on public."notifications" for select to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id));

create policy "Users can mark their own notifications read" on public."notifications" for update to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id)) with check ((( SELECT auth.uid() AS uid) = user_id));

create policy "Matched members can view their conversations" on public."conversations" for select to "authenticated" using ((EXISTS ( SELECT 1
   FROM matches m
  WHERE ((m.id = conversations.match_id) AND ((( SELECT auth.uid() AS uid) = m.user_a) OR (( SELECT auth.uid() AS uid) = m.user_b))))));

create policy "Matched members can create their conversations" on public."conversations" for insert to "authenticated" with check ((EXISTS ( SELECT 1
   FROM matches m
  WHERE ((m.id = conversations.match_id) AND ((( SELECT auth.uid() AS uid) = m.user_a) OR (( SELECT auth.uid() AS uid) = m.user_b))))));

create policy "Members can like approved moments once" on public."moment_likes" for insert to "authenticated" with check (((user_id = ( SELECT auth.uid() AS uid)) AND (EXISTS ( SELECT 1
   FROM moments m
  WHERE ((m.id = moment_likes.moment_id) AND (m.moderation_status = 'approved'::text))))));

create policy "Members can submit pending comments on approved moments" on public."moment_comments" for insert to "authenticated" with check (((user_id = ( SELECT auth.uid() AS uid)) AND (moderation_status = 'pending'::text) AND (EXISTS ( SELECT 1
   FROM moments m
  WHERE ((m.id = moment_comments.moment_id) AND (m.moderation_status = 'approved'::text))))));

create policy "Members can view approved comments or their own" on public."moment_comments" for select to "authenticated" using ((((user_id = ( SELECT auth.uid() AS uid)) AND (moderation_status = 'pending'::text)) OR ((moderation_status = 'approved'::text) AND (EXISTS ( SELECT 1
   FROM moments m
  WHERE ((m.id = moment_comments.moment_id) AND (m.moderation_status = 'approved'::text)))))));

create policy "Members can view approved or own moments media" on storage."objects" for select to "authenticated" using (((bucket_id = 'moments'::text) AND (EXISTS ( SELECT 1
   FROM moments m
  WHERE ((m.media_path = objects.name) AND ((m.moderation_status = 'approved'::text) OR (m.user_id = ( SELECT auth.uid() AS uid))))))));

create policy "Members can view their own passes" on public."profile_passes" for select to "authenticated" using ((( SELECT auth.uid() AS uid) = from_user_id));

create policy "Members can pass discoverable profiles" on public."profile_passes" for insert to "authenticated" with check (((( SELECT auth.uid() AS uid) = from_user_id) AND (EXISTS ( SELECT 1
   FROM profiles p
  WHERE ((p.id = profile_passes.to_user_id) AND (p.is_discoverable = true) AND (p.visibility = ANY (ARRAY['public'::text, 'members'::text])))))));

create policy "Members can submit reports about other users" on public."member_reports" for insert to "authenticated" with check (((reporter_id = ( SELECT auth.uid() AS uid)) AND (reporter_id <> reported_user_id)));

create policy "Members can view reports they submitted" on public."member_reports" for select to "authenticated" using ((reporter_id = ( SELECT auth.uid() AS uid)));

create policy "Members can block other users" on public."user_blocks" for insert to "authenticated" with check (((blocker_id = ( SELECT auth.uid() AS uid)) AND (blocker_id <> blocked_user_id)));

create policy "Members can view their own blocks" on public."user_blocks" for select to "authenticated" using ((blocker_id = ( SELECT auth.uid() AS uid)));

create policy "Members can unblock users they blocked" on public."user_blocks" for delete to "authenticated" using ((blocker_id = ( SELECT auth.uid() AS uid)));

create policy "Matched members can read conversation messages" on public."messages" for select to "authenticated" using ((EXISTS ( SELECT 1
   FROM (conversations c
     JOIN matches m ON ((m.id = c.match_id)))
  WHERE ((c.id = messages.conversation_id) AND ((auth.uid() = m.user_a) OR (auth.uid() = m.user_b)) AND (NOT are_users_blocked(m.user_a, m.user_b))))));

create policy "Matched members can send conversation messages" on public."messages" for insert to "authenticated" with check (((sender_id = auth.uid()) AND (EXISTS ( SELECT 1
   FROM (conversations c
     JOIN matches m ON ((m.id = c.match_id)))
  WHERE ((c.id = messages.conversation_id) AND ((auth.uid() = m.user_a) OR (auth.uid() = m.user_b)) AND (NOT are_users_blocked(m.user_a, m.user_b)))))));

create policy "Users can view their own skin purchases" on public."profile_skin_purchases" for select to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id));

grant SELECT on table public."private_user_details" to "authenticated";

grant SELECT, UPDATE on table public."profiles" to "authenticated";

grant SELECT on table public."membership_subscriptions" to "authenticated";

grant INSERT, SELECT, UPDATE on table public."membership_payments" to "service_role";

grant SELECT on table public."membership_payments" to "authenticated";

grant INSERT, SELECT, UPDATE on table public."profile_skin_selections" to "authenticated";

grant INSERT, SELECT, DELETE on table public."moment_likes" to "authenticated";

grant INSERT, SELECT, DELETE on table public."moment_comments" to "authenticated";

grant INSERT, SELECT, DELETE on table public."moments" to "authenticated";

grant INSERT, SELECT, DELETE on table public."profile_likes" to "authenticated";

grant INSERT, SELECT on table public."matches" to "authenticated";

grant SELECT, UPDATE on table public."notifications" to "authenticated";

grant INSERT, SELECT on table public."conversations" to "authenticated";

grant INSERT, SELECT on table public."messages" to "authenticated";

grant INSERT, SELECT, DELETE on table public."user_blocks" to "authenticated";

grant INSERT, SELECT on table public."profile_passes" to "authenticated";

grant SELECT on table public."profile_skin_purchases" to "authenticated";

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types) values ('avatars','avatars',true,5242880,array['image/jpeg', 'image/png', 'image/webp']) on conflict (id) do update set name=excluded.name,public=excluded.public,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types) values ('moments','moments',false,52428800,array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'video/mp4', 'video/webm', 'video/quicktime']) on conflict (id) do update set name=excluded.name,public=excluded.public,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

drop trigger if exists "on_auth_user_created_amora" on auth."users";
CREATE TRIGGER on_auth_user_created_amora AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION private.handle_new_amora_user();

drop trigger if exists "set_profiles_updated_at" on public."profiles";
CREATE TRIGGER set_profiles_updated_at BEFORE UPDATE ON profiles FOR EACH ROW EXECUTE FUNCTION private.set_profile_updated_at();

drop trigger if exists "enforce_profile_skin_membership_trigger" on public."profile_skin_selections";
CREATE TRIGGER enforce_profile_skin_membership_trigger BEFORE INSERT OR UPDATE OF user_id, skin_id ON profile_skin_selections FOR EACH ROW EXECUTE FUNCTION enforce_profile_skin_membership();

drop trigger if exists "on_profile_like_create_match" on public."profile_likes";
CREATE TRIGGER on_profile_like_create_match AFTER INSERT ON profile_likes FOR EACH ROW EXECUTE FUNCTION create_match_after_profile_like();

drop trigger if exists "on_match_create_notifications" on public."matches";
CREATE TRIGGER on_match_create_notifications AFTER INSERT ON matches FOR EACH ROW EXECUTE FUNCTION private.create_match_notifications();


do $$
begin
  if not exists (select 1 from pg_publication where pubname='supabase_realtime') then
    create publication supabase_realtime;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
end $$;

