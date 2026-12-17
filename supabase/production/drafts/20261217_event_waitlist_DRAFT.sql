-- AmoraConnect Group 9 — capacity-aware event waitlist.
-- Draft only. Apply after the community/event schema and moderation RPC migrations.

begin;

alter table public.amora_event_rsvps
  drop constraint if exists amora_event_rsvps_status_check;
alter table public.amora_event_rsvps
  add constraint amora_event_rsvps_status_check
  check (status in ('going','interested','waitlisted'));

create index if not exists amora_event_rsvps_waitlist_idx
  on public.amora_event_rsvps(event_id,created_at,user_id)
  where status='waitlisted';

create or replace function public.rsvp_amora_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_event public.amora_events%rowtype;
  v_existing text;
  v_going integer;
  v_blocked boolean;
begin
  if v_user is null then raise exception 'Sign in first.' using errcode='28000'; end if;

  select * into v_event
  from public.amora_events
  where id=p_event_id
  for update;
  if not found or v_event.status <> 'planned' or v_event.starts_at <= now() then
    raise exception 'This event is no longer available.';
  end if;

  if v_event.host_user_id <> v_user then
    select exists(
      select 1 from public.user_blocks b
      where (b.blocker_id=v_user and b.blocked_user_id=v_event.host_user_id)
         or (b.blocker_id=v_event.host_user_id and b.blocked_user_id=v_user)
    ) into v_blocked;
    if v_blocked then raise exception 'You cannot join this event.'; end if;
  end if;

  select status into v_existing
  from public.amora_event_rsvps
  where event_id=p_event_id and user_id=v_user
  for update;
  if v_existing in ('going','waitlisted') then return; end if;

  select count(*)::integer into v_going
  from public.amora_event_rsvps
  where event_id=p_event_id and status='going';

  if v_event.capacity is not null and v_going >= v_event.capacity then
    insert into public.amora_event_rsvps(event_id,user_id,status)
    values(p_event_id,v_user,'waitlisted')
    on conflict(event_id,user_id) do update
      set status='waitlisted',updated_at=now();
    return;
  end if;

  insert into public.amora_event_rsvps(event_id,user_id,status)
  values(p_event_id,v_user,'going')
  on conflict(event_id,user_id) do update
    set status='going',updated_at=now();
end;
$function$;

create or replace function public.leave_amora_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_event public.amora_events%rowtype;
  v_going integer;
  v_next_user uuid;
begin
  if v_user is null then raise exception 'Sign in first.' using errcode='28000'; end if;

  select * into v_event
  from public.amora_events
  where id=p_event_id
  for update;
  if not found then raise exception 'Event not found.'; end if;
  if v_event.host_user_id=v_user then
    raise exception 'The event host cannot leave their own event. Cancel it instead.';
  end if;

  delete from public.amora_event_rsvps
  where event_id=p_event_id and user_id=v_user;

  if v_event.status <> 'planned' or v_event.starts_at <= now() or v_event.capacity is null then
    return;
  end if;

  select count(*)::integer into v_going
  from public.amora_event_rsvps
  where event_id=p_event_id and status='going';

  if v_going < v_event.capacity then
    select user_id into v_next_user
    from public.amora_event_rsvps
    where event_id=p_event_id and status='waitlisted'
    order by created_at asc,user_id asc
    limit 1
    for update skip locked;

    if v_next_user is not null then
      update public.amora_event_rsvps
      set status='going',updated_at=now()
      where event_id=p_event_id and user_id=v_next_user and status='waitlisted';

      if found and private.amora_notification_allowed(v_next_user,'event_rsvp') then
        insert into public.notifications(user_id,type,title,body,event_id)
        values(
          v_next_user,
          'event_rsvp',
          'A place opened for you',
          'You have been moved from the waitlist to the guest list for "' || left(v_event.title,70) || '".',
          p_event_id
        )
        on conflict (user_id,event_id,type) where event_id is not null
        do update set title=excluded.title,body=excluded.body,created_at=now(),read_at=null;
      end if;
    end if;
  end if;
end;
$function$;

revoke all on function public.rsvp_amora_event(uuid) from public,anon;
revoke all on function public.leave_amora_event(uuid) from public,anon;
grant execute on function public.rsvp_amora_event(uuid) to authenticated;
grant execute on function public.leave_amora_event(uuid) to authenticated;

commit;
