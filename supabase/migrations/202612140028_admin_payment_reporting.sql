-- Private Amora admin payment and revenue reporting.
-- Staged for prelaunch only. Apply to a separate development database after review.
begin;
create or replace function public.admin_get_payment_overview()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_result jsonb;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  select jsonb_build_object(
    'currency','KES',
    'all_time_successful_kes',coalesce(sum(p.amount_kes) filter(where p.status='successful'),0),
    'month_successful_kes',coalesce(sum(p.amount_kes) filter(where p.status='successful' and p.paid_at >= date_trunc('month',now())),0),
    'successful_count',count(*) filter(where p.status='successful'),
    'pending_count',count(*) filter(where p.status='pending'),
    'failed_count',count(*) filter(where p.status='failed'),
    'refunded_count',count(*) filter(where p.status='refunded'),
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
  ) into v_result from public.membership_payments p;
  return v_result;
end;
$$;
revoke all on function public.admin_get_payment_overview() from public,anon;
grant execute on function public.admin_get_payment_overview() to authenticated;
commit;
