drop policy if exists "Speed date participants can receive call signals" on realtime.messages;
create policy "Speed date participants can receive call signals"
on realtime.messages for select to authenticated
using (
  extension='broadcast'
  and split_part(realtime.topic(),':',1)='amora-speed-date'
  and payload->>'to'=(select auth.uid())::text
  and exists (
    select 1 from public.amora_speed_date_sessions s
    where s.id::text=split_part(realtime.topic(),':',2)
      and ((select auth.uid())=s.participant_a or (select auth.uid())=s.participant_b)
      and s.status='active'
      and payload->>'from'=case when (select auth.uid())=s.participant_a then s.participant_b::text else s.participant_a::text end
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id=s.participant_a and b.blocked_user_id=s.participant_b)
           or (b.blocker_id=s.participant_b and b.blocked_user_id=s.participant_a)
      )
  )
);

drop policy if exists "Speed date participants can send call signals" on realtime.messages;
create policy "Speed date participants can send call signals"
on realtime.messages for insert to authenticated
with check (
  extension='broadcast'
  and split_part(realtime.topic(),':',1)='amora-speed-date'
  and payload->>'from'=(select auth.uid())::text
  and exists (
    select 1 from public.amora_speed_date_sessions s
    where s.id::text=split_part(realtime.topic(),':',2)
      and ((select auth.uid())=s.participant_a or (select auth.uid())=s.participant_b)
      and s.status='active'
      and payload->>'to'=case when (select auth.uid())=s.participant_a then s.participant_b::text else s.participant_a::text end
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id=s.participant_a and b.blocked_user_id=s.participant_b)
           or (b.blocker_id=s.participant_b and b.blocked_user_id=s.participant_a)
      )
  )
);
