-- AmoraConnect production-specific private member support inbox.
-- DRAFT ONLY. Requires the owner/staff authorization foundation and explicit production approval.
-- Unlike the old development migration, support replies are restricted to owner/support staff
-- and the audit actor is nullable so account deletion cannot be blocked by historical replies.

do $preflight$
begin
  if to_regprocedure('public.is_amora_admin()') is null
     or to_regprocedure('public.is_amora_staff_scope(text)') is null then
    raise exception 'Install the trusted owner/staff scope foundation before the support inbox';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='id'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='username'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='display_name'
  ) then
    raise exception 'Support inbox requires profiles.id, username and display_name';
  end if;
  if to_regclass('public.amora_support_tickets') is not null
     or to_regclass('public.amora_support_ticket_audit') is not null
     or to_regprocedure('public.admin_list_support_tickets(text)') is not null
     or to_regprocedure('public.admin_reply_support_ticket(uuid,text,text)') is not null then
    raise exception 'A support inbox object already exists; inspect and reconcile it before applying this draft';
  end if;
end;
$preflight$;

begin;

create table public.amora_support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category text not null check (category in ('technical','account','membership','payment','privacy','other')),
  subject text not null check (length(trim(subject)) between 4 and 100),
  message text not null check (length(trim(message)) between 15 and 3000),
  status text not null default 'open' check (status in ('open','in_progress','resolved','closed')),
  staff_reply text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint amora_support_reply_length check (staff_reply is null or length(staff_reply) <= 3000)
);

create index amora_support_tickets_user_created_idx
  on public.amora_support_tickets(user_id, created_at desc);
create index amora_support_tickets_status_created_idx
  on public.amora_support_tickets(status, created_at desc);

alter table public.amora_support_tickets enable row level security;
create policy "Members create their own support requests"
  on public.amora_support_tickets for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Members read their own support requests"
  on public.amora_support_tickets for select to authenticated
  using ((select auth.uid()) = user_id);

revoke all on public.amora_support_tickets from public, anon;
grant insert, select on public.amora_support_tickets to authenticated;
grant all on public.amora_support_tickets to service_role;

create table public.amora_support_ticket_audit (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.amora_support_tickets(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  action text not null check (action in ('reply','status_change')),
  previous_status text,
  new_status text,
  created_at timestamptz not null default now()
);
alter table public.amora_support_ticket_audit enable row level security;
revoke all on public.amora_support_ticket_audit from public, anon, authenticated;
grant all on public.amora_support_ticket_audit to service_role;
create index amora_support_ticket_audit_ticket_created_idx
  on public.amora_support_ticket_audit(ticket_id, created_at desc);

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
as $fn$
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('support') then
    raise exception 'Support permission required' using errcode = '42501';
  end if;
  if p_status is null or p_status not in ('all','open','in_progress','resolved','closed') then
    raise exception 'Invalid support status' using errcode = '22023';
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
$fn$;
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
as $fn$
declare
  v_previous_status text;
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('support') then
    raise exception 'Support permission required' using errcode = '42501';
  end if;
  if p_ticket_id is null then
    raise exception 'Support ticket is required' using errcode = '22004';
  end if;
  if p_reply is null or length(trim(p_reply)) < 2 or length(p_reply) > 3000 then
    raise exception 'Reply must contain between 2 and 3000 characters' using errcode = '22023';
  end if;
  if p_status is null or p_status not in ('open','in_progress','resolved','closed') then
    raise exception 'Invalid support status' using errcode = '22023';
  end if;

  select status into v_previous_status
    from public.amora_support_tickets
   where id=p_ticket_id
   for update;
  if v_previous_status is null then
    raise exception 'Support ticket not found' using errcode = 'P0002';
  end if;

  update public.amora_support_tickets
     set staff_reply=trim(p_reply), status=p_status, updated_at=now()
   where id=p_ticket_id;

  insert into public.amora_support_ticket_audit
    (ticket_id,actor_id,action,previous_status,new_status)
  values
    (p_ticket_id,(select auth.uid()),'reply',v_previous_status,p_status);
end;
$fn$;
revoke all on function public.admin_reply_support_ticket(uuid,text,text) from public, anon;
grant execute on function public.admin_reply_support_ticket(uuid,text,text) to authenticated;

comment on table public.amora_support_tickets is
  'Private member support requests. Members can create/read their own tickets; owner and support staff use scoped RPCs.';
comment on table public.amora_support_ticket_audit is
  'Private support reply/status audit. Actor identity is unlinked on Auth account deletion.';

commit;
