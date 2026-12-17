-- AmoraConnect API-role privilege hardening — DRAFT, STAGING ONLY.
-- Group 3 security/permissions implementation.
-- Purpose: remove unnecessary schema-level powers from API roles and force
-- quota/entitlement-sensitive actions through their reviewed RPC entry points.
-- Prerequisites: current production table inventory and RPC signatures must
-- match the preflight below. Review all application-role grants before staging.
-- Never execute directly on production without isolated rehearsal and approval.

begin;

do $preflight$
begin
  if to_regclass('public.member_reports') is null
     or to_regclass('public.profile_passes') is null
     or to_regclass('public.profile_skin_purchases') is null
     or to_regclass('public.user_blocks') is null
     or to_regclass('public.profile_likes') is null
     or to_regclass('public.profile_skin_selections') is null then
    raise exception 'One or more expected production tables are missing';
  end if;
  if to_regprocedure('public.send_amora_like(uuid)') is null
     or to_regprocedure('public.send_amora_super_like(uuid)') is null
     or to_regprocedure('public.send_amora_pass(uuid)') is null then
    raise exception 'Like, Super Like and Pass RPCs must exist before direct writes are revoked';
  end if;
  if to_regprocedure('public.select_amora_profile_skin(text)') is null then
    raise exception 'select_amora_profile_skin(text) must exist before direct skin writes are revoked';
  end if;
end;
$preflight$;

-- API roles must not be able to create triggers, truncate/maintain application
-- data, or create foreign-key dependencies against Amora tables.
revoke references, trigger, truncate, maintain
  on all tables in schema public
  from anon, authenticated, service_role;

-- Likes are quota-, block-, visibility- and entitlement-sensitive. The member
-- client must use send_amora_like(uuid), not direct table INSERT/DELETE.
-- Removal is handled by the trusted block/unmatch workflows.
revoke insert, delete on table public.profile_likes from anon, authenticated;

-- Super Likes are quota- and eligibility-sensitive; all reads/writes use
-- server-side RPCs so direct table access cannot bypass daily limits.
drop policy if exists "Members can send super likes" on public.profile_super_likes;
revoke all on table public.profile_super_likes from anon, authenticated;

-- Skin selection is membership/entitlement-sensitive. Keep existing read
-- access but route all writes through select_amora_profile_skin(text).
revoke insert, update, delete
  on table public.profile_skin_selections
  from anon, authenticated;

-- Passes must use the same recommendation eligibility contract as likes.
-- Undo is also RPC-only; members retain SELECT access to their own pass history.
drop policy if exists "Members can pass discoverable profiles" on public.profile_passes;
drop policy if exists "Members can undo their own passes" on public.profile_passes;
revoke insert, delete on table public.profile_passes from anon, authenticated;

-- Do not add direct write grants to profile_skin_purchases or payment tables.

commit;

-- Expected final posture (verify on a disposable production-shaped catalog):
-- * anon/authenticated/service_role have no REFERENCES/TRIGGER/TRUNCATE on
--   public application tables.
-- * authenticated cannot INSERT/DELETE profile_likes and cannot access profile_super_likes directly; authenticated can still
--   call send_amora_like(uuid) subject to server-side authorization.
-- * authenticated can SELECT but cannot directly INSERT/UPDATE/DELETE
--   profile_skin_selections; select_amora_profile_skin(text) remains callable.
-- * authenticated cannot directly INSERT/DELETE profile_passes; send_amora_pass(uuid) and undo_last_amora_pass() are the only write paths.
-- * this draft does not alter RLS predicates or any member rows.
