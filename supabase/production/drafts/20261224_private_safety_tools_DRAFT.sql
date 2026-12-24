-- AMORA GROUP 1 — PRIVATE PERSONAL SAFETY TOOLS
-- DRAFT ONLY. Apply only after isolated RLS tests and release approval.
-- Stores emergency contact and date-plan details. No automatic notifications
-- are sent by this schema; sharing remains an explicit client device action.

begin;

create table if not exists public.member_safety_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  emergency_contact_name text not null,
  emergency_contact_phone text not null,
  updated_at timestamptz not null default now(),
  constraint emergency_contact_name_length
    check (char_length(emergency_contact_name) between 1 and 80),
  constraint emergency_contact_phone_e164
    check (emergency_contact_phone ~ '^[+][1-9][0-9]{7,14}$')
);
alter table public.member_safety_settings enable row level security;
revoke all on public.member_safety_settings from anon, authenticated;
grant select, insert, update on public.member_safety_settings to authenticated;
drop policy if exists "Members manage their own safety contact" on public.member_safety_settings;
create policy "Members manage their own safety contact"
on public.member_safety_settings for all to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create table if not exists public.member_date_plans (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  person_name text,
  venue text not null,
  starts_at timestamptz not null,
  checkin_due_at timestamptz not null,
  status text not null default 'active'
    check (status in ('active','checked_in','closed')),
  checked_in_at timestamptz,
  created_at timestamptz not null default now(),
  constraint member_date_plan_future_checkin check (checkin_due_at > starts_at),
  constraint member_date_plan_venue_length check (char_length(venue) between 1 and 160),
  constraint member_date_plan_person_length check (person_name is null or char_length(person_name) <= 80)
);
create index if not exists member_date_plans_owner_recent_idx
  on public.member_date_plans(user_id, created_at desc);
alter table public.member_date_plans enable row level security;
revoke all on public.member_date_plans from anon, authenticated;
grant select, insert, update on public.member_date_plans to authenticated;
drop policy if exists "Members manage their own date plans" on public.member_date_plans;
create policy "Members manage their own date plans"
on public.member_date_plans for all to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

commit;
