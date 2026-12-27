-- Preserve payment audit history and anonymize moderation evidence when an Amora member deletes their account.
-- DRAFT ONLY. Requires Group 5 payment safeguards and the member-report moderation foundation first;
-- the report foundation adds member_reports.review_note and reviewed_by. Do not execute until production-shaped FK/data checks,
-- disposable-account tests and owner approval.
--
-- Retention policy chosen by product owner on 2026-12-16:
-- Keep the report category, status and timestamps for safety trend/audit purposes, but unlink BOTH
-- reporter and reported member, and erase free-text details/moderator notes that may contain PII.
-- Do not retain profile snapshots, usernames, email addresses, phone numbers or reversible identifiers.

-- Preflight before any DDL: this draft depends on the report-moderation foundation.
do $preflight$
begin
  if to_regclass('public.membership_payments') is null then
    raise exception 'Account deletion retention requires public.membership_payments';
  end if;
  if to_regclass('public.member_reports') is null then
    raise exception 'Account deletion retention requires public.member_reports';
  end if;

  if to_regclass('public.profile_skin_purchases') is null then
    raise exception 'Account deletion retention requires public.profile_skin_purchases';
  end if;

  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='member_reports' and column_name='review_note'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='member_reports' and column_name='reviewed_by'
  ) then
    raise exception 'Apply the reviewed member-report moderation foundation before account-deletion retention';
  end if;

  if to_regclass('public.profiles') is null
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='username')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='display_name') then
    raise exception 'Account deletion report queue requires profiles.username and profiles.display_name';
  end if;

  if to_regprocedure('public.is_amora_admin()') is null
     or to_regprocedure('public.is_amora_staff(text)') is null
     or to_regprocedure('public.admin_list_member_reports()') is null then
    raise exception 'Apply the trusted admin/staff authorization and report moderation foundation before report anonymization';
  end if;

  if to_regclass('public.member_report_reviews') is null then
    raise exception 'Apply the private report review audit table before account-deletion retention';
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.membership_payments'::regclass
      and conname='membership_payments_user_id_fkey'
      and contype='f' and confdeltype='c'
  ) then
    raise exception 'Expected membership_payments.user_id ON DELETE CASCADE baseline was not found';
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.member_reports'::regclass
      and conname='member_reports_reporter_id_fkey'
      and contype='f' and confdeltype='c'
  ) or not exists (
    select 1 from pg_constraint
    where conrelid='public.member_reports'::regclass
      and conname='member_reports_reported_user_id_fkey'
      and contype='f' and confdeltype='c'
  ) then
    raise exception 'Expected member_reports participant ON DELETE CASCADE baseline was not found';
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.profile_skin_purchases'::regclass
      and conname='profile_skin_purchases_user_id_fkey'
      and contype='f' and confdeltype='c'
  ) then
    raise exception 'Expected profile_skin_purchases.user_id ON DELETE CASCADE baseline was not found';
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.member_reports'::regclass
      and conname='member_reports_reviewed_by_fkey'
      and contype='f' and confdeltype='n'
  ) then
    raise exception 'Expected member_reports.reviewed_by ON DELETE SET NULL foreign key was not found';
  end if;
end;
$preflight$;

begin;

-- A payment row must survive auth.users deletion without retaining a direct account link.
alter table public.membership_payments
  alter column user_id drop not null;

alter table public.membership_payments
  drop constraint if exists membership_payments_user_id_fkey;

alter table public.membership_payments
  add constraint membership_payments_user_id_fkey
  foreign key (user_id)
  references auth.users(id)
  on delete set null;

comment on column public.membership_payments.user_id is
  'Nullable so payment audit rows can be retained without identifying a deleted member.';

-- Preserve the legacy Obsidian purchase summary as non-identifying payment
-- history too. The entitlement is no longer attached to a deleted account.
alter table public.profile_skin_purchases
  alter column user_id drop not null;

alter table public.profile_skin_purchases
  drop constraint if exists profile_skin_purchases_user_id_fkey;

alter table public.profile_skin_purchases
  add constraint profile_skin_purchases_user_id_fkey
  foreign key (user_id)
  references auth.users(id)
  on delete set null;

comment on column public.profile_skin_purchases.user_id is
  'Nullable so skin purchase audit rows can survive account deletion without retaining a member link.';

-- Retain only non-identifying report metadata. If either participant deletes their account,
-- BOTH participant references are cleared, along with free text and reviewer linkage.
alter table public.member_reports
  alter column reporter_id drop not null,
  alter column reported_user_id drop not null;

alter table public.member_reports
  drop constraint if exists member_reports_reporter_id_fkey,
  drop constraint if exists member_reports_reported_user_id_fkey;

alter table public.member_reports
  add constraint member_reports_reporter_id_fkey
    foreign key (reporter_id) references auth.users(id) on delete set null,
  add constraint member_reports_reported_user_id_fkey
    foreign key (reported_user_id) references auth.users(id) on delete set null;

alter table public.member_reports
  add column if not exists anonymized_at timestamptz;

comment on column public.member_reports.anonymized_at is
  'Set when either report participant deletes their account; participant links and free-text are erased.';

-- SECURITY DEFINER is required because this trigger runs during Auth user deletion and
-- must update report rows regardless of member-facing RLS. Empty search_path and qualified
-- object names prevent search-path object substitution.
create or replace function public.amora_anonymize_member_reports_before_user_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Clear private review notes before unlinking report participants. Keep
  -- reviewer identity unlinking to the FK's ON DELETE SET NULL action.
  update public.member_report_reviews rr
     set review_note = null
   where rr.reviewer_id = old.id
      or rr.report_id in (
        select r.id
        from public.member_reports r
        where r.reporter_id = old.id
           or r.reported_user_id = old.id
      );

  -- If content-target columns have been installed, erase the target reference
  -- before participant IDs are nulled. Dynamic SQL keeps this retention trigger
  -- compatible with deployments where the optional content-report migration is later.
  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='member_reports' and column_name='target_type'
  ) and exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='member_reports' and column_name='target_id'
  ) then
    execute 'update public.member_reports set target_type=null,target_id=null where reporter_id=$1 or reported_user_id=$1'
      using old.id;
  elsif exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='member_reports' and column_name in ('target_type','target_id')
  ) then
    raise exception 'Member report content-target columns are incomplete';
  end if;

  -- Once either participant deletes their account, unlink BOTH participants.
  -- This prevents the surviving participant from being identifiable through the retained report.
  update public.member_reports
     set reporter_id = null,
         reported_user_id = null,
         details = '',
         review_note = null,
         reviewed_by = null,
         anonymized_at = coalesce(anonymized_at, now())
   where reporter_id = old.id
      or reported_user_id = old.id;

  -- If a deleted account was only the reviewer, clear the reviewer-authored note too.
  update public.member_reports
     set review_note = null
   where reviewed_by = old.id;

  return old;
end;
$$;

revoke all on function public.amora_anonymize_member_reports_before_user_delete() from public, anon, authenticated;

drop trigger if exists amora_anonymize_member_reports_before_user_delete on auth.users;
create trigger amora_anonymize_member_reports_before_user_delete
before delete on auth.users
for each row execute function public.amora_anonymize_member_reports_before_user_delete();

-- Keep anonymized reports visible to authorized moderators without exposing a
-- deleted member's identity. The moderation foundation must already provide
-- the same return signature and the trusted is_amora_staff('reports') check.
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
as $admin_list$
begin
  if not public.is_amora_staff('reports') then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  return query
  select r.id, r.reported_user_id,
         coalesce(reported.username, 'Deleted member'),
         coalesce(reported.display_name, 'Deleted member'),
         coalesce(reporter.username, 'Deleted member'),
         coalesce(reporter.display_name, 'Deleted member'),
         r.reason, r.details, r.status, r.created_at
  from public.member_reports r
  left join public.profiles reported on reported.id = r.reported_user_id
  left join public.profiles reporter on reporter.id = r.reporter_id
  where r.status in ('pending','reviewing')
  order by case when r.status='pending' then 0 else 1 end, r.created_at asc
  limit 100;
end;
$admin_list$;

revoke all on function public.admin_list_member_reports() from public, anon, authenticated, service_role;
grant execute on function public.admin_list_member_reports() to authenticated;

commit;

-- Preconditions / verification:
-- 1. Apply only AFTER the shared foundation adds member_reports.review_note and reviewed_by.
-- 2. Confirm production membership_payments and member_reports FK names/definitions exactly match inventory.
-- 3. Confirm no dependent views/functions require reporter_id/reported_user_id to be NOT NULL.
-- 4. Confirm existing rows and report status/reason/timestamps remain unchanged after migration.
-- 5. In a controlled disposable-account test, create reports in both directions, delete either
--    participant through Auth, and verify each report row remains with BOTH participant IDs NULL,
--    details empty, review_note and reviewed_by NULL, and anonymized_at set.
-- 6. Verify admin moderation queue handles NULL reported_user_id and labels it as an anonymized report.
-- 7. Verify deleting a reviewer clears reviewed_by through its existing ON DELETE SET NULL FK
--    and clears the reviewer-authored review_note through the trigger.
-- 8. Verify membership and legacy skin payment audit rows remain with user_id NULL and provider reference/amount/currency/plan-or-skin/status/timestamps intact.
-- 9. This does NOT issue refunds, alter subscriptions, or retain a username/email/phone/profile snapshot.
-- 10. Existing report rows involving a deleted user are anonymized on future deletion; this migration
--     does not bulk rewrite historical rows or infer which old rows should be anonymized.
