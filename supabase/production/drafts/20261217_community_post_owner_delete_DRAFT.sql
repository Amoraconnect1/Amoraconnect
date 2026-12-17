-- AmoraConnect Group 9 — owner-scoped community post deletion.
-- Draft only. Apply after community schema, moderation and authorization migrations.

begin;

create or replace function public.delete_own_amora_community_post(p_post_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_deleted uuid;
begin
  if v_user is null then
    raise exception 'Please log in first.' using errcode = '28000';
  end if;
  if p_post_id is null then
    raise exception 'A community post is required.' using errcode = '22023';
  end if;

  delete from public.amora_community_posts post
  where post.id = p_post_id
    and post.user_id = v_user
  returning post.id into v_deleted;

  return v_deleted is not null;
end;
$function$;

revoke all on function public.delete_own_amora_community_post(uuid) from public,anon,service_role;
grant execute on function public.delete_own_amora_community_post(uuid) to authenticated;

commit;
