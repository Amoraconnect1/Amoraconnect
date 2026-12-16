-- Private support requests submitted by signed-in members.
begin;

create table if not exists public.amora_support_tickets (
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

create index if not exists amora_support_tickets_user_created_idx
  on public.amora_support_tickets(user_id, created_at desc);
create index if not exists amora_support_tickets_status_created_idx
  on public.amora_support_tickets(status, created_at desc);

alter table public.amora_support_tickets enable row level security;
drop policy if exists "Members create their own support requests" on public.amora_support_tickets;
create policy "Members create their own support requests"
  on public.amora_support_tickets for insert to authenticated
  with check (auth.uid() = user_id);
drop policy if exists "Members read their own support requests" on public.amora_support_tickets;
create policy "Members read their own support requests"
  on public.amora_support_tickets for select to authenticated
  using (auth.uid() = user_id);

revoke all on public.amora_support_tickets from public, anon;
grant insert, select on public.amora_support_tickets to authenticated;
grant all on public.amora_support_tickets to service_role;

comment on table public.amora_support_tickets is
  'Private support requests. Members can create and read only their own tickets; staff access must use a trusted server-side role.';

commit;
