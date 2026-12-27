-- AMORA STAFF ADMINISTRATION AND PERMISSION BOUNDARIES
-- DRAFT ONLY. Isolated-test validation required; do not apply to production yet.
begin;
create table if not exists public.amora_admin_staff (
 user_id uuid primary key references auth.users(id) on delete cascade,
 staff_role text not null check (staff_role in ('analyst','moderator','support')),
 granted_by uuid references auth.users(id) on delete set null,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table public.amora_admin_staff enable row level security;
revoke all on public.amora_admin_staff from public,anon,authenticated;
grant all on public.amora_admin_staff to service_role;
create table if not exists public.amora_admin_staff_audit (
 id uuid primary key default gen_random_uuid(),
 actor_id uuid references auth.users(id) on delete set null,
 target_user_id uuid references auth.users(id) on delete set null,
 action text not null check(action in ('granted','role_changed','revoked')),
 previous_role text,new_role text,created_at timestamptz not null default now()
);
alter table public.amora_admin_staff_audit enable row level security;
revoke all on public.amora_admin_staff_audit from public,anon,authenticated;
grant all on public.amora_admin_staff_audit to service_role;
-- Keep staff audit history without making account deletion depend on a retained
-- actor/target identity. Staff membership itself is still removed with the user.
alter table public.amora_admin_staff alter column granted_by drop not null;
alter table public.amora_admin_staff drop constraint if exists amora_admin_staff_granted_by_fkey;
alter table public.amora_admin_staff add constraint amora_admin_staff_granted_by_fkey
 foreign key (granted_by) references auth.users(id) on delete set null;
alter table public.amora_admin_staff_audit alter column actor_id drop not null;
alter table public.amora_admin_staff_audit alter column target_user_id drop not null;
alter table public.amora_admin_staff_audit drop constraint if exists amora_admin_staff_audit_actor_id_fkey;
alter table public.amora_admin_staff_audit drop constraint if exists amora_admin_staff_audit_target_user_id_fkey;
alter table public.amora_admin_staff_audit
 add constraint amora_admin_staff_audit_actor_id_fkey foreign key (actor_id) references auth.users(id) on delete set null,
 add constraint amora_admin_staff_audit_target_user_id_fkey foreign key (target_user_id) references auth.users(id) on delete set null;

create or replace function public.is_amora_staff(p_permission text)
returns boolean language sql stable security definer set search_path=''
as $fn$
 select coalesce((select auth.uid()) is not null and (
  exists(select 1 from public.amora_admins a where a.user_id=(select auth.uid()))
  or exists(select 1 from public.amora_admin_staff s where s.user_id=(select auth.uid())
   and ((s.staff_role='analyst' and p_permission='analytics')
    or (s.staff_role='moderator' and p_permission='reports')
    or (s.staff_role='support' and p_permission='support')))
 ),false);
$fn$;
revoke all on function public.is_amora_staff(text) from public,anon;
grant execute on function public.is_amora_staff(text) to authenticated;

-- The already-live dashboard core predates the staff roles and is owner-only.
-- Replace only the report queue/review RPC authorization so moderator staff
-- receive the report permission while analysts/support remain excluded.
create or replace function public.admin_list_member_reports()
returns table(
 report_id uuid,
 reported_user_id uuid,
 reported_username text,
 reported_display_name text,
 reporter_username text,
 reporter_display_name text,
 reason text,
 details text,
 status text,
 created_at timestamptz
)
language plpgsql stable security definer set search_path=''
as $fn$
begin
 if not public.is_amora_staff('reports') then
  raise exception 'Administrator access required' using errcode='42501';
 end if;
 return query
  select r.id,r.reported_user_id,reported.username,reported.display_name,
         reporter.username,reporter.display_name,r.reason,r.details,r.status,r.created_at
  from public.member_reports r
  left join public.profiles reported on reported.id=r.reported_user_id
  left join public.profiles reporter on reporter.id=r.reporter_id
  where r.status in ('pending','reviewing')
  order by case when r.status='pending' then 0 else 1 end,r.created_at asc
  limit 100;
end;
$fn$;
revoke all on function public.admin_list_member_reports() from public,anon;
grant execute on function public.admin_list_member_reports() to authenticated;

create or replace function public.admin_review_member_report(
 p_report_id uuid,
 p_status text,
 p_review_note text default null
)
returns void
language plpgsql security definer set search_path=''
as $fn$
declare v_report_id uuid; v_previous_status text;
begin
 if not public.is_amora_staff('reports') then
  raise exception 'Administrator access required' using errcode='42501';
 end if;
 if p_status is null or p_status not in ('reviewing','resolved','dismissed') then
  raise exception 'Invalid report status' using errcode='22023';
 end if;
 if p_review_note is not null and char_length(p_review_note)>500 then
  raise exception 'Review note is too long' using errcode='22001';
 end if;
 select status into v_previous_status
 from public.member_reports
 where id=p_report_id and status in ('pending','reviewing')
 for update;
 if v_previous_status is null then
  raise exception 'Pending or reviewing report was not found' using errcode='P0002';
 end if;
 update public.member_reports set status=p_status,reviewed_at=now()
 where id=p_report_id returning id into v_report_id;
 insert into public.member_report_reviews(
  report_id,reviewer_id,previous_status,new_status,review_note
 ) values (
  v_report_id,(select auth.uid()),v_previous_status,p_status,nullif(trim(p_review_note),'')
 );
end;
$fn$;
revoke all on function public.admin_review_member_report(uuid,text,text) from public,anon;
grant execute on function public.admin_review_member_report(uuid,text,text) to authenticated;
create or replace function public.admin_list_amora_staff()
returns table(user_id uuid,staff_role text,created_at timestamptz,updated_at timestamptz)
language plpgsql stable security definer set search_path=''
as $fn$
begin
 if not public.is_amora_admin() then raise exception 'Owner access required' using errcode='42501'; end if;
 return query select s.user_id,s.staff_role,s.created_at,s.updated_at from public.amora_admin_staff s order by s.created_at desc;
end;$fn$;
revoke all on function public.admin_list_amora_staff() from public,anon;
grant execute on function public.admin_list_amora_staff() to authenticated;
create or replace function public.admin_set_amora_staff(p_user_id uuid,p_role text)
returns void language plpgsql security definer set search_path=''
as $fn$
declare v_old text;
begin
 if not public.is_amora_admin() then raise exception 'Owner access required' using errcode='42501'; end if;
 if p_user_id is null or p_user_id=(select auth.uid()) or p_role is null or p_role not in ('analyst','moderator','support') then
  raise exception 'Invalid staff account or role' using errcode='22023'; end if;
 if not exists(select 1 from auth.users u where u.id=p_user_id) then raise exception 'Member account not found' using errcode='P0002'; end if;
 select staff_role into v_old from public.amora_admin_staff where user_id=p_user_id for update;
 insert into public.amora_admin_staff(user_id,staff_role,granted_by) values(p_user_id,p_role,(select auth.uid()))
 on conflict(user_id) do update set staff_role=excluded.staff_role,granted_by=excluded.granted_by,updated_at=now();
 insert into public.amora_admin_staff_audit(actor_id,target_user_id,action,previous_role,new_role)
 values((select auth.uid()),p_user_id,case when v_old is null then 'granted' else 'role_changed' end,v_old,p_role);
end;$fn$;
revoke all on function public.admin_set_amora_staff(uuid,text) from public,anon;
grant execute on function public.admin_set_amora_staff(uuid,text) to authenticated;
create or replace function public.admin_revoke_amora_staff(p_user_id uuid)
returns void language plpgsql security definer set search_path=''
as $fn$
declare v_old text;
begin
 if not public.is_amora_admin() then raise exception 'Owner access required' using errcode='42501'; end if;
 if p_user_id is null then raise exception 'Member account required' using errcode='22004'; end if;
 delete from public.amora_admin_staff where user_id=p_user_id returning staff_role into v_old;
 if v_old is null then raise exception 'Staff account not found' using errcode='P0002'; end if;
 insert into public.amora_admin_staff_audit(actor_id,target_user_id,action,previous_role,new_role)
 values((select auth.uid()),p_user_id,'revoked',v_old,null);
end;$fn$;
revoke all on function public.admin_revoke_amora_staff(uuid) from public,anon;
grant execute on function public.admin_revoke_amora_staff(uuid) to authenticated;
commit;
