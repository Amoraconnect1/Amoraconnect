-- AMORA GROUP 1 — PROFILE MEDIA FOUNDATION
-- DRAFT ONLY. Production-shaped schema candidate; not applied to production.
-- Gallery positions are 0..11 to match the current 12-photo client limit.
-- profile-media is private; Storage SELECT policies enforce profile visibility.
-- Never store private safety information in this bucket.

begin;

create table if not exists public.member_profile_public_details (
  user_id uuid primary key references auth.users(id) on delete cascade,
  favorite_music text not null default '',
  education text not null default '',
  occupation text not null default '',
  languages text[] not null default '{}'::text[],
  prompt_one text not null default '',
  prompt_one_answer text not null default '',
  prompt_two text not null default '',
  prompt_two_answer text not null default '',
  voice_intro_path text,
  updated_at timestamptz not null default now(),
  constraint member_public_languages_limit check (cardinality(languages) <= 10),
  constraint member_public_prompt_one_answer_limit check (char_length(prompt_one_answer) <= 180),
  constraint member_public_prompt_two_answer_limit check (char_length(prompt_two_answer) <= 180)
);
alter table public.member_profile_public_details enable row level security;
revoke all on public.member_profile_public_details from anon, authenticated;
grant select, insert, update on public.member_profile_public_details to authenticated;
drop policy if exists "Members view visible public profile details" on public.member_profile_public_details;
create policy "Members view visible public profile details"
on public.member_profile_public_details for select to authenticated
using (
  user_id = (select auth.uid())
  or exists (
    select 1 from public.profiles p
    where p.id = user_id
      and p.is_discoverable = true
      and p.visibility in ('public','members')
  )
);
drop policy if exists "Members insert own public profile details" on public.member_profile_public_details;
create policy "Members insert own public profile details"
on public.member_profile_public_details for insert to authenticated
with check (user_id = (select auth.uid()));
drop policy if exists "Members update own public profile details" on public.member_profile_public_details;
create policy "Members update own public profile details"
on public.member_profile_public_details for update to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create table if not exists public.member_profile_gallery (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  storage_path text not null unique,
  caption text not null default '',
  position integer not null default 0,
  created_at timestamptz not null default now(),
  constraint member_profile_gallery_position_limit check (position between 0 and 11),
  constraint member_profile_gallery_caption_limit check (char_length(caption) <= 120)
);
create index if not exists member_profile_gallery_user_position_idx
on public.member_profile_gallery(user_id, position, created_at);
create unique index if not exists member_profile_gallery_user_position_uidx
on public.member_profile_gallery(user_id, position);

create or replace function public.enforce_member_profile_gallery_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $amora$
declare
  v_count integer;
begin
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(new.user_id::text, 0)
  );
  select count(*) into v_count
  from public.member_profile_gallery
  where user_id = new.user_id;
  if v_count >= 12 then
    raise exception 'A profile gallery can contain at most 12 extra photos'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$amora$;
revoke all on function public.enforce_member_profile_gallery_limit() from public, anon, authenticated;
drop trigger if exists member_profile_gallery_limit_before_insert on public.member_profile_gallery;
create trigger member_profile_gallery_limit_before_insert
before insert on public.member_profile_gallery
for each row execute function public.enforce_member_profile_gallery_limit();
alter table public.member_profile_gallery enable row level security;
revoke all on public.member_profile_gallery from anon, authenticated;
grant select, insert, delete on public.member_profile_gallery to authenticated;
drop policy if exists "Members view visible profile galleries" on public.member_profile_gallery;
create policy "Members view visible profile galleries"
on public.member_profile_gallery for select to authenticated
using (
  user_id = (select auth.uid())
  or exists (
    select 1 from public.profiles p
    where p.id = user_id
      and p.is_discoverable = true
      and p.visibility in ('public','members')
  )
);
drop policy if exists "Members add own gallery photos" on public.member_profile_gallery;
create policy "Members add own gallery photos"
on public.member_profile_gallery for insert to authenticated
with check (user_id = (select auth.uid()));
drop policy if exists "Members delete own gallery photos" on public.member_profile_gallery;
create policy "Members delete own gallery photos"
on public.member_profile_gallery for delete to authenticated
using (user_id = (select auth.uid()));

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values (
  'profile-media', 'profile-media', false, 10485760,
  array['image/jpeg','image/png','image/webp','audio/webm','audio/ogg','audio/mpeg','audio/mp4']
)
on conflict (id) do nothing;

drop policy if exists "Amora profile media visible members can read" on storage.objects;
create policy "Amora profile media visible members can read"
on storage.objects for select to authenticated
using (
  bucket_id = 'profile-media'
  and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or exists (
      select 1 from public.profiles p
      where p.id::text = (storage.foldername(name))[1]
        and p.is_discoverable = true
        and p.visibility in ('public','members')
    )
  )
);
drop policy if exists "Amora profile media upload own folder" on storage.objects;
create policy "Amora profile media upload own folder"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'profile-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists "Amora profile media delete own folder" on storage.objects;
create policy "Amora profile media delete own folder"
on storage.objects for delete to authenticated
using (
  bucket_id = 'profile-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

commit;
