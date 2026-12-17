-- AMORA GROUP 1 / GROUP 5 — ACCOUNT DELETION FINANCIAL + MODERATION RETENTION
-- DRAFT ONLY. DO NOT EXECUTE AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Live production baseline rechecked 2026-12-17:
--   membership_payments.user_id NOT NULL, FK ON DELETE CASCADE
--   profile_skin_purchases.user_id NOT NULL, FK ON DELETE CASCADE
--   member_reports.reporter_id NOT NULL, FK ON DELETE CASCADE
--   member_reports.reported_user_id NOT NULL, FK ON DELETE CASCADE
--
-- This migration changes only nullability and FK delete behavior. It does not
-- implement webhook callback handling, admin UI null labels, RLS/RPC changes,
-- or the pending-payment account-deletion protocol. Those must be delivered
-- and tested together before account deletion can be enabled.
--
-- Preconditions:
--   1. Confirm exact FK names/definitions against the target live catalog.
--   2. Review every RLS policy, admin reporting RPC and payment processing RPC
--      that reads these user_id columns.
--   3. Update the delete-account Edge Function and Paystack webhook so a payment
--      row with user_id IS NULL can never create/restore an entitlement.
--   4. Reconcile pending payment attempts before deletion; local age alone does
--      not prove a checkout failed.
--   5. Test admin reports/payments with NULL account links and member isolation.
--
-- No payment, report or skin-purchase rows are deleted or rewritten by this SQL.

begin;

-- Keep membership payment audit records after Auth deletion.
alter table public.membership_payments
  alter column user_id drop not null;

alter table public.membership_payments
  drop constraint if exists membership_payments_user_id_fkey;
alter table public.membership_payments
  add constraint membership_payments_user_id_fkey
  foreign key (user_id) references auth.users(id) on delete set null;

-- Keep one-time paid skin purchase audit records after Auth deletion.
alter table public.profile_skin_purchases
  alter column user_id drop not null;

alter table public.profile_skin_purchases
  drop constraint if exists profile_skin_purchases_user_id_fkey;
alter table public.profile_skin_purchases
  add constraint profile_skin_purchases_user_id_fkey
  foreign key (user_id) references auth.users(id) on delete set null;

-- Preserve moderation reports if either participant deletes their account.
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

-- Preserve the non-self-report rule whenever both member references remain.
alter table public.member_reports
  drop constraint if exists member_reports_not_self;
alter table public.member_reports
  add constraint member_reports_not_self
  check (
    reporter_id is null
    or reported_user_id is null
    or reporter_id <> reported_user_id
  );

commit;

-- REQUIRED FOLLOW-UP IMPLEMENTATION:
-- A. Membership webhook: after provider verification, lock the exact payment
--    attempt. If user_id IS NULL, record the provider capture as captured_unapplied
--    (or the final equivalent state) and return without creating a subscription.
-- B. Skin webhook: if user_id IS NULL, record capture without creating/renewing
--    profile_skin_purchases entitlement.
-- C. delete-account: reconcile pending payments, remove owned Storage objects,
--    then delete Auth user. Confirm FK actions preserve rows and null links.
-- D. Admin reports: render deleted reporter/reported user as "Deleted member";
--    retain report reason, details, status, created_at, reviewed_at, reviewed_by,
--    review_note and audit history.
-- E. Admin payment reports: render anonymized member references safely while
--    retaining provider reference, amount, KES currency, plan/skin, status and
--    paid/created timestamps.
-- F. RLS: NULL-linked payment/report rows remain admin-only and are not exposed
--    to ordinary authenticated members.
--
-- ISOLATED STAGING TESTS:
-- 1. Delete a user with successful membership payments: all rows remain and
--    user_id becomes NULL; every immutable financial field is unchanged.
-- 2. Delete a user with a paid skin: purchase row remains and user_id becomes NULL.
-- 3. Delete reporter: report remains and reporter_id becomes NULL.
-- 4. Delete reported member: report remains and reported_user_id becomes NULL.
-- 5. Delete both participants sequentially: report remains reviewable.
-- 6. Late successful membership callback for NULL user_id: no subscription.
-- 7. Late successful skin callback for NULL user_id: no skin entitlement.
-- 8. Duplicate callbacks remain idempotent; late failure cannot downgrade success.
-- 9. Admin reports/payment overview handle NULL references; member access denied.
