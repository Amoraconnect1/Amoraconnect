-- AmoraConnect: secure administrator review for identity verification.
-- Apply only to a separate development database first. Never apply during pre-launch to production.
begin;

create table if not exists public.amora_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.amora_admins enable row level security;
revoke all on public.amora_admins from anon, authenticated;

create or replace function public.is_amora_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.amora_admins a
    where a.user_id = (select auth.uid())
  );
$$;
revoke all on function public.is_amora_admin() from public, anon;
grant execute on function public.is_amora_admin() to authenticated;

create or replace function public.admin_list_verification_requests()
returns table (
  request_id uuid,
  member_id uuid,
  selfie_path text,
  submitted_at timestamptz,
  member_username text,
  member_display_name text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  return query
    select v.id, v.user_id, v.selfie_path, v.submitted_at,
           p.username, p.display_name
    from public.verification_requests v
    left join public.profiles p on p.id = v.user_id
    where v.status = 'pending'
    order by v.submitted_at asc;
end;
$$;
revoke all on function public.admin_list_verification_requests() from public, anon;
grant execute on function public.admin_list_verification_requests() to authenticated;

create or replace function public.admin_review_verification_request(
  p_request_id uuid,
  p_decision text,
  p_review_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'Decision must be approved or rejected';
  end if;
  if p_review_note is not null and length(p_review_note) > 500 then
    raise exception 'Review note is too long';
  end if;

  update public.verification_requests
     set status = p_decision,
         reviewed_at = now(),
         reviewer_id = (select auth.uid()),
         review_note = nullif(trim(p_review_note), '')
   where id = p_request_id and status = 'pending'
   returning user_id into v_user_id;

  if v_user_id is null then
    raise exception 'Pending verification request not found';
  end if;

  update public.profiles
     set is_verified = (p_decision = 'approved'),
         updated_at = now()
   where id = v_user_id;
end;
$$;
revoke all on function public.admin_review_verification_request(uuid, text, text) from public, anon;
grant execute on function public.admin_review_verification_request(uuid, text, text) to authenticated;

drop policy if exists "Amora admins can read verification selfies" on storage.objects;
create policy "Amora admins can read verification selfies"
on storage.objects for select to authenticated
using (
  bucket_id = 'verification-selfies'
  and public.is_amora_admin()
);

-- Prevent members from changing their own verified badge directly through the profiles API.
create or replace function public.protect_profile_verified_flag()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.is_verified is distinct from old.is_verified
     and (select auth.uid()) is not null
     and not public.is_amora_admin() then
    raise exception 'Only Amora administrators can change verification status'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists protect_profile_verified_flag on public.profiles;
create trigger protect_profile_verified_flag
before update of is_verified on public.profiles
for each row execute function public.protect_profile_verified_flag();

commit;

-- Provision the first administrator manually through the trusted Supabase SQL editor:
-- insert into public.amora_admins (user_id) values ('YOUR_AUTH_USER_UUID');
-- Never expose this table or allow members to grant themselves administrator access.
