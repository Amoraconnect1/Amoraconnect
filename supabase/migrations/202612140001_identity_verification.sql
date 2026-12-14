-- AmoraConnect identity verification foundation
-- Apply only to a separate development database first. Do not run on production during pre-launch.
begin;

create table if not exists public.verification_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  selfie_path text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewer_id uuid references auth.users(id) on delete set null,
  review_note text,
  constraint verification_review_consistency check (
    (status = 'pending' and reviewed_at is null and reviewer_id is null)
    or (status in ('approved','rejected') and reviewed_at is not null and reviewer_id is not null)
  )
);

alter table public.verification_requests enable row level security;

alter table public.profiles add column if not exists is_verified boolean not null default false;

grant select, insert, update on table public.verification_requests to authenticated;

drop policy if exists "Members can read their own verification request" on public.verification_requests;
create policy "Members can read their own verification request"
on public.verification_requests for select to authenticated
using (auth.uid() = user_id);

drop policy if exists "Members can submit their own verification request" on public.verification_requests;
create policy "Members can submit their own verification request"
on public.verification_requests for insert to authenticated
with check (auth.uid() = user_id and status = 'pending' and reviewer_id is null and reviewed_at is null and review_note is null and split_part(selfie_path, '/', 1) = auth.uid()::text);

drop policy if exists "Members can resubmit rejected verification" on public.verification_requests;
create policy "Members can resubmit rejected verification"
on public.verification_requests for update to authenticated
using (auth.uid() = user_id and status = 'rejected')
with check (auth.uid() = user_id and status = 'pending' and reviewer_id is null and reviewed_at is null and review_note is null and split_part(selfie_path, '/', 1) = auth.uid()::text);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('verification-selfies', 'verification-selfies', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = false, file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "Members upload own verification selfie" on storage.objects;
create policy "Members upload own verification selfie"
on storage.objects for insert to authenticated
with check (bucket_id = 'verification-selfies' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Members read own verification selfie" on storage.objects;
create policy "Members read own verification selfie"
on storage.objects for select to authenticated
using (bucket_id = 'verification-selfies' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Members replace own verification selfie" on storage.objects;
create policy "Members replace own verification selfie"
on storage.objects for update to authenticated
using (bucket_id = 'verification-selfies' and (storage.foldername(name))[1] = auth.uid()::text)
with check (bucket_id = 'verification-selfies' and (storage.foldername(name))[1] = auth.uid()::text);

commit;

-- Admin review must be performed by a trusted server/admin session, never by a member client.
-- Do not grant members UPDATE access to status, reviewer_id, reviewed_at, or review_note.
