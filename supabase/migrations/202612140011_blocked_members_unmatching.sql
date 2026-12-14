-- AmoraConnect: member-controlled blocks and secure unmatching.
-- Keep on pre-launch branch; apply only to a separate development database.
begin;

create or replace function public.unmatch_amora_member(p_match_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  removed_match_id uuid;
  current_user_id uuid := (select auth.uid());
begin
  if current_user_id is null then
    raise exception 'Authentication required';
  end if;

  delete from public.profile_likes l
  where (l.from_user_id = current_user_id and l.to_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  )) or (l.to_user_id = current_user_id and l.from_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  ));

  delete from public.matches m
  where m.id = p_match_id
    and (m.user_a = current_user_id or m.user_b = current_user_id)
  returning m.id into removed_match_id;

  return removed_match_id is not null;
end;
$$;
revoke all on function public.unmatch_amora_member(uuid) from public, anon;
grant execute on function public.unmatch_amora_member(uuid) to authenticated;

create or replace function public.remove_match_after_block()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.profile_likes l
  where (l.from_user_id = new.blocker_id and l.to_user_id = new.blocked_user_id)
     or (l.from_user_id = new.blocked_user_id and l.to_user_id = new.blocker_id);

  delete from public.matches m
  where (m.user_a = new.blocker_id and m.user_b = new.blocked_user_id)
     or (m.user_a = new.blocked_user_id and m.user_b = new.blocker_id);

  return new;
end;
$$;
drop trigger if exists user_blocks_remove_existing_match on public.user_blocks;
create trigger user_blocks_remove_existing_match
after insert on public.user_blocks
for each row execute function public.remove_match_after_block();

commit;
