-- AMORA GROUP 1 — OWNER ADMIN DASHBOARD CORE
-- DRAFT ONLY. Not applied to production.
-- Depends on the separately validated admin/helper foundation.
-- Preserves reporter-only RLS and the live public settings view/RPC.

begin;

alter table public.member_reports
  add column if not exists reviewed_by uuid references auth.users(id) on delete set null,
  add column if not exists review_note text;

do $amora$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.member_reports'::regclass
      and conname='member_reports_review_note_limit'
  ) then
    alter table public.member_reports
      add constraint member_reports_review_note_limit
      check (review_note is null or char_length(review_note)<=500);
  end if;
end
$amora$;

create index if not exists member_reports_admin_queue_idx
  on public.member_reports(status,created_at desc);

create or replace function public.admin_list_amora_settings()
returns table (
  setting_key text,
  setting_value boolean,
  updated_by uuid,
  updated_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $amora$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  return query
    select s.setting_key,s.setting_value,s.updated_by,s.updated_at
    from public.amora_global_settings s
    where s.setting_key in (
      'discover_enabled','moments_enabled','communities_enabled',
      'group_dates_enabled','events_enabled','music_enabled',
      'premium_memberships_enabled','maintenance_mode'
    )
    order by s.setting_key;
end;
$amora$;
revoke all on function public.admin_list_amora_settings() from public,anon;
grant execute on function public.admin_list_amora_settings() to authenticated;

create or replace function public.admin_update_amora_setting(
  p_setting_key text,
  p_setting_value boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $amora$
declare v_key text;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  if p_setting_key is null or p_setting_key not in (
    'discover_enabled','moments_enabled','communities_enabled',
    'group_dates_enabled','events_enabled','music_enabled',
    'premium_memberships_enabled','maintenance_mode'
  ) then
    raise exception 'Unsupported Amora setting' using errcode='22023';
  end if;
  if p_setting_value is null then
    raise exception 'Setting value is required' using errcode='22004';
  end if;

  update public.amora_global_settings
     set setting_value=p_setting_value,
         updated_by=(select auth.uid()),
         updated_at=now()
   where setting_key=p_setting_key
   returning setting_key into v_key;

  if v_key is null then
    raise exception 'Amora setting was not found' using errcode='P0002';
  end if;
end;
$amora$;
revoke all on function public.admin_update_amora_setting(text,boolean) from public,anon;
grant execute on function public.admin_update_amora_setting(text,boolean) to authenticated;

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
language plpgsql
stable
security definer
set search_path = ''
as $amora$
begin
  if not public.is_amora_admin() then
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
$amora$;
revoke all on function public.admin_list_member_reports() from public,anon;
grant execute on function public.admin_list_member_reports() to authenticated;

create or replace function public.admin_review_member_report(
  p_report_id uuid,
  p_status text,
  p_review_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $amora$
declare v_report_id uuid;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  if p_status is null or p_status not in ('reviewing','resolved','dismissed') then
    raise exception 'Invalid report status' using errcode='22023';
  end if;
  if p_review_note is not null and char_length(p_review_note)>500 then
    raise exception 'Review note is too long' using errcode='22001';
  end if;

  update public.member_reports
     set status=p_status,
         reviewed_at=now(),
         reviewed_by=(select auth.uid()),
         review_note=nullif(trim(p_review_note),'')
   where id=p_report_id
     and status in ('pending','reviewing')
   returning id into v_report_id;

  if v_report_id is null then
    raise exception 'Pending or reviewing report was not found' using errcode='P0002';
  end if;
end;
$amora$;
revoke all on function public.admin_review_member_report(uuid,text,text) from public,anon;
grant execute on function public.admin_review_member_report(uuid,text,text) to authenticated;

commit;
