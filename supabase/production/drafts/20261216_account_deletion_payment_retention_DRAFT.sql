-- Preserve payment audit history when an Amora member deletes their account.
-- DRAFT ONLY. This matches the already-reviewed source migration intent.
-- Do not execute until production-shaped FK/data checks and owner approval.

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

commit;

-- Preconditions / verification:
-- 1. Confirm production membership_payments.user_id currently has the expected FK.
-- 2. Check for duplicate FK names and any dependent views/functions before applying.
-- 3. Confirm existing payment rows remain unchanged and the column can be nullable.
-- 4. In a controlled test, delete a test auth user and verify payment row remains with user_id NULL.
-- 5. Verify payment provider reference, amount, currency, plan, status and timestamps remain.
-- 6. This migration does NOT issue refunds and does NOT alter membership_subscriptions.
-- 7. Report evidence is deliberately untouched: member_reports currently cascades on deletion
--    of either reporter or reported member. Retention/anonymization policy needs an explicit
--    product/privacy decision before changing those foreign keys or storing snapshots.
