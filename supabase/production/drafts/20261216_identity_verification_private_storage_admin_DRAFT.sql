-- AmoraConnect production identity-verification foundation.
-- DRAFT ONLY: depends on the shared-profile foundation adding profiles.is_verified.
-- Do not execute until production-specific migration order and client cleanup changes are tested.
-- Candidate bundle 01 creates amora_admins, is_amora_admin(), verification_requests,
-- and the private selfie bucket. This follow-up only adds owner cleanup/admin-read hardening.
-- Never copy the development administrator UUID.

begin;

do $preflight$
begin
  if to_regclass('public.amora_admins') is null
     or to_regprocedure('public.is_amora_admin()') is null
     or to_regclass('public.verification_requests') is null
     or to_regclass('storage.objects') is null
     or to_regclass('storage.buckets') is null then
    raise exception 'Identity verification follow-up requires the Group 2 bundle 01 foundation';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='is_verified'
  ) then
    raise exception 'Identity verification follow-up requires profiles.is_verified';
  end if;
end
$preflight$;

create table if not exists public.verification_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  selfie_path text not null,
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewer_id uuid references auth.users(id) on delete set null,
  review_note text,
  constraint verification_review_consistency check (
    (status='pending' and reviewed_at is null and reviewer_id is null)
    or (status in ('approved','rejected') and reviewed_at is not null and reviewer_id is not null)
  ),
  constraint verification_review_note_length check (
    review_note is null or char_length(review_note)<=500
  )
);
alter table public.verification_requests enable row level security;
revoke all on public.verification_requests from public, anon, authenticated, service_role;
grant select,insert,delete on public.verification_requests to authenticated;
-- Intentionally no authenticated UPDATE: only the admin review RPC may set a decision.

drop policy if exists "Members can read their own verification request" on public.verification_requests;
create policy "Members can read their own verification request"
on public.verification_requests for select to authenticated
using ((select auth.uid())=user_id);

drop policy if exists "Members can submit their own verification request" on public.verification_requests;
create policy "Members can submit their own verification request"
on public.verification_requests for insert to authenticated
with check (
  (select auth.uid())=user_id and status='pending'
  and reviewer_id is null and reviewed_at is null and review_note is null
  and split_part(selfie_path,'/',1)=(select auth.uid())::text
);

drop policy if exists "Members can delete their rejected verification request" on public.verification_requests;
create policy "Members can delete their rejected verification request"
on public.verification_requests for delete to authenticated
using ((select auth.uid())=user_id and status='rejected');

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('verification-selfies','verification-selfies',false,5242880,
        array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=false,file_size_limit=5242880,
  allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists "Members upload own verification selfie" on storage.objects;
create policy "Members upload own verification selfie"
on storage.objects for insert to authenticated
with check (bucket_id='verification-selfies' and (storage.foldername(name))[1]=(select auth.uid())::text);

drop policy if exists "Members read own verification selfie" on storage.objects;
create policy "Members read own verification selfie"
on storage.objects for select to authenticated
using (bucket_id='verification-selfies' and (storage.foldername(name))[1]=(select auth.uid())::text);

drop policy if exists "Members replace own verification selfie" on storage.objects;
create policy "Members replace own verification selfie"
on storage.objects for update to authenticated
using (bucket_id='verification-selfies' and (storage.foldername(name))[1]=(select auth.uid())::text)
with check (bucket_id='verification-selfies' and (storage.foldername(name))[1]=(select auth.uid())::text);

-- Owner delete is needed to clean an upload when request insertion fails and
-- to remove an old rejected selfie when the member submits a replacement.
drop policy if exists "Members delete own verification selfie" on storage.objects;
create policy "Members delete own verification selfie"
on storage.objects for delete to authenticated
using (bucket_id='verification-selfies' and (storage.foldername(name))[1]=(select auth.uid())::text);

drop policy if exists "Amora admins can read verification selfies" on storage.objects;
create policy "Amora admins can read verification selfies"
on storage.objects for select to authenticated
using (bucket_id='verification-selfies' and public.is_amora_admin());

create or replace function public.admin_list_verification_requests()
returns table (
  request_id uuid, member_id uuid, selfie_path text, submitted_at timestamptz,
  member_username text, member_display_name text
)
language plpgsql stable security definer set search_path=''
as $$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  return query
    select v.id,v.user_id,v.selfie_path,v.submitted_at,p.username,p.display_name
    from public.verification_requests v
    left join public.profiles p on p.id=v.user_id
    where v.status='pending'
    order by v.submitted_at asc;
end;
$$;
revoke all on function public.admin_list_verification_requests() from public,anon,service_role;
grant execute on function public.admin_list_verification_requests() to authenticated;

create or replace function public.admin_review_verification_request(
  p_request_id uuid,p_decision text,p_review_note text default null
)
returns void language plpgsql security definer set search_path=''
as $$
declare v_user_id uuid;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  if p_decision is null or p_decision not in ('approved','rejected') then
    raise exception 'Decision must be approved or rejected';
  end if;
  if p_review_note is not null and char_length(p_review_note)>500 then
    raise exception 'Review note is too long';
  end if;
  update public.verification_requests
     set status=p_decision,reviewed_at=now(),reviewer_id=(select auth.uid()),
         review_note=nullif(trim(p_review_note),'')
   where id=p_request_id and status='pending'
   returning user_id into v_user_id;
  if v_user_id is null then
    raise exception 'Pending verification request not found';
  end if;
  update public.profiles set is_verified=(p_decision='approved'),updated_at=now()
   where id=v_user_id;
end;
$$;
revoke all on function public.admin_review_verification_request(uuid,text,text) from public,anon,service_role;
grant execute on function public.admin_review_verification_request(uuid,text,text) to authenticated;

create or replace function public.protect_profile_verified_flag()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  if new.is_verified is distinct from old.is_verified
     and (select auth.uid()) is not null
     and not public.is_amora_admin() then
    raise exception 'Only Amora administrators can change verification status'
      using errcode='42501';
  end if;
  return new;
end;
$$;
drop trigger if exists protect_profile_verified_flag on public.profiles;
create trigger protect_profile_verified_flag
before update of is_verified on public.profiles
for each row execute function public.protect_profile_verified_flag();

commit;

-- Provision the first administrator separately, after verifying the intended
-- auth.users UUID out-of-band. Never place an admin UUID in this migration.
-- insert into public.amora_admins(user_id) values ('VERIFIED_AUTH_USER_UUID');

-- Required pre-deployment checks:
-- * verify admin table has no API-role grants and no client insert policy;
-- * verify verification-selfies remains private and only owner/admin access works;
-- * verify non-admin cannot call either admin RPC or alter is_verified;
-- * verify member can submit/read own request and delete only own rejected request;
-- * verify review RPC sets reviewer/status/profile flag atomically;
-- * test orphan selfie cleanup. The current client must select old selfie_path
--   and delete the rejected selfie object before deleting the old request row.
-- * test account deletion and define retention cleanup for orphaned private objects.
