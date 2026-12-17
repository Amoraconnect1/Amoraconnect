-- AMORA GROUP 1 — PRODUCTION SHARED-COLUMN FOUNDATION
-- DRAFT ONLY. DO NOT EXECUTE AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Built from the 2026-12-17 live production catalog and final source contracts.
-- Adds only shared-table fields and the active-Moment read boundary.
-- Notification event columns/FKs are intentionally excluded because their
-- target tables (communities/events/music shares) are not yet in production.
-- Incognito visibility RPC/policy rollout, message media Storage, read-receipt
-- RPCs and entitlement-aware Priority Like RPCs are separate dependent waves.
--
-- Preconditions:
--   1. Apply and validate 20261217_feature_flag_admin_helper_foundation_DRAFT.sql
--      on isolated staging first (required for is_amora_admin()).
--   2. Confirm live column/constraint/policy names against fresh staging snapshot.
--   3. Confirm existing Moments data and created_at values are valid.
--   4. Keep all new UI features disabled until their complete RPC/storage/policy
--      contracts are deployed.
--
-- No notification event FKs are created here. They must follow creation of the
-- corresponding Moment/community/event/music-share target tables and type check.

begin;

-- Profile trust and privacy state. The incognito column defaults off; the
-- feature is not considered active until all visibility endpoints are updated.
alter table public.profiles
  add column if not exists is_verified boolean not null default false,
  add column if not exists incognito_enabled boolean not null default false;

create or replace function public.protect_profile_verified_flag()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.is_verified is distinct from old.is_verified
     and (select auth.uid()) is not null
     and not public.is_amora_admin() then
    raise exception 'Only Amora administrators can change verification status'
      using errcode = '42501';
  end if;
  return new;
end;
$function$;

revoke all on function public.protect_profile_verified_flag() from public, anon, authenticated;
drop trigger if exists protect_profile_verified_flag on public.profiles;
create trigger protect_profile_verified_flag
before update of is_verified on public.profiles
for each row execute function public.protect_profile_verified_flag();

-- Message metadata and receipt timestamp. Existing rows are valid text messages.
alter table public.messages
  add column if not exists message_type text not null default 'text',
  add column if not exists media_path text,
  add column if not exists media_mime_type text,
  add column if not exists duration_seconds integer,
  add column if not exists read_at timestamptz;

alter table public.messages
  drop constraint if exists messages_message_type_check;
alter table public.messages
  add constraint messages_message_type_check
  check (message_type in ('text','image','video','voice','sticker'));

alter table public.messages
  drop constraint if exists messages_media_path_type_check;
alter table public.messages
  add constraint messages_media_path_type_check
  check (
    (message_type in ('text','sticker')
      and media_path is null
      and media_mime_type is null
      and duration_seconds is null)
    or
    (message_type = 'image'
      and media_path is not null
      and media_mime_type like 'image/%'
      and duration_seconds is null)
    or
    (message_type = 'video'
      and media_path is not null
      and media_mime_type like 'video/%'
      and duration_seconds is null)
    or
    (message_type = 'voice'
      and media_path is not null
      and media_mime_type like 'audio/%'
      and duration_seconds between 1 and 120)
  );

create index if not exists messages_conversation_created_idx
  on public.messages(conversation_id, created_at);

-- Moment expiry: backfill from original creation time before enforcing NOT NULL.
alter table public.moments
  add column if not exists expires_at timestamptz;

update public.moments
set expires_at = created_at + interval '24 hours'
where expires_at is null;

alter table public.moments
  alter column expires_at set default (now() + interval '24 hours'),
  alter column expires_at set not null;

alter table public.moments
  drop constraint if exists moments_expiry_after_creation;
alter table public.moments
  add constraint moments_expiry_after_creation
  check (
    expires_at > created_at
    and expires_at <= created_at + interval '24 hours 1 minute'
  );

-- Expiry is enforced at the database boundary, not only in client rendering.
drop policy if exists "Members can view approved moments or their own" on public.moments;
create policy "Members can view active approved moments or own active moments"
on public.moments for select to authenticated
using (
  expires_at > now()
  and (user_id = (select auth.uid()) or moderation_status = 'approved')
);

drop policy if exists "Members can view likes on visible moments" on public.moment_likes;
create policy "Members can view likes on active moments"
on public.moment_likes for select to authenticated
using (exists (
  select 1 from public.moments m
  where m.id = moment_likes.moment_id
    and m.expires_at > now()
));

drop policy if exists "Members can like approved moments once" on public.moment_likes;
create policy "Members can like active approved moments once"
on public.moment_likes for insert to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.moments m
    where m.id = moment_likes.moment_id
      and m.moderation_status = 'approved'
      and m.expires_at > now()
  )
);

drop policy if exists "Members can view approved comments or their own" on public.moment_comments;
create policy "Members can view comments on active approved moments or own pending"
on public.moment_comments for select to authenticated
using (
  (
    user_id = (select auth.uid())
    and moderation_status = 'pending'
    and exists (
      select 1 from public.moments m
      where m.id = moment_comments.moment_id
        and m.moderation_status = 'approved'
        and m.expires_at > now()
    )
  )
  or
  (
    moderation_status = 'approved'
    and exists (
      select 1 from public.moments m
      where m.id = moment_comments.moment_id
        and m.moderation_status = 'approved'
        and m.expires_at > now()
    )
  )
);

drop policy if exists "Members can submit pending comments on approved moments" on public.moment_comments;
create policy "Members can submit pending comments on active approved moments"
on public.moment_comments for insert to authenticated
with check (
  user_id = (select auth.uid())
  and moderation_status = 'pending'
  and exists (
    select 1 from public.moments m
    where m.id = moment_comments.moment_id
      and m.moderation_status = 'approved'
      and m.expires_at > now()
  )
);

drop policy if exists "Members can view approved or own moments media" on storage.objects;
create policy "Members can view active approved or own moments media"
on storage.objects for select to authenticated
using (
  bucket_id = 'moments'
  and exists (
    select 1 from public.moments m
    where m.media_path = objects.name
      and m.expires_at > now()
      and (m.moderation_status = 'approved' or m.user_id = (select auth.uid()))
  )
);

-- Moderation review metadata. Account-deletion anonymization is a separate
-- coordinated migration; reporter_id/reported_user_id remain unchanged here.
alter table public.member_reports
  add column if not exists reviewed_by uuid references auth.users(id) on delete set null,
  add column if not exists review_note text;

alter table public.member_reports
  drop constraint if exists member_reports_review_note_check;
alter table public.member_reports
  add constraint member_reports_review_note_check
  check (review_note is null or char_length(review_note) <= 500);

-- Priority Like metadata is deliberately deferred to its own atomic
-- migration with the server-side entitlement/quota RPC. Do not add an
-- independently writable is_priority column in this shared-field wave.

commit;

-- REQUIRED ISOLATED-STAGING TESTS:
-- 1. All pre-existing messages remain valid as text; image/video/voice require
--    an owned media_path and matching image/video/audio MIME type; text/sticker
--    forbid media metadata; only voice accepts duration_seconds 1..120.
-- 2. Moment expiry backfill equals created_at + 24h for all legacy rows.
-- 3. Expired Moments, likes, comments and media are not readable by members.
-- 4. New comments/likes on expired Moments are rejected; owner deletion remains.
-- 5. Existing Moments storage objects remain private and owner-folder policies remain.
-- 6. Non-admin member cannot alter is_verified; approved admin review can.
-- 7. incognito_enabled defaults false; do not enable client controls until every
--    Discover/nearby/boost/like/membership visibility endpoint is migrated.
-- 8. review_note >500 chars is rejected; reviewed_by is server-derived by RPC.
-- 9. Priority Like metadata/RPC/quota enforcement is deferred to its own atomic
--    migration; this wave intentionally does not add an independently writable flag.
-- 10. Verify policy names/predicates and grants after replay; do not rely on counts.
