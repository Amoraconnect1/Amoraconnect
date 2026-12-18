-- AmoraConnect production compatibility candidate 01/07 — DRAFT, STAGING ONLY.
-- Source migrations 01–12 of the 80 post-baseline migrations, exact source order.
-- Core schema snapshot intentionally excluded; this is not approved for production.
-- SOURCE: supabase/migrations/20261214204311_identity_verification.sql
-- SHA: 25e05c65377ee311e6a7a137a61774fea8eadd4c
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


-- SOURCE: supabase/migrations/20261214204316_identity_verification_admin_review.sql
-- SHA: 40ea3142eacb4c2b1fc8e4f1ea38c2fb15b05c02
-- AmoraConnect: secure administrator review for identity verification.
-- Apply only to a separate development database first. Never apply during pre-launch to production.
begin;

create table if not exists public.amora_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.amora_admins enable row level security;
revoke all on public.amora_admins from public, anon, authenticated, service_role;

-- Keep the table lookup inside the non-exposed schema. The public RPC is an
-- invoker wrapper, so the Data API never exposes a public SECURITY DEFINER
-- administrator predicate.
create or replace function private.is_amora_admin()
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
revoke all on function private.is_amora_admin() from public, anon, service_role;
grant usage on schema private to authenticated;
grant execute on function private.is_amora_admin() to authenticated;

create or replace function public.is_amora_admin()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select private.is_amora_admin();
$$;
revoke all on function public.is_amora_admin() from public, anon, service_role;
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


-- SOURCE: supabase/migrations/20261214204321_lock_verification_member_updates.sql
-- SHA: 46d7584d1dfe87cb23498c5d2574268ed454bf1f
-- AmoraConnect: close member-side verification status mutation loopholes.
-- Apply only to a separate development database during pre-launch.
begin;

-- Members may submit and read their own request, but cannot update review fields.
revoke update on table public.verification_requests from anon, authenticated;

-- A rejected request can be removed by its owner so they can submit a fresh request.
grant delete on table public.verification_requests to authenticated;
drop policy if exists "Members can delete their rejected verification request" on public.verification_requests;
create policy "Members can delete their rejected verification request"
on public.verification_requests for delete to authenticated
using (auth.uid() = user_id and status = 'rejected');

-- The privileged review RPC remains the only path for approve/reject decisions.
-- The profiles trigger continues to prevent members changing profiles.is_verified.
commit;


-- SOURCE: supabase/migrations/20261214204326_phone_and_risk_signals.sql
-- SHA: da6f6353fccfc7a9dd13df9bd5c74ea3e900ee62
-- AmoraConnect: phone verification display uses Supabase Auth phone_confirmed_at;
-- suspicious-account signals are generated from member reports for human review.
-- Apply only to a separate development database during pre-launch.
begin;

create table if not exists public.amora_risk_flags (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references auth.users(id) on delete cascade,
  signal_code text not null check (signal_code in ('underage_report','multiple_independent_reports')),
  severity text not null check (severity in ('medium','high')),
  report_count integer not null default 1 check (report_count > 0),
  signal_summary text not null,
  status text not null default 'open' check (status in ('open','reviewed','action_required')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewer_id uuid references auth.users(id) on delete set null,
  review_note text
);

create unique index if not exists amora_one_open_risk_signal_per_member
on public.amora_risk_flags(member_id, signal_code) where status = 'open';
create index if not exists amora_risk_flags_open_recent
on public.amora_risk_flags(status, created_at desc);
alter table public.amora_risk_flags enable row level security;
revoke all on public.amora_risk_flags from anon, authenticated;

create or replace function public.capture_amora_report_risk_signal()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_distinct_reporters integer;
  v_signal text;
  v_severity text;
  v_summary text;
begin
  select count(distinct r.reporter_id)::integer into v_distinct_reporters
  from public.member_reports r
  where r.reported_user_id = new.reported_user_id
    and r.created_at >= now() - interval '24 hours';

  if new.reason = 'underage' then
    v_signal := 'underage_report';
    v_severity := 'high';
    v_summary := 'An underage concern was reported. A moderator must assess it promptly.';
  elsif v_distinct_reporters >= 3 then
    v_signal := 'multiple_independent_reports';
    v_severity := case when v_distinct_reporters >= 5 then 'high' else 'medium' end;
    v_summary := v_distinct_reporters::text || ' distinct members reported this account within 24 hours. Review the reports before taking action.';
  else
    return new;
  end if;

  insert into public.amora_risk_flags(member_id, signal_code, severity, report_count, signal_summary)
  values (new.reported_user_id, v_signal, v_severity, greatest(v_distinct_reporters, 1), v_summary)
  on conflict (member_id, signal_code) where status = 'open'
  do update set report_count = excluded.report_count,
                severity = excluded.severity,
                signal_summary = excluded.signal_summary;
  return new;
end;
$$;
revoke all on function public.capture_amora_report_risk_signal() from public, anon, authenticated;

drop trigger if exists amora_capture_report_risk_signal on public.member_reports;
create trigger amora_capture_report_risk_signal
after insert on public.member_reports
for each row execute function public.capture_amora_report_risk_signal();

create or replace function public.admin_list_risk_flags()
returns table(flag_id uuid, member_id uuid, username text, display_name text, signal_code text, signal_label text, severity text, report_count integer, signal_summary text, created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode = '42501'; end if;
  return query
  select f.id, f.member_id, p.username, p.display_name, f.signal_code,
    case f.signal_code when 'underage_report' then 'Underage safety concern' else 'Multiple independent reports' end,
    f.severity, f.report_count, f.signal_summary, f.created_at
  from public.amora_risk_flags f
  left join public.profiles p on p.id = f.member_id
  where f.status = 'open'
  order by case f.severity when 'high' then 0 else 1 end, f.created_at asc;
end;
$$;
revoke all on function public.admin_list_risk_flags() from public, anon;
grant execute on function public.admin_list_risk_flags() to authenticated;

create or replace function public.admin_review_risk_flag(p_flag_id uuid, p_decision text, p_review_note text default null)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode = '42501'; end if;
  if p_decision not in ('reviewed','action_required') then raise exception 'Invalid review decision'; end if;
  if p_review_note is not null and length(p_review_note) > 500 then raise exception 'Review note is too long'; end if;
  update public.amora_risk_flags set status = p_decision, reviewed_at = now(), reviewer_id = (select auth.uid()), review_note = nullif(trim(p_review_note),'')
  where id = p_flag_id and status = 'open';
  if not found then raise exception 'Open risk signal not found'; end if;
end;
$$;
revoke all on function public.admin_review_risk_flag(uuid,text,text) from public, anon;
grant execute on function public.admin_review_risk_flag(uuid,text,text) to authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204333_compatibility_matching.sql
-- SHA: 755953e12a922c00952248ada36e9ceff7b0c3d5
-- AmoraConnect: compatibility profiles and private recommendation scoring.
-- Apply only to a separate development database during pre-launch.
begin;

create table if not exists public.member_match_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  relationship_intention text check (relationship_intention in ('serious','casual','both')),
  preferred_intentions text[] not null default array['serious','casual']::text[],
  interests text[] not null default '{}'::text[],
  lifestyle_tags text[] not null default '{}'::text[],
  personality_answers jsonb not null default '{}'::jsonb,
  gender text check (gender in ('male','female','nonbinary')),
  birth_date date,
  preferred_genders text[] not null default array['male','female','nonbinary']::text[],
  updated_at timestamptz not null default now(),
  constraint member_match_intentions_valid check (preferred_intentions <@ array['serious','casual']::text[]),
  constraint member_match_interests_limit check (cardinality(interests) <= 12),
  constraint member_match_lifestyle_limit check (cardinality(lifestyle_tags) <= 8),
  constraint member_match_answers_object check (jsonb_typeof(personality_answers) = 'object'),
  constraint member_match_gender_preferences_valid check (preferred_genders <@ array['male','female','nonbinary']::text[]),
  constraint member_match_birthdate_adult check (birth_date is null or birth_date <= current_date - interval '18 years')
);

-- The authoritative DOB is private_user_details.date_of_birth. Keep the
-- recommendation helper's duplicate birth_date synchronized and prevent members
-- from spoofing their age through the editable match-preferences row.
create or replace function private.sync_member_match_profile_birth_date()
returns trigger
language plpgsql
security definer
set search_path = ''
as $sync_birth_date$
begin
  insert into public.member_match_profiles(user_id, birth_date)
  values (new.user_id, new.date_of_birth)
  on conflict (user_id) do update
    set birth_date = excluded.birth_date,
        updated_at = now();
  return new;
end;
$sync_birth_date$;

drop trigger if exists sync_member_match_profile_birth_date on public.private_user_details;
create trigger sync_member_match_profile_birth_date
after insert or update of date_of_birth on public.private_user_details
for each row execute function private.sync_member_match_profile_birth_date();

revoke all on function private.sync_member_match_profile_birth_date() from public, anon, authenticated, service_role;

create or replace function public.protect_member_match_profile_birth_date()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $protect_birth_date$
declare
  v_birth_date date;
begin
  if (select auth.uid()) is null then
    return new;
  end if;
  if new.user_id <> (select auth.uid()) then
    raise exception 'You can only update your own dating preferences.' using errcode='42501';
  end if;

  select d.date_of_birth into v_birth_date
  from public.private_user_details d
  where d.user_id = (select auth.uid());

  if v_birth_date is null then
    raise exception 'Your verified date of birth is required before saving dating preferences.';
  end if;
  new.birth_date := v_birth_date;
  return new;
end;
$protect_birth_date$;

drop trigger if exists protect_member_match_profile_birth_date on public.member_match_profiles;
create trigger protect_member_match_profile_birth_date
before insert or update of user_id, birth_date on public.member_match_profiles
for each row execute function public.protect_member_match_profile_birth_date();

revoke all on function public.protect_member_match_profile_birth_date() from public, anon, authenticated, service_role;

-- Backfill existing accounts without changing their private DOB.
insert into public.member_match_profiles(user_id, birth_date)
select d.user_id, d.date_of_birth
from public.private_user_details d
on conflict (user_id) do update
  set birth_date = excluded.birth_date,
      updated_at = now();

alter table public.member_match_profiles enable row level security;
revoke all on public.member_match_profiles from anon, authenticated;
grant select, insert, update, delete on public.member_match_profiles to authenticated;
drop policy if exists "Members manage their own match profile" on public.member_match_profiles;
create policy "Members manage their own match profile"
on public.member_match_profiles for all to authenticated
using (auth.uid() = user_id) with check (auth.uid() = user_id);

create or replace function public.get_amora_recommendations()
returns table (
  id uuid, username text, display_name text, bio text, avatar_url text, country text, is_verified boolean,
  compatibility_score integer, shared_interests text[], match_reasons text[], is_daily_pick boolean,
  gender text, age integer
)
language sql stable security definer set search_path = ''
as $$
with me as (
  select * from public.member_match_profiles where user_id = (select auth.uid())
), candidates as (
  select p.id, p.username, p.display_name, p.bio, p.avatar_url, p.country, p.is_verified,
         coalesce(m.interests, '{}'::text[]) as interests,
         coalesce(m.lifestyle_tags, '{}'::text[]) as lifestyle_tags,
         coalesce(m.personality_answers, '{}'::jsonb) as personality_answers,
         m.gender,
         case when m.birth_date is null then null else extract(year from age(current_date, m.birth_date))::integer end as age,
         m.relationship_intention,
         m.preferred_intentions
  from public.profiles p
  left join public.member_match_profiles m on m.user_id = p.id
  cross join me
  where p.id <> (select auth.uid())
    and p.is_discoverable = true
    and p.visibility in ('public','members')
    and (m.gender is null or m.gender = any(me.preferred_genders))
    and (me.gender is null or m.preferred_genders is null or me.gender = any(m.preferred_genders))
    and not exists (select 1 from public.profile_likes l where l.from_user_id = (select auth.uid()) and l.to_user_id = p.id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = p.id)
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = (select auth.uid()) and b.blocked_user_id = p.id) or (b.blocker_id = p.id and b.blocked_user_id = (select auth.uid())))
    and (
      m.relationship_intention is null
      or (m.relationship_intention = 'both' and (m.preferred_intentions is null or m.preferred_intentions && me.preferred_intentions))
      or (m.relationship_intention <> 'both' and m.relationship_intention = any(me.preferred_intentions))
    )
    and (
      me.relationship_intention is null
      or (me.relationship_intention = 'both' and (m.preferred_intentions is null or me.preferred_intentions && m.preferred_intentions))
      or (me.relationship_intention <> 'both' and (m.preferred_intentions is null or me.relationship_intention = any(m.preferred_intentions)))
    )
), metrics as (
  select c.*,
    (select count(*)::numeric from (select unnest(c.interests) intersect select unnest(me.interests)) s) as shared_count,
    (select count(*)::numeric from (select unnest(c.interests) union select unnest(me.interests)) s) as interest_union,
    (select count(*)::numeric from jsonb_object_keys(me.personality_answers) as q(key) where c.personality_answers ? q.key) as personality_common,
    (select count(*)::numeric from jsonb_object_keys(me.personality_answers) as q(key) where c.personality_answers ? q.key and c.personality_answers->>q.key = me.personality_answers->>q.key) as personality_same,
    (select count(*)::numeric from (select unnest(c.lifestyle_tags) intersect select unnest(me.lifestyle_tags)) s) as lifestyle_shared,
    (select count(*)::numeric from (select unnest(c.lifestyle_tags) union select unnest(me.lifestyle_tags)) s) as lifestyle_union,
    case when me.relationship_intention is null or c.relationship_intention is null then null
         when me.relationship_intention = 'both' or c.relationship_intention = 'both' then 100
         else 100 end as intention_score,
    array(select unnest(c.interests) intersect select unnest(me.interests)) as common_interests
  from candidates c cross join me
), scored as (
  select m.*,
    round(
      coalesce((shared_count / nullif(interest_union,0))*100,0)*0.40 +
      coalesce((personality_same / nullif(personality_common,0))*100,0)*0.30 +
      coalesce((lifestyle_shared / nullif(lifestyle_union,0))*100,0)*0.15 +
      coalesce(intention_score,0)*0.15
    )::integer as score,
    array_remove(array[
      case when interest_union > 0 and shared_count > 0 then 'Shared interests' end,
      case when personality_common > 0 and personality_same > 0 then 'Similar personality' end,
      case when lifestyle_union > 0 and lifestyle_shared > 0 then 'Similar lifestyle' end,
      case when intention_score is not null then 'Compatible dating intentions' end
    ], null)::text[] as reasons
  from metrics m
), ranked as (
  select s.*, row_number() over(order by coalesce(s.score,0) desc, md5(s.id::text || current_date::text || (select auth.uid())::text)) as recommendation_rank
  from scored s
)
select r.id, r.username, r.display_name, r.bio, r.avatar_url, r.country, r.is_verified,
       coalesce(r.score,0), coalesce(r.common_interests,'{}'::text[]), coalesce(r.reasons,'{}'::text[]), r.recommendation_rank <= 5, r.gender, r.age
from ranked r
order by coalesce(r.score,0) desc, r.recommendation_rank;
$$;
revoke all on function public.get_amora_recommendations() from public, anon;
grant execute on function public.get_amora_recommendations() to authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204415_advanced_discover.sql
-- SHA: b98783f0a8b31d4de4e1929fe50ad886f3a3948b
-- Advanced Discover tools for AmoraConnect. Apply only to the separate development database.
begin;

create table if not exists public.profile_super_likes (
  id uuid primary key default gen_random_uuid(),
  from_user_id uuid not null references auth.users(id) on delete cascade,
  to_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint profile_super_likes_not_self check (from_user_id <> to_user_id),
  constraint profile_super_likes_once unique (from_user_id,to_user_id)
);
alter table public.profile_super_likes enable row level security;
revoke all on public.profile_super_likes from anon;
grant select, insert on public.profile_super_likes to authenticated;
drop policy if exists "Members can send super likes" on public.profile_super_likes;
create policy "Members can send super likes" on public.profile_super_likes for insert to authenticated
with check (auth.uid() = from_user_id and exists (select 1 from public.profiles p where p.id = to_user_id and p.is_discoverable = true and p.visibility in ('public','members')));
drop policy if exists "Members can view super likes involving them" on public.profile_super_likes;
create policy "Members can view super likes involving them" on public.profile_super_likes for select to authenticated
using (auth.uid() = from_user_id or auth.uid() = to_user_id);

drop policy if exists "Members can undo their own passes" on public.profile_passes;
create policy "Members can undo their own passes" on public.profile_passes for delete to authenticated
using (auth.uid() = from_user_id);

create or replace function public.undo_last_amora_pass()
returns boolean language plpgsql security definer set search_path = ''
as $$
declare removed_id uuid;
begin
  delete from public.profile_passes p
  where p.id = (
    select id from public.profile_passes
    where from_user_id = (select auth.uid())
    order by created_at desc, id desc limit 1
  ) returning p.id into removed_id;
  return removed_id is not null;
end;
$$;
revoke all on function public.undo_last_amora_pass() from public, anon;
grant execute on function public.undo_last_amora_pass() to authenticated;

create or replace function public.get_amora_likes_received()
returns table (id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.display_name, p.username, p.avatar_url, p.country,
         (s.id is not null) as is_super_like, l.created_at
  from public.profile_likes l
  join public.profiles p on p.id = l.from_user_id
  left join public.profile_super_likes s on s.from_user_id = l.from_user_id and s.to_user_id = l.to_user_id
  where l.to_user_id = (select auth.uid())
    and p.is_discoverable = true and p.visibility in ('public','members')
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = l.from_user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.from_user_id))
  order by l.created_at desc limit 50;
$$;
revoke all on function public.get_amora_likes_received() from public, anon;
grant execute on function public.get_amora_likes_received() to authenticated;

create table if not exists public.member_discovery_locations (
  user_id uuid primary key references auth.users(id) on delete cascade,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  share_approximate boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.member_discovery_locations enable row level security;
revoke all on public.member_discovery_locations from anon, authenticated;
grant select, insert, update, delete on public.member_discovery_locations to authenticated;
drop policy if exists "Members manage own discovery location" on public.member_discovery_locations;
create policy "Members manage own discovery location" on public.member_discovery_locations
for all to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

create or replace function public.save_amora_discovery_location(p_latitude double precision, p_longitude double precision, p_share_approximate boolean default false)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if p_latitude is null or p_longitude is null or p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
    raise exception 'Invalid location coordinates';
  end if;
  insert into public.member_discovery_locations(user_id, latitude, longitude, share_approximate, updated_at)
  values ((select auth.uid()), p_latitude, p_longitude, coalesce(p_share_approximate,false), now())
  on conflict (user_id) do update set latitude = excluded.latitude, longitude = excluded.longitude,
    share_approximate = excluded.share_approximate, updated_at = now();
end;
$$;
revoke all on function public.save_amora_discovery_location(double precision,double precision,boolean) from public, anon;
grant execute on function public.save_amora_discovery_location(double precision,double precision,boolean) to authenticated;

create or replace function public.set_amora_nearby_sharing(p_share boolean)
returns void language sql security definer set search_path = ''
as $$
  update public.member_discovery_locations
  set share_approximate = coalesce(p_share,false), updated_at = now()
  where user_id = (select auth.uid());
$$;
revoke all on function public.set_amora_nearby_sharing(boolean) from public, anon;
grant execute on function public.set_amora_nearby_sharing(boolean) to authenticated;

create or replace function public.get_amora_nearby(p_radius_km integer default 50)
returns table(id uuid, display_name text, username text, avatar_url text, country text, distance_km integer)
language sql stable security definer set search_path = ''
as $$
  with mine as (
    select latitude, longitude from public.member_discovery_locations where user_id = (select auth.uid())
  ), distances as (
    select p.id, p.display_name, p.username, p.avatar_url, p.country,
      6371 * 2 * asin(sqrt(
        power(sin(radians(l.latitude - mine.latitude) / 2), 2) +
        cos(radians(mine.latitude)) * cos(radians(l.latitude)) *
        power(sin(radians(l.longitude - mine.longitude) / 2), 2)
      )) as exact_distance
    from mine
    join public.member_discovery_locations l on l.share_approximate = true and l.user_id <> (select auth.uid())
    join public.profiles p on p.id = l.user_id and p.is_discoverable = true and p.visibility in ('public','members')
    where not exists (select 1 from public.user_blocks b where (b.blocker_id = l.user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.user_id))
      and not exists (select 1 from public.profile_likes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
      and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
  )
  select d.id, d.display_name, d.username, d.avatar_url, d.country,
         (round(d.exact_distance / 5.0) * 5)::integer
  from distances d
  where d.exact_distance <= greatest(1, least(coalesce(p_radius_km,50),200))
  order by d.exact_distance asc limit 50;
$$;
revoke all on function public.get_amora_nearby(integer) from public, anon;
grant execute on function public.get_amora_nearby(integer) to authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204422_advanced_messaging.sql
-- SHA: b001f062a5564a806e8ed2cf2778bf8c1bdb6b54
-- Advanced private messaging for AmoraConnect.
-- Stage this migration on the pre-launch branch; do not apply to production.
begin;

alter table public.messages
  add column if not exists message_type text not null default 'text',
  add column if not exists media_path text,
  add column if not exists media_mime_type text,
  add column if not exists duration_seconds integer;

alter table public.messages
  drop constraint if exists messages_message_type_check;
alter table public.messages
  add constraint messages_message_type_check
  check (message_type in ('text','image','video','voice'));

alter table public.messages
  drop constraint if exists messages_media_path_type_check;
alter table public.messages
  add constraint messages_media_path_type_check
  check (
    (message_type = 'text' and media_path is null and duration_seconds is null)
    or
    (message_type in ('image','video','voice') and media_path is not null
      and (duration_seconds is null or duration_seconds between 1 and 120))
  );

create index if not exists messages_conversation_created_idx
  on public.messages(conversation_id, created_at);

create table if not exists public.message_reactions (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  emoji text not null check (emoji in ('❤️','😂','👍','😍')),
  created_at timestamptz not null default now(),
  constraint message_reactions_once unique(message_id,user_id,emoji)
);
alter table public.message_reactions enable row level security;
revoke all on public.message_reactions from anon;
grant select, insert, delete on public.message_reactions to authenticated;

drop policy if exists "Matched members can view message reactions" on public.message_reactions;
create policy "Matched members can view message reactions"
on public.message_reactions for select to authenticated
using (exists (
  select 1 from public.messages msg
  join public.conversations c on c.id = msg.conversation_id
  join public.matches m on m.id = c.match_id
  where msg.id = message_reactions.message_id
    and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
    and not public.are_users_blocked(m.user_a,m.user_b)
));

drop policy if exists "Matched members can add their own reactions" on public.message_reactions;
create policy "Matched members can add their own reactions"
on public.message_reactions for insert to authenticated
with check (
  user_id = (select auth.uid()) and exists (
    select 1 from public.messages msg
    join public.conversations c on c.id = msg.conversation_id
    join public.matches m on m.id = c.match_id
    where msg.id = message_reactions.message_id
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Members can remove their own reactions" on public.message_reactions;
create policy "Members can remove their own reactions"
on public.message_reactions for delete to authenticated
using (user_id = (select auth.uid()));

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values (
  'chat-media','chat-media',false,20971520,
  array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/webm','video/quicktime','audio/webm','audio/mp4','audio/m4a','audio/ogg']
)
on conflict (id) do nothing;

drop policy if exists "Matched members can upload chat media" on storage.objects;
create policy "Matched members can upload chat media"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'chat-media'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = (storage.foldername(name))[1]
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Matched members can view chat media" on storage.objects;
create policy "Matched members can view chat media"
on storage.objects for select to authenticated
using (
  bucket_id = 'chat-media'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = (storage.foldername(name))[1]
      and (storage.foldername(name))[2] in (m.user_a::text,m.user_b::text)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Members can delete their own chat uploads" on storage.objects;
create policy "Members can delete their own chat uploads"
on storage.objects for delete to authenticated
using (
  bucket_id = 'chat-media'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = (storage.foldername(name))[1]
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

commit;


-- GIFs, built-in stickers and optional read receipts.
begin;
alter table public.messages add column if not exists read_at timestamptz;
alter table public.messages drop constraint if exists messages_message_type_check;
alter table public.messages add constraint messages_message_type_check
  check (message_type in ('text','image','video','voice','sticker'));
alter table public.messages drop constraint if exists messages_media_path_type_check;
alter table public.messages add constraint messages_media_path_type_check
  check (
    (message_type in ('text','sticker') and media_path is null and duration_seconds is null)
    or
    (message_type in ('image','video','voice') and media_path is not null
      and (duration_seconds is null or duration_seconds between 1 and 120))
  );

-- Production's legacy messages_body_check requires a non-empty body for every
-- row. The current client deliberately sends body='' for attachment-only
-- image/video/voice messages, so preserve the 5000-character ceiling while
-- requiring non-empty text only for text messages.
alter table public.messages
  drop constraint if exists messages_body_check;
alter table public.messages
  add constraint messages_body_check
  check (
    char_length(btrim(body)) <= 5000
    and (message_type <> 'text' or char_length(btrim(body)) >= 1)
  );

create table if not exists public.member_message_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  share_read_receipts boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table public.member_message_preferences enable row level security;
revoke all on public.member_message_preferences from anon;
grant select, insert, update on public.member_message_preferences to authenticated;

drop policy if exists "Members manage their own message preferences" on public.member_message_preferences;
create policy "Members manage their own message preferences"
on public.member_message_preferences for all to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create or replace function public.mark_amora_conversation_read(p_conversation_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  changed_count integer := 0;
  member_a uuid;
  member_b uuid;
begin
  select m.user_a,m.user_b into member_a,member_b
  from public.conversations c
  join public.matches m on m.id = c.match_id
  where c.id = p_conversation_id;

  if member_a is null or not ((select auth.uid()) = member_a or (select auth.uid()) = member_b)
     or public.are_users_blocked(member_a,member_b) then
    raise exception 'Conversation not available';
  end if;

  if coalesce((
    select pref.share_read_receipts
    from public.member_message_preferences pref
    where pref.user_id = (select auth.uid())
  ),true) then
    update public.messages
    set read_at = now()
    where conversation_id = p_conversation_id
      and sender_id <> (select auth.uid())
      and read_at is null;
    get diagnostics changed_count = row_count;
  end if;

  return changed_count;
end;
$$;
revoke all on function public.mark_amora_conversation_read(uuid) from public,anon;
grant execute on function public.mark_amora_conversation_read(uuid) to authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204427_voice_video_calls.sql
-- SHA: 2443ad4d8371b331eeac24c460e2583fb448825a
-- Voice/video call signaling for matched Amora conversations.
-- Audio/video media is peer-to-peer; Realtime carries ephemeral SDP and ICE signals only.
-- Stage on amora-prelaunch. Do not apply to production before launch approval.
begin;

drop policy if exists "Matched members can receive Amora call signals" on realtime.messages;
create policy "Matched members can receive Amora call signals"
on realtime.messages for select to authenticated
using (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-call'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

drop policy if exists "Matched members can send Amora call signals" on realtime.messages;
create policy "Matched members can send Amora call signals"
on realtime.messages for insert to authenticated
with check (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-call'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

commit;

-- The existing chat typing and message-change topics are also private.
begin;

drop policy if exists "Matched members can receive Amora typing signals" on realtime.messages;
create policy "Matched members can receive Amora typing signals"
on realtime.messages for select to authenticated
using (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'typing'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

drop policy if exists "Matched members can send Amora typing signals" on realtime.messages;
create policy "Matched members can send Amora typing signals"
on realtime.messages for insert to authenticated
with check (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'typing'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

drop policy if exists "Matched members can join Amora message update topics" on realtime.messages;
create policy "Matched members can join Amora message update topics"
on realtime.messages for select to authenticated
using (
  split_part(realtime.topic(), ':', 1) = 'messages'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

commit;


-- SOURCE: supabase/migrations/20261214204434_better_profiles.sql
-- SHA: 60339b2e44fa24bd91a3cc22388da0c1bcb5e5d4
-- AmoraConnect Better Profiles. Public-facing details are isolated from private matching data.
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
 constraint member_public_languages_limit check(cardinality(languages)<=10),
 constraint member_public_prompt_one_answer_limit check(char_length(prompt_one_answer)<=180),
 constraint member_public_prompt_two_answer_limit check(char_length(prompt_two_answer)<=180)
);
alter table public.member_profile_public_details enable row level security;
revoke all on public.member_profile_public_details from anon,authenticated;
grant select,insert,update on public.member_profile_public_details to authenticated;
drop policy if exists "Members view visible public profile details" on public.member_profile_public_details;
create policy "Members view visible public profile details" on public.member_profile_public_details for select to authenticated
using(user_id=(select auth.uid()) or exists(select 1 from public.profiles p where p.id=user_id and p.is_discoverable=true and p.visibility in ('public','members')));
drop policy if exists "Members insert own public profile details" on public.member_profile_public_details;
create policy "Members insert own public profile details" on public.member_profile_public_details for insert to authenticated with check(user_id=(select auth.uid()));
drop policy if exists "Members update own public profile details" on public.member_profile_public_details;
create policy "Members update own public profile details" on public.member_profile_public_details for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));

create table if not exists public.member_profile_gallery (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 storage_path text not null unique,
 public_url text,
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
values('profile-media','profile-media',false,10485760,array['image/jpeg','image/png','image/webp','audio/webm','audio/ogg','audio/mpeg','audio/mp4'])
on conflict(id) do update set public=false,file_size_limit=10485760,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "Amora profile media upload own folder" on storage.objects;
create policy "Amora profile media upload own folder" on storage.objects for insert to authenticated
with check(bucket_id='profile-media' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Amora profile media delete own folder" on storage.objects;
create policy "Amora profile media delete own folder" on storage.objects for delete to authenticated
using(bucket_id='profile-media' and (storage.foldername(name))[1]=(select auth.uid())::text);
commit;


-- SOURCE: supabase/migrations/20261214204439_safety_tools.sql
-- SHA: 9dd7807a23fb0a7bc6b9fc54d8d47f8c01c0f3c1
-- AmoraConnect personal safety: private emergency contact and date check-in plans.
-- These records are visible only to their owner; sharing happens only through the device share sheet.
begin;
create table if not exists public.member_safety_settings (
 user_id uuid primary key references auth.users(id) on delete cascade,
 emergency_contact_name text not null,
 emergency_contact_phone text not null,
 updated_at timestamptz not null default now(),
 constraint emergency_contact_name_length check(char_length(emergency_contact_name) between 1 and 80),
 constraint emergency_contact_phone_e164 check(emergency_contact_phone ~ '^\+[1-9][0-9]{7,14}$')
);
alter table public.member_safety_settings enable row level security;
revoke all on public.member_safety_settings from anon,authenticated;
grant select,insert,update on public.member_safety_settings to authenticated;
drop policy if exists "Members manage their own safety contact" on public.member_safety_settings;
create policy "Members manage their own safety contact" on public.member_safety_settings
for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));

create table if not exists public.member_date_plans (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 person_name text,
 venue text not null,
 starts_at timestamptz not null,
 checkin_due_at timestamptz not null,
 status text not null default 'active' check(status in ('active','checked_in','closed')),
 checked_in_at timestamptz,
 created_at timestamptz not null default now(),
 constraint member_date_plan_future_checkin check(checkin_due_at > starts_at),
 constraint member_date_plan_venue_length check(char_length(venue) between 1 and 160),
 constraint member_date_plan_person_length check(person_name is null or char_length(person_name)<=80)
);
create index if not exists member_date_plans_owner_recent_idx on public.member_date_plans(user_id,created_at desc);
alter table public.member_date_plans enable row level security;
revoke all on public.member_date_plans from anon,authenticated;
grant select,insert,update on public.member_date_plans to authenticated;
drop policy if exists "Members manage their own date plans" on public.member_date_plans;
create policy "Members manage their own date plans" on public.member_date_plans
for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
commit;


-- SOURCE: supabase/migrations/20261214204445_blocked_members_unmatching.sql
-- SHA: b2fb315ed2ac73530e64e3c11dbfb4656134426b
-- AmoraConnect: member-controlled blocks and secure unmatching.
-- Keep on pre-launch branch; apply only to a separate development database.
begin;

create or replace function public.unmatch_amora_member(p_match_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  removed_match_id uuid;
  current_user_id uuid := (select auth.uid());
begin
  if current_user_id is null then
    raise exception 'Authentication required';
  end if;

  delete from public.profile_likes l
  where (l.from_user_id = current_user_id and l.to_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  )) or (l.to_user_id = current_user_id and l.from_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  ));

  delete from public.matches m
  where m.id = p_match_id
    and (m.user_a = current_user_id or m.user_b = current_user_id)
  returning m.id into removed_match_id;

  return removed_match_id is not null;
end;
$$;
revoke all on function public.unmatch_amora_member(uuid) from public, anon;
grant execute on function public.unmatch_amora_member(uuid) to authenticated;

create or replace function public.remove_match_after_block()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.profile_likes l
  where (l.from_user_id = new.blocker_id and l.to_user_id = new.blocked_user_id)
     or (l.from_user_id = new.blocked_user_id and l.to_user_id = new.blocker_id);

  delete from public.matches m
  where (m.user_a = new.blocker_id and m.user_b = new.blocked_user_id)
     or (m.user_a = new.blocked_user_id and m.user_b = new.blocker_id);

  return new;
end;
$$;
drop trigger if exists user_blocks_remove_existing_match on public.user_blocks;
create trigger user_blocks_remove_existing_match
after insert on public.user_blocks
for each row execute function public.remove_match_after_block();

commit;


-- SOURCE: supabase/migrations/20261214204449_member_report_moderation.sql
-- SHA: 39e924f950db9664b246aa0783f2e1b9b37fce69
-- AmoraConnect member report moderation centre.
-- Apply only to a separate development database before any production rollout.
begin;

alter table public.member_reports
  add column if not exists reviewed_by uuid references auth.users(id) on delete set null,
  add column if not exists review_note text;

alter table public.member_reports
  drop constraint if exists member_reports_review_note_check;
alter table public.member_reports
  add constraint member_reports_review_note_check
  check (review_note is null or char_length(review_note) <= 500);

create or replace function public.admin_list_member_reports()
returns table(
  report_id uuid,
  reported_user_id uuid,
  reported_username text,
  reported_display_name text,
  reporter_username text,
  reporter_display_name text,
  reason text,
  details text,
  status text,
  created_at timestamptz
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
  select r.id, r.reported_user_id, reported.username, reported.display_name,
         reporter.username, reporter.display_name, r.reason, r.details, r.status, r.created_at
  from public.member_reports r
  left join public.profiles reported on reported.id = r.reported_user_id
  left join public.profiles reporter on reporter.id = r.reporter_id
  where r.status in ('pending','reviewing')
  order by r.created_at asc;
end;
$$;
revoke all on function public.admin_list_member_reports() from public, anon;
grant execute on function public.admin_list_member_reports() to authenticated;

create or replace function public.admin_review_member_report(
  p_report_id uuid,
  p_status text,
  p_review_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if p_status not in ('reviewing','resolved','dismissed') then
    raise exception 'Invalid report decision';
  end if;
  if p_review_note is not null and char_length(p_review_note) > 500 then
    raise exception 'Review note is too long';
  end if;

  update public.member_reports
  set status = p_status,
      reviewed_at = case when p_status in ('resolved','dismissed') then now() else reviewed_at end,
      reviewed_by = (select auth.uid()),
      review_note = nullif(trim(p_review_note), '')
  where id = p_report_id and status in ('pending','reviewing');

  if not found then
    raise exception 'Pending report not found';
  end if;
end;
$$;
revoke all on function public.admin_review_member_report(uuid,text,text) from public, anon;
grant execute on function public.admin_review_member_report(uuid,text,text) to authenticated;

-- The member report form writes through the authenticated client. RLS limits
-- reads to the reporter and inserts to reports created by that reporter.
revoke all on public.member_reports from anon;
revoke truncate, references, trigger on public.member_reports from authenticated;
grant select, insert on public.member_reports to authenticated;

commit;
