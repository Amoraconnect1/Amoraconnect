-- SUPERSEDED DRAFT — do not execute.
-- Use 20261216_shared_profile_messaging_safety_foundation_DRAFT.sql instead;
-- that consolidated draft also includes priority-like and moderation fields.
-- DRAFT ONLY — not a production migration.
-- Prepared against the 2026-12-16 production schema audit.
-- Do not execute until this delta is reviewed with the full release migration
-- sequence on an isolated staging database and the matching client release.
--
-- This file intentionally contains only shared-table column deltas already
-- confirmed missing in production. It does not add RPCs, policies, storage
-- buckets, notification foreign keys, or feature tables; therefore it is NOT
-- sufficient by itself to deploy the development client.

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
  check (expires_at > created_at and expires_at <= created_at + interval '24 hours 1 minute');

commit;
