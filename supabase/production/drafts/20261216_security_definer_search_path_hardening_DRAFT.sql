-- AmoraConnect production routine hardening — DRAFT ONLY.
-- Purpose: remove mutable public/auth search_path from SECURITY DEFINER routines.
-- Source reviewed against development catalog on 2026-12-16.
-- DO NOT execute on production. Requires isolated production-shaped staging and
-- a final signature/client contract review first.

begin;

do $preflight$
declare
  v_signature text;
  v_routine regprocedure;
begin
  foreach v_signature in array array[
    'public.cancel_amora_event(uuid)',
    'public.cancel_amora_group_date(uuid)',
    'public.create_amora_community(text,text,text)',
    'public.create_amora_community_post(uuid,text)',
    'public.create_amora_event(text,text,text,timestamp with time zone,text,integer)',
    'public.create_amora_group_date(text,text,timestamp with time zone,text,uuid[])',
    'public.get_amora_community_member_counts(uuid[])',
    'public.get_amora_event_rsvp_counts(uuid[])',
    'public.get_amora_group_date_roster(uuid)',
    'public.join_amora_community(uuid)',
    'public.leave_amora_community(uuid)',
    'public.leave_amora_event(uuid)',
    'public.respond_amora_group_date(uuid,text)',
    'public.rsvp_amora_event(uuid)',
    'public.amora_list_owned_storage_objects(uuid)',
    'private.handle_new_amora_user()'
  ] loop
    v_routine := to_regprocedure(v_signature);
    if v_routine is null then
      raise exception 'Required routine missing: %', v_signature;
    end if;
    if not exists (
      select 1 from pg_proc p where p.oid = v_routine and p.prosecdef
    ) then
      raise exception 'Routine is not SECURITY DEFINER as expected: %', v_signature;
    end if;
  end loop;
end;
$preflight$;

-- The reviewed bodies schema-qualify application tables, helper functions and
-- auth.uid(). Setting an empty path removes object-shadowing risk without
-- changing the routine identity, body, return type or EXECUTE ACL.
alter function public.cancel_amora_event(uuid) set search_path = '';
alter function public.cancel_amora_group_date(uuid) set search_path = '';
alter function public.create_amora_community(text,text,text) set search_path = '';
alter function public.create_amora_community_post(uuid,text) set search_path = '';
alter function public.create_amora_event(text,text,text,timestamp with time zone,text,integer) set search_path = '';
alter function public.create_amora_group_date(text,text,timestamp with time zone,text,uuid[]) set search_path = '';
alter function public.get_amora_community_member_counts(uuid[]) set search_path = '';
alter function public.get_amora_event_rsvp_counts(uuid[]) set search_path = '';
alter function public.get_amora_group_date_roster(uuid) set search_path = '';
alter function public.join_amora_community(uuid) set search_path = '';
alter function public.leave_amora_community(uuid) set search_path = '';
alter function public.leave_amora_event(uuid) set search_path = '';
alter function public.respond_amora_group_date(uuid,text) set search_path = '';
alter function public.rsvp_amora_event(uuid) set search_path = '';
alter function public.amora_list_owned_storage_objects(uuid) set search_path = '';

-- Trigger invocation does not require direct API callers to have EXECUTE.
alter function private.handle_new_amora_user() set search_path = '';
revoke all on function private.handle_new_amora_user() from public, anon, authenticated, service_role;

commit;

-- Verification (run after staging application):
-- SELECT n.nspname, p.proname, p.prosecdef, p.proconfig, p.proacl
-- FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
-- WHERE p.oid IN (
--   'public.cancel_amora_event(uuid)'::regprocedure,
--   'public.cancel_amora_group_date(uuid)'::regprocedure,
--   'public.create_amora_community(text,text,text)'::regprocedure,
--   'public.create_amora_community_post(uuid,text)'::regprocedure,
--   'public.create_amora_event(text,text,text,timestamptz,text,integer)'::regprocedure,
--   'public.create_amora_group_date(text,text,timestamptz,text,uuid[])'::regprocedure,
--   'public.get_amora_community_member_counts(uuid[])'::regprocedure,
--   'public.get_amora_event_rsvp_counts(uuid[])'::regprocedure,
--   'public.get_amora_group_date_roster(uuid)'::regprocedure,
--   'public.join_amora_community(uuid)'::regprocedure,
--   'public.leave_amora_community(uuid)'::regprocedure,
--   'public.leave_amora_event(uuid)'::regprocedure,
--   'public.respond_amora_group_date(uuid,text)'::regprocedure,
--   'public.rsvp_amora_event(uuid)'::regprocedure,
--   'public.amora_list_owned_storage_objects(uuid)'::regprocedure,
--   'private.handle_new_amora_user()'::regprocedure
-- );
