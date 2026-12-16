-- AmoraConnect production candidate: normalize auth.uid() in message RLS policies.
-- Purpose: allow PostgreSQL to evaluate auth.uid() once per statement (initPlan)
-- while preserving matched-participant and mutual-block protections.
-- This is a draft only; do not apply to production without the Group 1 release gate.

begin;

do $preflight$
declare
  v_select_exists boolean;
  v_insert_exists boolean;
begin
  if to_regclass('public.messages') is null
     or to_regclass('public.conversations') is null
     or to_regclass('public.matches') is null
     or to_regprocedure('public.are_users_blocked(uuid,uuid)') is null
     or to_regprocedure('auth.uid()') is null then
    raise exception 'Message RLS performance migration preflight failed: required tables or helper functions are missing';
  end if;

  select exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename='messages'
      and policyname='Matched members can read conversation messages'
      and cmd='SELECT'
      and 'authenticated'=any(roles)
  ) into v_select_exists;

  select exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename='messages'
      and policyname='Matched members can send conversation messages'
      and cmd='INSERT'
      and 'authenticated'=any(roles)
  ) into v_insert_exists;

  if not v_select_exists or not v_insert_exists then
    raise exception 'Message RLS performance migration preflight failed: expected named member policies are missing or have changed';
  end if;
end
$preflight$;

drop policy "Matched members can read conversation messages" on public.messages;
create policy "Matched members can read conversation messages"
on public.messages
for select
to authenticated
using (
  exists (
    select 1
    from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id = messages.conversation_id
      and (
        (select auth.uid()) = m.user_a
        or (select auth.uid()) = m.user_b
      )
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

drop policy "Matched members can send conversation messages" on public.messages;
create policy "Matched members can send conversation messages"
on public.messages
for insert
to authenticated
with check (
  sender_id = (select auth.uid())
  and exists (
    select 1
    from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id = messages.conversation_id
      and (
        (select auth.uid()) = m.user_a
        or (select auth.uid()) = m.user_b
      )
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

commit;
