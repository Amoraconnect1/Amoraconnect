-- Immutable owner-visible audit trail for staff permission changes.
-- Apply only to an isolated development database after 202612140031_admin_staff_permissions.sql.
begin;
create table if not exists public.amora_admin_staff_permission_audit (
 id uuid primary key default gen_random_uuid(),
 target_user_id uuid,
 actor_id uuid,
 action text not null check(action in ('granted','updated','revoked')),
 role text,
 permissions text[] not null default '{}',
 created_at timestamptz not null default now()
);
create index if not exists amora_staff_permission_audit_created_idx
 on public.amora_admin_staff_permission_audit(created_at desc);
alter table public.amora_admin_staff_permission_audit enable row level security;
revoke all on public.amora_admin_staff_permission_audit from public,anon,authenticated;
grant all on public.amora_admin_staff_permission_audit to service_role;

create or replace function public.capture_amora_staff_permission_change()
returns trigger
language plpgsql security definer set search_path=''
as $$
declare v_action text; v_user uuid; v_role text; v_permissions text[];
begin
 if tg_op='INSERT' then
  v_action:='granted'; v_user:=new.user_id; v_role:=new.role; v_permissions:=new.permissions;
 elsif tg_op='UPDATE' then
  v_action:='updated'; v_user:=new.user_id; v_role:=new.role; v_permissions:=new.permissions;
 else
  v_action:='revoked'; v_user:=old.user_id; v_role:=old.role; v_permissions:=old.permissions;
 end if;
 insert into public.amora_admin_staff_permission_audit(target_user_id,actor_id,action,role,permissions)
 values(v_user,(select auth.uid()),v_action,v_role,coalesce(v_permissions,'{}'::text[]));
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$$;
revoke all on function public.capture_amora_staff_permission_change() from public,anon,authenticated;
drop trigger if exists amora_staff_permission_audit_trigger on public.amora_admin_staff_permissions;
create trigger amora_staff_permission_audit_trigger
 after insert or update or delete on public.amora_admin_staff_permissions
 for each row execute function public.capture_amora_staff_permission_change();

create or replace function public.admin_list_staff_permission_audit(p_limit integer default 50)
returns table(id uuid,target_user_id uuid,actor_id uuid,action text,role text,permissions text[],created_at timestamptz)
language plpgsql stable security definer set search_path=''
as $$
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_limit is null or p_limit<1 or p_limit>100 then raise exception 'Limit must be between 1 and 100'; end if;
 return query select a.id,a.target_user_id,a.actor_id,a.action,a.role,a.permissions,a.created_at
 from public.amora_admin_staff_permission_audit a order by a.created_at desc limit p_limit;
end;
$$;
revoke all on function public.admin_list_staff_permission_audit(integer) from public,anon;
grant execute on function public.admin_list_staff_permission_audit(integer) to authenticated;
commit;
