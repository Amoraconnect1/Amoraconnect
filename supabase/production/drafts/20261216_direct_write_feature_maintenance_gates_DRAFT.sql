-- AmoraConnect direct-write feature/maintenance gates — DRAFT ONLY.
-- The final source removed broad restrictive feature/maintenance policies.
-- A client scan confirms these operations remain direct PostgREST writes.
-- This draft adds narrow INSERT gates without blocking safety actions or reads.
-- Apply only after helper functions and all referenced tables are installed.

begin;

do $preflight$
begin
  if to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null
     or to_regprocedure('public.is_amora_admin()') is null then
    raise exception 'Feature/maintenance authorization helpers are missing';
  end if;
  if to_regclass('public.messages') is null
     or to_regclass('public.profile_passes') is null
     or to_regclass('public.matches') is null
     or to_regclass('public.conversations') is null
     or to_regclass('public.moments') is null
     or to_regclass('public.moment_comments') is null
     or to_regclass('public.moment_likes') is null then
    raise exception 'One or more direct-write feature tables are missing';
  end if;
end;
$preflight$;

-- Direct member messages are allowed only while the app is available.
drop policy if exists amora_message_insert_available on public.messages;
create policy amora_message_insert_available
on public.messages as restrictive
for insert to authenticated
with check (public.is_amora_app_available());

-- A member must not create a match directly while Discover is disabled or
-- maintenance is active, even when mutual likes already exist.
drop policy if exists amora_match_insert_feature_gate on public.matches;
create policy amora_match_insert_feature_gate
on public.matches as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
  )
);

-- Existing matches may start their first conversation while Discover is off,
-- but no new conversation may be created during platform maintenance.
drop policy if exists amora_conversation_insert_maintenance_gate on public.conversations;
create policy amora_conversation_insert_maintenance_gate
on public.conversations as restrictive
for insert to authenticated
with check (public.is_amora_app_available());

-- Passes remain a direct client upsert in the current app; gate Discover and
-- maintenance while preserving the intended owner-scoped pass policy.
drop policy if exists amora_pass_insert_feature_gate on public.profile_passes;
create policy amora_pass_insert_feature_gate
on public.profile_passes as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
  )
);

-- Moments, likes and comments are direct client writes. Gate new activity when
-- Moments is disabled or the platform is in maintenance. Deletes remain
-- available to owners so members can remove their own content.
drop policy if exists amora_moment_insert_feature_gate on public.moments;
create policy amora_moment_insert_feature_gate
on public.moments as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('moments_enabled')
  )
);

drop policy if exists amora_moment_comment_insert_feature_gate on public.moment_comments;
create policy amora_moment_comment_insert_feature_gate
on public.moment_comments as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('moments_enabled')
  )
);

drop policy if exists amora_moment_like_insert_feature_gate on public.moment_likes;
create policy amora_moment_like_insert_feature_gate
on public.moment_likes as restrictive
for insert to authenticated
with check (
  public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('moments_enabled')
  )
);

-- Keep private media uploads aligned with maintenance and the Moments switch.
drop policy if exists amora_media_upload_maintenance_gate on storage.objects;
create policy amora_media_upload_maintenance_gate
on storage.objects as restrictive
for insert to authenticated
with check (
  bucket_id not in ('chat-media','profile-media','moments')
  or public.is_amora_app_available()
);

drop policy if exists amora_moments_upload_feature_gate on storage.objects;
create policy amora_moments_upload_feature_gate
on storage.objects as restrictive
for insert to authenticated
with check (
  bucket_id <> 'moments'
  or public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
);

commit;

-- Test feature-on/off and maintenance-on/off for each direct INSERT path.
-- Confirm owner deletes, blocking/reporting, notification reads, billing and
-- account safety actions remain available according to the intended policy.
