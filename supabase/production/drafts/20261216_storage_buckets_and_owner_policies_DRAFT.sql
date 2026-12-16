-- AmoraConnect production Storage buckets and owner-scoped policies — DRAFT ONLY.
-- Schedule after the production schema foundation, messaging, admin authorization
-- and identity verification tables/functions are installed.
-- Do not execute against production until isolated-clone Storage actor tests pass.

begin;

do $preflight$
begin
  if to_regclass('public.messages') is null
     or to_regclass('public.conversations') is null
     or to_regclass('public.matches') is null
     or to_regclass('public.user_blocks') is null then
    raise exception 'Chat media prerequisites are missing';
  end if;
  if to_regprocedure('public.are_users_blocked(uuid,uuid)') is null then
    raise exception 'Caller-scoped block-check function is missing';
  end if;
  if to_regclass('public.verification_requests') is null
     or to_regprocedure('public.is_amora_admin()') is null then
    raise exception 'Identity verification/admin prerequisites are missing';
  end if;
  if to_regclass('public.member_profile_gallery') is null
     or to_regclass('public.member_profile_public_details') is null then
    raise exception 'Profile media metadata tables are missing';
  end if;
end;
$preflight$;

-- Profile gallery images and voice introductions are intentionally public
-- read assets. Writes remain restricted to the first folder = authenticated UID.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values (
  'profile-media','profile-media',true,10485760,
  array['image/jpeg','image/png','image/webp','audio/webm','audio/ogg','audio/mpeg','audio/mp4']
)
on conflict (id) do update set
  name=excluded.name, public=excluded.public,
  file_size_limit=excluded.file_size_limit,
  allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "Amora profile media upload own folder" on storage.objects;
create policy "Amora profile media upload own folder"
on storage.objects for insert to authenticated
with check (
  bucket_id='profile-media'
  and (storage.foldername(name))[1]=(select auth.uid())::text
);

drop policy if exists "Amora profile media delete own folder" on storage.objects;
create policy "Amora profile media delete own folder"
on storage.objects for delete to authenticated
using (
  bucket_id='profile-media'
  and (storage.foldername(name))[1]=(select auth.uid())::text
);

-- Chat media remains private. Paths are conversation_id/user_id/object_name.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values (
  'chat-media','chat-media',false,20971520,
  array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/webm','video/quicktime','audio/webm','audio/mp4','audio/m4a','audio/ogg']
)
on conflict (id) do update set
  name=excluded.name, public=excluded.public,
  file_size_limit=excluded.file_size_limit,
  allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "Matched members can upload chat media" on storage.objects;
create policy "Matched members can upload chat media"
on storage.objects for insert to authenticated
with check (
  bucket_id='chat-media'
  and (storage.foldername(name))[2]=(select auth.uid())::text
  and exists (
    select 1
    from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id::text=(storage.foldername(objects.name))[1]
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Matched members can view chat media" on storage.objects;
create policy "Matched members can view chat media"
on storage.objects for select to authenticated
using (
  bucket_id='chat-media'
  and exists (
    select 1
    from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id::text=(storage.foldername(objects.name))[1]
      and (storage.foldername(objects.name))[2] in (m.user_a::text,m.user_b::text)
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Members can delete their own chat uploads" on storage.objects;
create policy "Members can delete their own chat uploads"
on storage.objects for delete to authenticated
using (
  bucket_id='chat-media'
  and (storage.foldername(name))[2]=(select auth.uid())::text
  and exists (
    select 1
    from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id::text=(storage.foldername(objects.name))[1]
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

-- Verification selfies are private, owner-readable, and admin-readable only
-- through the verified admin authorization function.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values (
  'verification-selfies','verification-selfies',false,5242880,
  array['image/jpeg','image/png','image/webp']
)
on conflict (id) do update set
  name=excluded.name, public=false,
  file_size_limit=excluded.file_size_limit,
  allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "Members upload own verification selfie" on storage.objects;
create policy "Members upload own verification selfie"
on storage.objects for insert to authenticated
with check (
  bucket_id='verification-selfies'
  and (storage.foldername(name))[1]=(select auth.uid())::text
);

drop policy if exists "Members read own verification selfie" on storage.objects;
create policy "Members read own verification selfie"
on storage.objects for select to authenticated
using (
  bucket_id='verification-selfies'
  and (storage.foldername(name))[1]=(select auth.uid())::text
);

drop policy if exists "Members replace own verification selfie" on storage.objects;
create policy "Members replace own verification selfie"
on storage.objects for update to authenticated
using (
  bucket_id='verification-selfies'
  and (storage.foldername(name))[1]=(select auth.uid())::text
)
with check (
  bucket_id='verification-selfies'
  and (storage.foldername(name))[1]=(select auth.uid())::text
);

drop policy if exists "Amora admins can read verification selfies" on storage.objects;
create policy "Amora admins can read verification selfies"
on storage.objects for select to authenticated
using (
  bucket_id='verification-selfies'
  and public.is_amora_admin()
);

-- Permit an owner to remove a failed or rejected selfie upload. The request
-- row remains protected by its own rejected-only DELETE policy.
drop policy if exists "Members delete own verification selfie" on storage.objects;
create policy "Members delete own verification selfie"
on storage.objects for delete to authenticated
using (
  bucket_id='verification-selfies'
  and (storage.foldername(name))[1]=(select auth.uid())::text
);

commit;

-- Isolated staging actor matrix:
-- profile-media: owner upload/delete; other user cannot upload/delete; public GET works.
-- chat-media: matched, unblocked participant can upload/read/delete own path; other
--   participant can read; nonparticipant and either blocked participant are denied.
-- verification-selfies: owner upload/read/update; other member denied; only Amora
--   admin can read another member's selfie; bucket remains private.
-- Also test object cleanup by delete-account for all three buckets.
