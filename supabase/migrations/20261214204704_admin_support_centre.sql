-- Admin-only support inbox and audited staff replies.
-- Staged on amora-prelaunch; apply to a separate development database only.
begin;

create table if not exists public.amora_support_ticket_audit (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.amora_support_tickets(id) on delete cascade,
  actor_id uuid not null references auth.users(id),
  action text not null check (action in ('reply','status_change')),
  previous_status text,
  new_status text,
  created_at timestamptz not null default now()
);
alter table public.amora_support_ticket_audit enable row level security;
revoke all on public.amora_support_ticket_audit from public, anon, authenticated;
grant all on public.amora_support_ticket_audit to service_role;

create or replace function public.admin_list_support_tickets(p_status text default 'all')
returns table (
  ticket_id uuid,
  member_id uuid,
  category text,
  subject text,
  message text,
  ticket_status text,
  staff_reply text,
  created_at timestamptz,
  updated_at timestamptz,
  member_username text,
  member_display_name text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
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
revoke all on function public.admin_list_support_tickets(text) from public, anon;
grant execute on function public.admin_list_support_tickets(text) to authenticated;

create or replace function public.admin_reply_support_ticket(
  p_ticket_id uuid,
  p_reply text,
  p_status text default 'in_progress'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_previous_status text;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if p_reply is null or length(trim(p_reply)) < 2 or length(p_reply) > 3000 then
    raise exception 'Reply must contain between 2 and 3000 characters';
  end if;
  if p_status not in ('open','in_progress','resolved','closed') then
    raise exception 'Invalid support status';
  end if;

  select status into v_previous_status
    from public.amora_support_tickets
   where id=p_ticket_id
   for update;
  if v_previous_status is null then
    raise exception 'Support ticket not found';
  end if;

  update public.amora_support_tickets
     set staff_reply=trim(p_reply), status=p_status, updated_at=now()
   where id=p_ticket_id;

  insert into public.amora_support_ticket_audit
    (ticket_id,actor_id,action,previous_status,new_status)
  values
    (p_ticket_id,(select auth.uid()),'reply',v_previous_status,p_status);
end;
$$;
revoke all on function public.admin_reply_support_ticket(uuid,text,text) from public, anon;
grant execute on function public.admin_reply_support_ticket(uuid,text,text) to authenticated;

commit;
