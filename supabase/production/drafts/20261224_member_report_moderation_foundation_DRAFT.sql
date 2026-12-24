-- AmoraConnect production-specific member-report moderation audit columns.
-- DRAFT ONLY: additive prerequisite for the staff report-review RPCs and account retention.
-- This intentionally does NOT replace the live owner-only report RPCs or alter existing report rows.
-- Apply only after the exact production preflight, disposable test and owner approval.

do $preflight$
begin
  if to_regclass('public.member_reports') is null then
    raise exception 'Required production table public.member_reports is missing';
  end if;
  if to_regclass('public.member_report_reviews') is null then
    raise exception 'Required private audit table public.member_report_reviews is missing';
  end if;
  if to_regclass('public.profiles') is null
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='username')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='display_name') then
    raise exception 'Report moderation requires profiles.username and profiles.display_name';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='member_reports' and column_name='reviewed_at' and data_type='timestamp with time zone') then
    raise exception 'Expected member_reports.reviewed_at timestamptz baseline was not found';
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.member_reports'::regclass and conname='member_reports_reporter_id_fkey' and contype='f' and confdeltype='c')
     or not exists (select 1 from pg_constraint where conrelid='public.member_reports'::regclass and conname='member_reports_reported_user_id_fkey' and contype='f' and confdeltype='c') then
    raise exception 'Expected live report participant cascade foreign keys were not found';
  end if;
  if exists (select 1 from information_schema.columns where table_schema='public' and table_name='member_reports' and column_name='reviewed_by' and data_type <> 'uuid') then
    raise exception 'Existing member_reports.reviewed_by has an unexpected type';
  end if;
  if exists (select 1 from information_schema.columns where table_schema='public' and table_name='member_reports' and column_name='review_note' and data_type <> 'text') then
    raise exception 'Existing member_reports.review_note has an unexpected type';
  end if;
end;
$preflight$;

begin;

alter table public.member_reports
  add column if not exists reviewed_by uuid,
  add column if not exists review_note text;

do $constraints$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.member_reports'::regclass
      and conname='member_reports_reviewed_by_fkey'
  ) then
    alter table public.member_reports
      add constraint member_reports_reviewed_by_fkey
      foreign key (reviewed_by) references auth.users(id) on delete set null;
  else
    if not exists (
      select 1 from pg_constraint
      where conrelid='public.member_reports'::regclass
        and conname='member_reports_reviewed_by_fkey'
        and contype='f' and confdeltype='n'
        and pg_get_constraintdef(oid) = 'FOREIGN KEY (reviewed_by) REFERENCES auth.users(id) ON DELETE SET NULL'
    ) then
      raise exception 'Existing member_reports_reviewed_by_fkey differs from expected definition';
    end if;
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.member_reports'::regclass
      and conname='member_reports_review_note_check'
  ) then
    alter table public.member_reports
      add constraint member_reports_review_note_check
      check (review_note is null or char_length(review_note) <= 500);
  else
    if not exists (
      select 1 from pg_constraint
      where conrelid='public.member_reports'::regclass
        and conname='member_reports_review_note_check'
        and contype='c'
        and pg_get_constraintdef(oid) = 'CHECK (((review_note IS NULL) OR (char_length(review_note) <= 500)))'
    ) then
      raise exception 'Existing member_reports_review_note_check differs from expected definition';
    end if;
  end if;
end;
$constraints$;

comment on column public.member_reports.reviewed_by is
  'Nullable Auth user who last reviewed this report; cleared when that account is deleted.';
comment on column public.member_reports.review_note is
  'Private moderator note; limited to 500 characters and erased under the account-retention policy.';

commit;

-- Post-apply verification:
-- SELECT column_name,data_type,is_nullable FROM information_schema.columns
-- WHERE table_schema='public' AND table_name='member_reports'
-- AND column_name IN ('reviewed_by','review_note');
-- Confirm the reviewed_by FK uses ON DELETE SET NULL and review_note check is <= 500.
-- Confirm existing report row count, IDs, status, details and created_at are unchanged.
