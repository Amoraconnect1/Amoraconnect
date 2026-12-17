-- AmoraConnect candidate migration — DRAFT, staging only.
-- Allow a member to delete only their own Moment comment through a narrowly scoped RPC.
-- Do not apply to production until the full ordered migration sequence is tested.

begin;

create or replace function public.delete_own_moment_comment(p_comment_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_deleted_id uuid;
begin
  if v_user is null then
    raise exception 'Please log in first.' using errcode = '28000';
  end if;
  if p_comment_id is null then
    raise exception 'A comment is required.' using errcode = '22023';
  end if;

  delete from public.moment_comments c
  where c.id = p_comment_id
    and c.user_id = v_user
  returning c.id into v_deleted_id;

  return v_deleted_id is not null;
end;
$function$;

revoke all on function public.delete_own_moment_comment(uuid) from public, anon, service_role;
grant execute on function public.delete_own_moment_comment(uuid) to authenticated;

commit;
