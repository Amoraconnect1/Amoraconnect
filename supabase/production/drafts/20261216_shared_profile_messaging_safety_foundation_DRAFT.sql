-- AmoraConnect production-specific shared profile / messaging / safety foundation.
-- DRAFT ONLY. Never execute this file directly.
-- Build from the live production catalog; production has a distinct migration history.
-- Intended prerequisites: existing production core tables profiles, messages, moments,
-- profile_likes and member_reports. No new feature tables are created here.
--
-- Additive/backfill decisions:
-- * is_verified=false: existing members are not verified merely by migration.
-- * incognito_enabled=false: preserve existing discoverability until member chooses otherwise.
-- * message_type='text': preserve all existing messages as text messages.
-- * is_priority=false: existing likes are ordinary likes.
-- * expires_at=created_at+24h for existing Moments and for future inserts
--   without an explicit expiry; a trigger derives it from the row's created_at.
-- * moderation fields remain nullable until a trusted admin reviews a report.
--
-- Before converting this draft into a timestamped production migration:
-- 1) confirm exact live column/constraint names and data volumes;
-- 2) verify all existing message and Moment rows satisfy proposed checks;
-- 3) confirm app compatibility with all new fields;
-- 4) run in a disposable local PostgreSQL clone with production schema/data shape;
-- 5) verify rollback and post-migration catalog assertions.

begin;

alter table public.profiles
  add column if not exists is_verified boolean not null default false,
  add column if not exists incognito_enabled boolean not null default false;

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
    (message_type in ('text','sticker') and media_path is null and duration_seconds is null)
    or
    (message_type in ('image','video','voice') and media_path is not null
      and (duration_seconds is null or duration_seconds between 1 and 120))
  );

create index if not exists messages_conversation_created_idx
  on public.messages(conversation_id, created_at);

alter table public.moments
  add column if not exists expires_at timestamptz;

update public.moments
set expires_at = created_at + interval '24 hours'
where expires_at is null;

-- A column DEFAULT cannot refer to another column. Derive the expiry from
-- NEW.created_at so imports/backfills with an explicit historical timestamp do
-- not accidentally receive an expiry 24 hours from the import time.
alter table public.moments
  alter column expires_at drop default,
  alter column expires_at set not null;

create or replace function public.amora_set_moment_expiry()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if tg_op = 'INSERT' then
    if new.expires_at is null then
      new.expires_at := new.created_at + interval '24 hours';
    end if;
  elsif new.created_at is distinct from old.created_at
        and new.expires_at is not distinct from old.expires_at then
    new.expires_at := new.created_at + interval '24 hours';
  end if;

  return new;
end;
$function$;

revoke all on function public.amora_set_moment_expiry() from public, anon, authenticated, service_role;

drop trigger if exists moments_set_expiry on public.moments;
create trigger moments_set_expiry
before insert or update of created_at on public.moments
for each row execute function public.amora_set_moment_expiry();

alter table public.moments
  drop constraint if exists moments_expiry_after_creation;
alter table public.moments
  add constraint moments_expiry_after_creation
  check (expires_at > created_at and expires_at <= created_at + interval '24 hours 1 minute');

alter table public.profile_likes
  add column if not exists is_priority boolean not null default false;

alter table public.member_reports
  add column if not exists reviewed_by uuid references auth.users(id) on delete set null,
  add column if not exists review_note text;

alter table public.member_reports
  drop constraint if exists member_reports_review_note_check;
alter table public.member_reports
  add constraint member_reports_review_note_check
  check (review_note is null or char_length(review_note) <= 500);

-- Incognito must affect actual visibility, not just store a preference flag.
-- Members retain access to their own profile; other members cannot discover
-- profiles that are incognito, undiscoverable or outside allowed visibility.
drop policy if exists "Users can view discoverable member profiles" on public.profiles;
create policy "Users can view discoverable member profiles"
on public.profiles for select to authenticated
using (
  (select auth.uid()) = id
  or (
    is_discoverable = true
    and visibility in ('public','members')
    and incognito_enabled = false
  )
);

-- Defense in depth: a member cannot create a new like targeting an incognito
-- profile, even if another client path attempts a direct insert.
drop policy if exists "Members can like another profile once" on public.profile_likes;
create policy "Members can like another profile once"
on public.profile_likes for insert to authenticated
with check (
  (select auth.uid()) = from_user_id
  and from_user_id <> to_user_id
  and exists (
    select 1
    from public.profiles p
    where p.id = profile_likes.to_user_id
      and p.is_discoverable = true
      and p.visibility in ('public','members')
      and p.incognito_enabled = false
  )
);

commit;

-- Verification assertions to run after a reviewed/tested migration:
-- select count(*) from public.profiles where is_verified is null or incognito_enabled is null;
-- select count(*) from public.messages where message_type not in ('text','image','video','voice','sticker');
-- select count(*) from public.moments where expires_at is null;
-- select count(*) from public.profile_likes where is_priority is null;
-- select count(*) from public.member_reports where char_length(review_note) > 500;
