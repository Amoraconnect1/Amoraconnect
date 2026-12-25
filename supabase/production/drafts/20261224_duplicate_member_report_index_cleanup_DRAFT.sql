-- Remove the confirmed duplicate member_reports status/created_at index.
-- DRAFT ONLY. Live catalog inspection on 2026-12-24 confirmed both indexes
-- have identical definitions. The admin_queue index has recorded scans; the
-- status_created duplicate had zero scans at inspection time.
-- Do not apply unless the preflight confirms the exact current definitions.

begin;

do $preflight$
declare
  v_keep text;
  v_drop text;
begin
  if to_regclass('public.member_reports') is null then
    raise exception 'Expected public.member_reports table is missing';
  end if;
  if to_regclass('public.member_reports_admin_queue_idx') is null
     or to_regclass('public.member_reports_status_created_idx') is null then
    raise exception 'Expected both duplicate report indexes before cleanup';
  end if;

  select pg_get_indexdef('public.member_reports_admin_queue_idx'::regclass)
    into v_keep;
  select replace(
    pg_get_indexdef('public.member_reports_status_created_idx'::regclass),
    'member_reports_status_created_idx',
    'member_reports_admin_queue_idx'
  ) into v_drop;

  if v_keep is distinct from v_drop then
    raise exception 'Report indexes are not exact duplicates; refusing to drop either index';
  end if;
end
$preflight$;

drop index public.member_reports_status_created_idx;

commit;
