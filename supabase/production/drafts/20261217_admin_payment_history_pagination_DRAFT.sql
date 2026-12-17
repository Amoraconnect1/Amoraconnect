-- AmoraConnect Group 11 — owner-admin payment history pagination.
-- Draft only. Apply after the admin/staff authorization foundation and payment schema.
-- The RPC is owner-admin only; payment rows remain read-only.

begin;

create or replace function public.admin_list_membership_payments(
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
  v_limit integer := greatest(1, least(coalesce(p_limit,25),100));
  v_offset integer := greatest(0, coalesce(p_offset,0));
  v_search text := left(trim(coalesce(p_search,'')),120);
  v_result jsonb;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if p_status not in ('all','pending','successful','failed','refunded','captured_unapplied') then
    raise exception 'Invalid payment status filter' using errcode = '22023';
  end if;

  with filtered as (
    select mp.reference,mp.plan,mp.amount_kes,mp.currency,mp.status,
           mp.created_at,mp.paid_at,
           coalesce(pr.display_name,pr.username,'Deleted member') as member_label,
           coalesce(pr.username,'') as username
    from public.membership_payments mp
    left join public.profiles pr on pr.id=mp.user_id
    where (p_status='all' or mp.status=p_status)
      and (
        v_search=''
        or mp.reference ilike '%' || v_search || '%'
        or mp.plan ilike '%' || v_search || '%'
        or coalesce(pr.username,'') ilike '%' || v_search || '%'
        or coalesce(pr.display_name,'') ilike '%' || v_search || '%'
      )
  )
  select jsonb_build_object(
    'total_count',(select count(*) from filtered),
    'payments',coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference',page.reference,
        'plan',page.plan,
        'amount_kes',page.amount_kes,
        'currency',page.currency,
        'status',page.status,
        'created_at',page.created_at,
        'paid_at',page.paid_at,
        'member_label',page.member_label,
        'username',page.username
      ) order by page.created_at desc,page.reference desc)
      from (
        select * from filtered
        order by created_at desc,reference desc
        limit v_limit offset v_offset
      ) page
    ),'[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$function$;

revoke all on function public.admin_list_membership_payments(text,text,integer,integer) from public,anon;
grant execute on function public.admin_list_membership_payments(text,text,integer,integer) to authenticated;

commit;
