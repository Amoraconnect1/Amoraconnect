-- AmoraConnect Group 11 — paginated member-report moderation queue.
-- Draft only. Apply after admin/staff scope and member-report schema migrations.

begin;

create or replace function public.admin_list_member_reports_page(
  p_status text default 'all',
  p_search text default '',
  p_limit integer default 25,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_limit integer := greatest(1, least(coalesce(p_limit,25),50));
  v_offset integer := greatest(0,coalesce(p_offset,0));
  v_search text := left(trim(coalesce(p_search,'')),120);
  v_result jsonb;
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then
    raise exception 'Moderation permission required' using errcode = '42501';
  end if;
  if p_status not in ('all','pending','reviewing') then
    raise exception 'Invalid report status filter' using errcode = '22023';
  end if;

  with filtered as (
    select r.id as report_id,
           r.reported_user_id,
           reported.username as reported_username,
           reported.display_name as reported_display_name,
           reporter.username as reporter_username,
           reporter.display_name as reporter_display_name,
           exists (
             select 1 from public.matches m
             where (m.user_a=r.reporter_id and m.user_b=r.reported_user_id)
                or (m.user_b=r.reporter_id and m.user_a=r.reported_user_id)
           ) as has_match_context,
           exists (
             select 1 from public.user_blocks b
             where (b.blocker_id=r.reporter_id and b.blocked_user_id=r.reported_user_id)
                or (b.blocker_id=r.reported_user_id and b.blocked_user_id=r.reporter_id)
           ) as has_block_context,
           r.reason,r.details,r.status,r.created_at
    from public.member_reports r
    left join public.profiles reported on reported.id=r.reported_user_id
    left join public.profiles reporter on reporter.id=r.reporter_id
    where r.status in ('pending','reviewing')
      and (p_status='all' or r.status=p_status)
      and (
        v_search=''
        or coalesce(reported.username,'') ilike '%'||v_search||'%'
        or coalesce(reported.display_name,'') ilike '%'||v_search||'%'
        or coalesce(reporter.username,'') ilike '%'||v_search||'%'
        or coalesce(reporter.display_name,'') ilike '%'||v_search||'%'
        or r.reason ilike '%'||v_search||'%'
        or coalesce(r.details,'') ilike '%'||v_search||'%'
      )
  )
  select jsonb_build_object(
    'total_count',(select count(*) from filtered),
    'reports',coalesce((
      select jsonb_agg(to_jsonb(page) order by page.created_at asc,page.report_id asc)
      from (
        select * from filtered
        order by created_at asc,report_id asc
        limit v_limit offset v_offset
      ) page
    ),'[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$function$;

revoke all on function public.admin_list_member_reports_page(text,text,integer,integer) from public,anon;
grant execute on function public.admin_list_member_reports_page(text,text,integer,integer) to authenticated;


-- Support workspace pagination is available to owner admins and support-scoped staff only.
create or replace function public.admin_list_support_tickets_page(
  p_status text default 'all',
  p_search text default '',
  p_limit integer default 25,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_limit integer := greatest(1,least(coalesce(p_limit,25),50));
  v_offset integer := greatest(0,coalesce(p_offset,0));
  v_search text := left(trim(coalesce(p_search,'')),120);
  v_result jsonb;
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('support') then
    raise exception 'Support permission required' using errcode = '42501';
  end if;
  if p_status not in ('all','open','in_progress','resolved','closed') then
    raise exception 'Invalid support status filter' using errcode = '22023';
  end if;

  with filtered as (
    select t.id as ticket_id,t.user_id as member_id,t.category,t.subject,t.message,
           t.status as ticket_status,t.staff_reply,t.created_at,t.updated_at,
           p.username as member_username,p.display_name as member_display_name
    from public.amora_support_tickets t
    left join public.profiles p on p.id=t.user_id
    where (p_status='all' or t.status=p_status)
      and (
        v_search=''
        or t.subject ilike '%'||v_search||'%'
        or t.message ilike '%'||v_search||'%'
        or t.category ilike '%'||v_search||'%'
        or coalesce(p.username,'') ilike '%'||v_search||'%'
        or coalesce(p.display_name,'') ilike '%'||v_search||'%'
      )
  )
  select jsonb_build_object(
    'total_count',(select count(*) from filtered),
    'tickets',coalesce((
      select jsonb_agg(to_jsonb(page) order by
        case when page.ticket_status in ('open','in_progress') then 0 else 1 end,
        page.created_at desc,page.ticket_id desc)
      from (
        select * from filtered
        order by case when ticket_status in ('open','in_progress') then 0 else 1 end,
                 created_at desc,ticket_id desc
        limit v_limit offset v_offset
      ) page
    ),'[]'::jsonb)
  ) into v_result;
  return v_result;
end;
$function$;

revoke all on function public.admin_list_support_tickets_page(text,text,integer,integer) from public,anon;
grant execute on function public.admin_list_support_tickets_page(text,text,integer,integer) to authenticated;


-- Owner-only, searchable activity history with bounded pagination.
create or replace function public.admin_list_activity_log_page(
  p_search text default '',
  p_limit integer default 25,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_limit integer := greatest(1,least(coalesce(p_limit,25),50));
  v_offset integer := greatest(0,coalesce(p_offset,0));
  v_search text := left(trim(coalesce(p_search,'')),120);
  v_result jsonb;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  with filtered as (
    select l.id as activity_id,l.actor_id,l.action,l.ticket_id,
           l.previous_status,l.new_status,l.created_at
    from public.amora_admin_activity_log l
    where v_search=''
      or l.action ilike '%'||v_search||'%'
      or l.actor_id::text ilike '%'||v_search||'%'
      or coalesce(l.ticket_id::text,'') ilike '%'||v_search||'%'
      or coalesce(l.previous_status,'') ilike '%'||v_search||'%'
      or coalesce(l.new_status,'') ilike '%'||v_search||'%'
  )
  select jsonb_build_object(
    'total_count',(select count(*) from filtered),
    'entries',coalesce((
      select jsonb_agg(to_jsonb(page) order by page.created_at desc,page.activity_id desc)
      from (
        select * from filtered
        order by created_at desc,activity_id desc
        limit v_limit offset v_offset
      ) page
    ),'[]'::jsonb)
  ) into v_result;
  return v_result;
end;
$function$;

revoke all on function public.admin_list_activity_log_page(text,integer,integer) from public,anon;
grant execute on function public.admin_list_activity_log_page(text,integer,integer) to authenticated;


-- Unified owner-admin payment totals include both recurring membership charges
-- and one-time paid skin purchases. The detailed paginated table remains membership-only.
create or replace function public.admin_get_payment_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_result jsonb;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  with all_payments as (
    select amount_kes,status,paid_at,'membership'::text as kind
    from public.membership_payments
    union all
    select amount_kes,status,paid_at,'skin'::text as kind
    from public.profile_skin_purchases
  )
  select jsonb_build_object(
    'currency','KES',
    'all_time_successful_kes',coalesce(sum(amount_kes) filter(where status='successful'),0),
    'month_successful_kes',coalesce(sum(amount_kes) filter(where status='successful' and paid_at >= date_trunc('month',now())),0),
    'successful_count',count(*) filter(where status='successful'),
    'pending_count',count(*) filter(where status='pending'),
    'failed_count',count(*) filter(where status='failed'),
    'refunded_count',count(*) filter(where status='refunded'),
    'captured_unapplied_count',count(*) filter(where status='captured_unapplied'),
    'skin_successful_kes',coalesce(sum(amount_kes) filter(where kind='skin' and status='successful'),0),
    'skin_successful_count',count(*) filter(where kind='skin' and status='successful'),
    'recent_payments',coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference',r.reference,'plan',r.plan,'amount_kes',r.amount_kes,
        'status',r.status,'created_at',r.created_at,'paid_at',r.paid_at,
        'username',r.username,'display_name',r.display_name
      ) order by r.created_at desc)
      from (
        select mp.reference,mp.plan,mp.amount_kes,mp.status,mp.created_at,mp.paid_at,
               pr.username,pr.display_name
        from public.membership_payments mp
        left join public.profiles pr on pr.id=mp.user_id
        order by mp.created_at desc limit 25
      ) r
    ),'[]'::jsonb)
  ) into v_result
  from all_payments;

  return v_result;
end;
$function$;

revoke all on function public.admin_get_payment_overview() from public,anon;
grant execute on function public.admin_get_payment_overview() to authenticated;

commit;
