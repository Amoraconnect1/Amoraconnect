-- Voice/video call signaling for matched Amora conversations.
-- Audio/video media is peer-to-peer; Realtime carries ephemeral SDP and ICE signals only.
-- Stage on amora-prelaunch. Do not apply to production before launch approval.
begin;

drop policy if exists "Matched members can receive Amora call signals" on realtime.messages;
create policy "Matched members can receive Amora call signals"
on realtime.messages for select to authenticated
using (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-call'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

drop policy if exists "Matched members can send Amora call signals" on realtime.messages;
create policy "Matched members can send Amora call signals"
on realtime.messages for insert to authenticated
with check (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-call'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

commit;

-- The existing chat typing and message-change topics are also private.
begin;

drop policy if exists "Matched members can receive Amora typing signals" on realtime.messages;
create policy "Matched members can receive Amora typing signals"
on realtime.messages for select to authenticated
using (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'typing'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

drop policy if exists "Matched members can send Amora typing signals" on realtime.messages;
create policy "Matched members can send Amora typing signals"
on realtime.messages for insert to authenticated
with check (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'typing'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

drop policy if exists "Matched members can join Amora message update topics" on realtime.messages;
create policy "Matched members can join Amora message update topics"
on realtime.messages for select to authenticated
using (
  split_part(realtime.topic(), ':', 1) = 'messages'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

commit;
