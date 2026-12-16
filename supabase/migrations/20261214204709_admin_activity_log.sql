-- Private admin activity feed for support actions.
-- Stage on amora-prelaunch; apply only to an isolated development database first.
begin;
create table if not exists public.amora_admin_activity_log (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references auth.users(id) on delete restrict,
  action text not null check (action in ('reply','status_change')),
  ticket_id uuid not null references public.amora_support_tickets(id) on delete restrict,
  previous_status text,
  new_status text,
  created_at timestamptz not null default now()
);
create index if not exists amora_admin_activity_log_created_idx on public.amora_admin_activity_log(created_at desc);
alter table public.amora_admin_activity_log enable row level security;
revoke all on public.amora_admin_activity_log from public, anon, authenticated;
grant all on public.amora_admin_activity_log to service_role;
create or replace function public.capture_amora_support_admin_activity()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.amora_admin_activity_log(actor_id,action,ticket_id,previous_status,new_status,created_at)
  values(new.actor_id,new.action,new.ticket_id,new.previous_status,new.new_status,new.created_at);
  return new;
end;
$$;
revoke all on function public.capture_amora_support_admin_activity() from public, anon, authenticated;
drop trigger if exists capture_amora_support_admin_activity on public.amora_support_ticket_audit;
create trigger capture_amora_support_admin_activity after insert on public.amora_support_ticket_audit
for each row execute function public.capture_amora_support_admin_activity();
create or replace function public.admin_list_activity_log(p_limit integer default 50)
returns table(activity_id uuid,actor_id uuid,action text,ticket_id uuid,previous_status text,new_status text,created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  if p_limit is null or p_limit<1 or p_limit>100 then raise exception 'Limit must be between 1 and 100'; end if;
  return query select l.id,l.actor_id,l.action,l.ticket_id,l.previous_status,l.new_status,l.created_at
    from public.amora_admin_activity_log l order by l.created_at desc limit p_limit;
end;
$$;
revoke all on function public.admin_list_activity_log(integer) from public, anon;
grant execute on function public.admin_list_activity_log(integer) to authenticated;
commit;
