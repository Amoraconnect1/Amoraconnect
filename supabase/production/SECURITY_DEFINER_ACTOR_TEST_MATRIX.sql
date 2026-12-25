-- AmoraConnect SECURITY DEFINER actor matrix — STAGING ONLY.
--
-- This file is a test template, not a migration. It is intentionally read-only
-- and must be run only against a disposable production-shaped local database.
-- Seed synthetic actors/subscriptions/blocks first. Never use real member IDs.
--
-- psql variables required:
--   owner_id, admin_id, ordinary_id, incognito_id, hidden_id,
--   prior_like_target_id, matched_target_id, blocked_peer_id
--
-- Every query returns PASS/FAIL plus observed values. A FAIL is a release
-- blocker. Some policy decisions (maintenance/admin exceptions) must be
-- agreed and seeded before interpreting the result.

\set ON_ERROR_STOP on
\echo 'Amora SECURITY DEFINER actor matrix — staging only'

-- 0. Record relevant function definitions and grants for the test evidence.
select p.oid::regprocedure as routine,
       p.prosecdef as security_definer,
       coalesce(array_to_string(p.proconfig, ', '), '') as function_settings,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('get_amora_visible_profile_memberships', 'are_users_blocked')
order by 1;

-- 1. Membership RPC ACL: anon denied, authenticated allowed.
select 'membership_anon_execute_denied' as test,
       case when not has_function_privilege(
         'anon', 'public.get_amora_visible_profile_memberships(uuid[])', 'EXECUTE'
       ) then 'PASS' else 'FAIL' end as result;

select 'membership_authenticated_execute_allowed' as test,
       case when has_function_privilege(
         'authenticated', 'public.get_amora_visible_profile_memberships(uuid[])', 'EXECUTE'
       ) then 'PASS' else 'FAIL' end as result;

-- 2. Block RPC ACL: anon denied, authenticated allowed.
select 'block_anon_execute_denied' as test,
       case when not has_function_privilege(
         'anon', 'public.are_users_blocked(uuid,uuid)', 'EXECUTE'
       ) then 'PASS' else 'FAIL' end as result;

select 'block_authenticated_execute_allowed' as test,
       case when has_function_privilege(
         'authenticated', 'public.are_users_blocked(uuid,uuid)', 'EXECUTE'
       ) then 'PASS' else 'FAIL' end as result;

-- 3. Run caller-context tests in a transaction. set_config simulates the
-- Supabase JWT claims consumed by auth.uid(); SET LOCAL ROLE enforces grants.
begin;

set local role authenticated;
select set_config('request.jwt.claim.sub', :'ordinary_id', true);
select set_config('request.jwt.claims',
  json_build_object('sub', :'ordinary_id', 'role', 'authenticated')::text, true);

-- A caller must not learn an incognito target's plan merely by guessing UUID.
select 'ordinary_cannot_see_incognito_by_uuid' as test,
       case when count(*) = 0 then 'PASS' else 'FAIL' end as result,
       count(*) as observed_rows
from public.get_amora_visible_profile_memberships(array[:'incognito_id'::uuid]);

-- Hidden/non-discoverable target must not be visible to an ordinary member.
select 'ordinary_cannot_see_hidden_profile' as test,
       case when count(*) = 0 then 'PASS' else 'FAIL' end as result,
       count(*) as observed_rows
from public.get_amora_visible_profile_memberships(array[:'hidden_id'::uuid]);

-- Null and empty input arrays should safely return no rows.
select 'membership_null_array_empty_result' as test,
       case when count(*) = 0 then 'PASS' else 'FAIL' end as result,
       count(*) as observed_rows
from public.get_amora_visible_profile_memberships(null::uuid[]);

select 'membership_empty_array_empty_result' as test,
       case when count(*) = 0 then 'PASS' else 'FAIL' end as result,
       count(*) as observed_rows
from public.get_amora_visible_profile_memberships(array[]::uuid[]);

-- The ordinary actor is not a participant in this pair and must not infer
-- whether the owner blocked the peer. The expected safe response is FALSE.
select 'nonparticipant_cannot_probe_block_pair' as test,
       case when public.are_users_blocked(:'owner_id'::uuid, :'blocked_peer_id'::uuid) = false
            then 'PASS' else 'FAIL' end as result;

-- Switch caller identity to the seeded participant.
select set_config('request.jwt.claim.sub', :'owner_id', true);
select set_config('request.jwt.claims',
  json_build_object('sub', :'owner_id', 'role', 'authenticated')::text, true);

select 'block_participant_sees_block' as test,
       case when public.are_users_blocked(:'owner_id'::uuid, :'blocked_peer_id'::uuid) = true
            then 'PASS' else 'FAIL' end as result;

-- These assertions require a non-NULL boolean result; IN (true,false) alone
-- would incorrectly fail to distinguish a NULL result only if checked via IS NOT NULL.
select 'block_same_user_returns_boolean' as test,
       case when public.are_users_blocked(:'owner_id'::uuid, :'owner_id'::uuid) is not null
            then 'PASS' else 'FAIL' end as result;

select 'block_null_argument_returns_boolean' as test,
       case when public.are_users_blocked(null::uuid, :'owner_id'::uuid) is not null
            then 'PASS' else 'FAIL' end as result;

rollback;

-- 4. Maintenance mode, plan lifecycle, approved visibility exceptions and
-- self/admin visibility are fixture-dependent. Run each as a separate
-- authenticated session by changing request.jwt.claim.sub and recording:
--   * app unavailable: ordinary caller denied/empty; admin/owner behavior
--     matches the written maintenance policy;
--   * self plan row returned only when subscription is currently eligible;
--   * admin visibility follows the approved admin rule;
--   * incognito target visible only for the documented prior-like or match
--     exception, never for arbitrary UUID lookup;
--   * future, expired, cancelled and inactive subscriptions are excluded;
--   * output includes only requested eligible user IDs and plan labels.
--
-- 5. RLS integration tests must also invoke message/profile RPCs under the
-- same actor JWT contexts. This SQL file does not replace the complete
-- anon/owner/member/matched/blocked/admin/staff/service-role RLS matrix.
