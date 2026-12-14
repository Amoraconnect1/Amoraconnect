-- AmoraConnect owner-managed staff permission registry.
-- This registry does not add staff to amora_admins; existing privileged admin RPCs stay owner-only.
-- Stage on amora-prelaunch. Apply only to an isolated development database.
begin;
create table if not exists public.amora_admin_staff_permissions (
 user_id uuid primary key references auth.users(id) on delete cascade,
 role text not null check(role in ('moderator','support','trust_safety')),
 permissions text[] not null default '{}',
 granted_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint amora_staff_permissions_allowed check (
  permissions <@ array['support','moderation','verification','member_lookup','payments_view','health_view']::text[]
 )
);
alter table public.amora_admin_staff_permissions enable row level security;
revoke all on public.amora_admin_staff_permissions from public,anon,authenticated;
grant all on public.amora_admin_staff_permissions to service_role;

create or replace function public.admin_list_staff_permissions()
returns table(user_id uuid,role text,permissions text[],granted_by uuid,created_at timestamptz,updated_at timestamptz)
language plpgsql stable security definer set search_path=''
as $$
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 return query select s.user_id,s.role,s.permissions,s.granted_by,s.created_at,s.updated_at
 from public.amora_admin_staff_permissions s order by s.created_at desc;
end;
$$;
revoke all on function public.admin_list_staff_permissions() from public,anon;
grant execute on function public.admin_list_staff_permissions() to authenticated;

create or replace function public.admin_set_staff_permissions(p_user_id uuid,p_role text,p_permissions text[])
returns void
language plpgsql security definer set search_path=''
as $$
declare v_permissions text[];
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_user_id is null or p_user_id=(select auth.uid()) then raise exception 'Choose another member account for staff access'; end if;
 if p_role is null or p_role not in ('moderator','support','trust_safety') then raise exception 'Invalid staff role'; end if;
 if p_permissions is null or cardinality(p_permissions)<1 or cardinality(p_permissions)>6 then raise exception 'Choose between one and six permission scopes'; end if;
 if exists(select 1 from unnest(p_permissions) p where p not in ('support','moderation','verification','member_lookup','payments_view','health_view')) then
  raise exception 'One or more permission scopes are not allowed';
 end if;
 select array_agg(distinct p order by p) into v_permissions from unnest(p_permissions) p;
 insert into public.amora_admin_staff_permissions(user_id,role,permissions,granted_by)
 values(p_user_id,p_role,v_permissions,(select auth.uid()))
 on conflict(user_id) do update set role=excluded.role,permissions=excluded.permissions,granted_by=excluded.granted_by,updated_at=now();
end;
$$;
revoke all on function public.admin_set_staff_permissions(uuid,text,text[]) from public,anon;
grant execute on function public.admin_set_staff_permissions(uuid,text,text[]) to authenticated;

create or replace function public.admin_revoke_staff_permissions(p_user_id uuid)
returns void
language plpgsql security definer set search_path=''
as $$
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_user_id is null then raise exception 'Staff user ID is required'; end if;
 delete from public.amora_admin_staff_permissions where user_id=p_user_id;
end;
$$;
revoke all on function public.admin_revoke_staff_permissions(uuid) from public,anon;
grant execute on function public.admin_revoke_staff_permissions(uuid) to authenticated;
commit;

-- IMPORTANT: these rows are permission assignments only. Do not change is_amora_admin()
-- to include staff. Each staff-facing RPC must separately check its matching scope
-- using the permission registry before staff access can be enabled.
