-- AMORA GROUP 1 / GROUP 5 — ACCOUNT DELETION PAYMENT + REPORT RETENTION
-- DRAFT ONLY. DO NOT EXECUTE AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Owner-approved report policy: ANONYMIZED RETENTION.
-- On participant deletion, retain report category/status/timestamps only:
-- clear BOTH participant IDs, free-text details, reviewer identity and notes,
-- and stamp anonymized_at. On reviewer-only deletion, clear reviewer identity
-- and moderator note while retaining report participants/category/status.
--
-- Live production baseline rechecked 2026-12-17:
--   membership_payments.user_id NOT NULL, FK ON DELETE CASCADE
--   profile_skin_purchases.user_id NOT NULL, FK ON DELETE CASCADE
--   member_reports.reporter_id NOT NULL, FK ON DELETE CASCADE
--   member_reports.reported_user_id NOT NULL, FK ON DELETE CASCADE
--   member_reports.reviewed_by/review_note are not yet present in production.
--
-- This migration must be coordinated with delete-account Edge Function v9.
-- It does not delete payment/report rows or alter existing financial values.

begin;

-- Keep immutable membership payment audit records after Auth deletion.
alter table public.membership_payments
  alter column user_id drop not null;
alter table public.membership_payments
  drop constraint if exists membership_payments_user_id_fkey;
alter table public.membership_payments
  add constraint membership_payments_user_id_fkey
  foreign key (user_id) references auth.users(id) on delete set null;

-- Keep paid skin purchase audit records (legacy only; standalone skin checkout
-- is paused and Obsidian Diamond is now Premium-included).
alter table public.profile_skin_purchases
  alter column user_id drop not null;
alter table public.profile_skin_purchases
  drop constraint if exists profile_skin_purchases_user_id_fkey;
alter table public.profile_skin_purchases
  add constraint profile_skin_purchases_user_id_fkey
  foreign key (user_id) references auth.users(id) on delete set null;

-- Retain report records but anonymize participant references and free text.
alter table public.member_reports
  alter column reporter_id drop not null,
  alter column reported_user_id drop not null,
  add column if not exists anonymized_at timestamptz,
  add column if not exists reviewed_by uuid references auth.users(id) on delete set null,
  add column if not exists review_note text;

alter table public.member_reports
  drop constraint if exists member_reports_reporter_id_fkey,
  drop constraint if exists member_reports_reported_user_id_fkey,
  drop constraint if exists member_reports_not_self,
  drop constraint if exists member_reports_reviewed_by_fkey,
  drop constraint if exists member_reports_review_note_check;

alter table public.member_reports
  add constraint member_reports_reporter_id_fkey
    foreign key (reporter_id) references auth.users(id) on delete set null,
  add constraint member_reports_reported_user_id_fkey
    foreign key (reported_user_id) references auth.users(id) on delete set null,
  add constraint member_reports_not_self
    check (
      reporter_id is null
      or reported_user_id is null
      or reporter_id <> reported_user_id
    ),
  add constraint member_reports_reviewed_by_fkey
    foreign key (reviewed_by) references auth.users(id) on delete set null,
  add constraint member_reports_review_note_check
    check (review_note is null or char_length(review_note) <= 500);

-- Server-only RPC called by the authenticated delete-account Edge Function
-- after owned Storage cleanup and before Auth deletion.
create or replace function public.amora_anonymize_member_reports(p_user_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_changed integer := 0;
  v_count integer := 0;
begin
  if current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_user_id is null then
    raise exception 'user ID is required' using errcode = '22023';
  end if;

  update public.member_reports
  set reporter_id = null,
      reported_user_id = null,
      details = '',
      reviewed_by = null,
      review_note = null,
      anonymized_at = coalesce(anonymized_at, now())
  where reporter_id = p_user_id
     or reported_user_id = p_user_id;
  get diagnostics v_changed = row_count;

  -- A deleted reviewer who is not a report participant loses reviewer identity
  -- and notes, but the report remains attributable to its participants.
  update public.member_reports
  set reviewed_by = null,
      review_note = null
  where reviewed_by = p_user_id
    and reporter_id is distinct from p_user_id
    and reported_user_id is distinct from p_user_id;
  get diagnostics v_count = row_count;

  return v_changed + v_count;
end;
$function$;

revoke all on function public.amora_anonymize_member_reports(uuid)
  from public, anon, authenticated;
grant execute on function public.amora_anonymize_member_reports(uuid)
  to service_role;

-- Admin queue remains reviewable when either participant has been anonymized.
-- Keep the existing return signature so the client contract does not change.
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
as $function$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  return query
  select
    r.id,
    r.reported_user_id,
    coalesce(reported.username, 'Deleted member'),
    coalesce(reported.display_name, 'Deleted member'),
    coalesce(reporter.username, 'Deleted member'),
    coalesce(reporter.display_name, 'Deleted member'),
    r.reason,
    r.details,
    r.status,
    r.created_at
  from public.member_reports r
  left join public.profiles reported on reported.id = r.reported_user_id
  left join public.profiles reporter on reporter.id = r.reporter_id
  where r.status in ('pending','reviewing')
  order by r.created_at asc;
end;
$function$;

revoke all on function public.admin_list_member_reports() from public, anon;
grant execute on function public.admin_list_member_reports() to authenticated;

commit;

-- REQUIRED EDGE FUNCTION CHANGE:
-- delete-account v9 must call amora_anonymize_member_reports(user.id) after
-- Storage cleanup and before auth.admin.deleteUser(). If the RPC fails, fail
-- closed and do not delete Auth. Do not treat a missing RPC as success.
--
-- REQUIRED WEBHOOK BEHAVIOR:
-- A verified payment with NULL user_id must be recorded as captured_unapplied
-- (or equivalent) and must never create/restore a membership or skin entitlement.
--
-- ISOLATED STAGING TESTS:
-- 1. Delete a user with successful membership payments: rows remain, user_id NULL,
--    and every immutable amount/currency/provider/reference/status/timestamp remains.
-- 2. Delete a user with a paid skin purchase: audit row remains with user_id NULL.
-- 3. Delete either reporter or reported member: report remains, BOTH participant
--    IDs become NULL, details/review_note/reviewer are cleared, anonymized_at set.
-- 4. Delete both parties sequentially: report remains reviewable and anonymous.
-- 5. Delete reviewer only: reviewed_by/review_note cleared; participant IDs remain.
-- 6. Admin queue labels null participant names as "Deleted member".
-- 7. Anon/member cannot execute anonymization RPC or read anonymized report rows.
-- 8. Late successful membership/skin webhook for NULL user_id records captured_unapplied
--    and creates no entitlement; duplicate callbacks remain idempotent.
-- 9. Deletion fails closed if Storage inventory or report anonymization RPC fails.
