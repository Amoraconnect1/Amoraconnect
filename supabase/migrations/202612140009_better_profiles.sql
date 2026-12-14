-- AmoraConnect Better Profiles: extended member profile fields and gallery storage.
begin;
alter table public.member_match_profiles
 add column if not exists favorite_music text not null default '',
 add column if not exists education text not null default '',
 add column if not exists occupation text not null default '',
 add column if not exists languages text[] not null default '{}'::text[],
 add column if not exists prompt_one text not null default '',
 add column if not exists prompt_one_answer text not null default '',
 add column if not exists prompt_two text not null default '',
 add column if not exists prompt_two_answer text not null default '',
 add column if not exists voice_intro_path text;
alter table public.member_match_profiles add constraint member_match_languages_limit check (cardinality(languages) <= 10);
create table if not exists public.member_profile_gallery (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 storage_path text not null unique,
 public_url text not null,
 caption text not null default '',
 position integer not null default 0 check(position between 0 and 5),
 created_at timestamptz not null default now()
);
create index if not exists member_profile_gallery_user_position_idx on public.member_profile_gallery(user_id,position,created_at);
alter table public.member_profile_gallery enable row level security;
revoke all on public.member_profile_gallery from anon,authenticated;
grant select,insert,delete on public.member_profile_gallery to authenticated;
drop policy if exists "Members view visible profile galleries" on public.member_profile_gallery;
create policy "Members view visible profile galleries" on public.member_profile_gallery for select to authenticated
using(user_id=(select auth.uid()) or exists(select 1 from public.profiles p where p.id=user_id and p.is_discoverable=true and p.visibility in ('public','members')));
drop policy if exists "Members add own gallery photos" on public.member_profile_gallery;
create policy "Members add own gallery photos" on public.member_profile_gallery for insert to authenticated with check(user_id=(select auth.uid()));
drop policy if exists "Members delete own gallery photos" on public.member_profile_gallery;
create policy "Members delete own gallery photos" on public.member_profile_gallery for delete to authenticated using(user_id=(select auth.uid()));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('profile-media','profile-media',true,10485760,array['image/jpeg','image/png','image/webp','audio/webm','audio/ogg','audio/mpeg','audio/mp4'])
on conflict(id) do update set public=true,file_size_limit=10485760,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "Amora profile media upload own folder" on storage.objects;
create policy "Amora profile media upload own folder" on storage.objects for insert to authenticated
with check(bucket_id='profile-media' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Amora profile media delete own folder" on storage.objects;
create policy "Amora profile media delete own folder" on storage.objects for delete to authenticated
using(bucket_id='profile-media' and (storage.foldername(name))[1]=(select auth.uid())::text);
commit;
