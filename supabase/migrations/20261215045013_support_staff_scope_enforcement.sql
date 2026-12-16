-- Enable the support scope for staff without granting owner/admin privileges.
begin;

create or replace function public.is_amora_staff_scope(p_scope text)
returns boolean
language sql stable security definer set search_path=''
as $$
 select p_scope in ('support','moderation','verification','member_lookup','payments_view','health_view')
   and exists (
    select 1 from public.amora_admin_staff_permissions s
    where s.user_id=(select auth.uid())
      and p_scope=any(s.permissions)
   );
$$;
revoke all on function public.is_amora_staff_scope(text) from public,anon;
grant execute on function public.is_amora_staff_scope(text) to authenticated;

create or replace function public.get_amora_staff_access()
returns text[]
language sql stable security definer set search_path=''
as $$
 select coalesce((
  select s.permissions from public.amora_admin_staff_permissions s
  where s.user_id=(select auth.uid())
 ),'{}'::text[]);
$$;
revoke all on function public.get_amora_staff_access() from public,anon;
grant execute on function public.get_amora_staff_access() to authenticated;

create or replace function public.admin_list_support_tickets(p_status text default 'all')
returns table (
 ticket_id uuid,member_id uuid,category text,subject text,message text,
 ticket_status text,staff_reply text,created_at timestamptz,updated_at timestamptz,
 member_username text,member_display_name text
)
language plpgsql stable security definer set search_path=''
as $$
begin
 if not public.is_amora_admin() and not public.is_amora_staff_scope('support') then
  raise exception 'Support permission required' using errcode='42501';
 end if;
 if p_status not in ('all','open','in_progress','resolved','closed') then
  raise exception 'Invalid support status';
 end if;
 return query
  select t.id,t.user_id,t.category,t.subject,t.message,t.status,t.staff_reply,
         t.created_at,t.updated_at,p.username,p.display_name
  from public.amora_support_tickets t
  left join public.profiles p on p.id=t.user_id
  where p_status='all' or t.status=p_status
  order by case when t.status in ('open','in_progress') then 0 else 1 end,
           t.created_at desc
  limit 100;
end;
$$;
revoke all on function public.admin_list_support_tickets(text) from public,anon;
grant execute on function public.admin_list_support_tickets(text) to authenticated;

create or replace function public.admin_reply_support_ticket(
 p_ticket_id uuid,p_reply text,p_status text default 'in_progress'
)
returns void
language plpgsql security definer set search_path=''
as $$
declare v_previous_status text;
begin
 if not public.is_amora_admin() and not public.is_amora_staff_scope('support') then
  raise exception 'Support permission required' using errcode='42501';
 end if;
 if p_reply is null or length(trim(p_reply))<2 or length(p_reply)>3000 then
  raise exception 'Reply must contain between 2 and 3000 characters';
 end if;
 if p_status not in ('open','in_progress','resolved','closed') then
  raise exception 'Invalid support status';
 end if;
 select status into v_previous_status from public.amora_support_tickets
 where id=p_ticket_id for update;
 if v_previous_status is null then raise exception 'Support ticket not found'; end if;
 update public.amora_support_tickets
 set staff_reply=trim(p_reply),status=p_status,updated_at=now()
 where id=p_ticket_id;
 insert into public.amora_support_ticket_audit
  (ticket_id,actor_id,action,previous_status,new_status)
 values(p_ticket_id,(select auth.uid()),'reply',v_previous_status,p_status);
end;
$$;
revoke all on function public.admin_reply_support_ticket(uuid,text,text) from public,anon;
grant execute on function public.admin_reply_support_ticket(uuid,text,text) to authenticated;

commit;
