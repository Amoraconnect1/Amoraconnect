-- AmoraConnect TURN credential authorization and rate limiting — DRAFT ONLY.
-- Run after Group 2 conversation/match/block schema and Group 3 app-availability helper.
-- The Edge Function must authenticate the member with auth.getUser() first, then
-- call this RPC with service_role. No client role may call this function directly.

begin;

do $preflight$
begin
  if to_regclass('public.conversations') is null
     or to_regclass('public.matches') is null
     or to_regclass('public.user_blocks') is null
     or to_regprocedure('public.is_amora_app_available()') is null then
    raise exception 'TURN authorization migration requires conversation, match, block and app-availability foundations';
  end if;
end
$preflight$;

create table if not exists public.amora_turn_credential_rate_limits (
  user_id uuid primary key references auth.users(id) on delete cascade,
  window_started_at timestamptz not null default now(),
  request_count integer not null default 0 check (request_count between 0 and 11),
  updated_at timestamptz not null default now()
);
alter table public.amora_turn_credential_rate_limits enable row level security;
revoke all on public.amora_turn_credential_rate_limits from public, anon, authenticated, service_role;

create or replace function public.authorize_amora_turn_credentials(
  p_user_id uuid,
  p_conversation_id uuid
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_other_user uuid;
  v_request_count integer;
begin
  if p_user_id is null or p_conversation_id is null then
    return 'invalid_request';
  end if;

  select case when m.user_a = p_user_id then m.user_b else m.user_a end
    into v_other_user
  from public.conversations c
  join public.matches m on m.id = c.match_id
  where c.id = p_conversation_id
    and p_user_id in (m.user_a,m.user_b)
  limit 1;

  if v_other_user is null then
    return 'not_participant';
  end if;

  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = p_user_id and b.blocked_user_id = v_other_user)
       or (b.blocker_id = v_other_user and b.blocked_user_id = p_user_id)
  ) then
    return 'blocked';
  end if;

  if not public.is_amora_app_available() then
    return 'maintenance';
  end if;

  insert into public.amora_turn_credential_rate_limits (
    user_id,window_started_at,request_count,updated_at
  ) values (p_user_id,now(),1,now())
  on conflict (user_id) do update
    set window_started_at = case
          when public.amora_turn_credential_rate_limits.window_started_at <= now() - interval '5 minutes'
          then now()
          else public.amora_turn_credential_rate_limits.window_started_at
        end,
        request_count = case
          when public.amora_turn_credential_rate_limits.window_started_at <= now() - interval '5 minutes'
          then 1
          else least(public.amora_turn_credential_rate_limits.request_count + 1,11)
        end,
        updated_at = now()
  returning request_count into v_request_count;

  if v_request_count > 10 then
    return 'rate_limited';
  end if;

  return 'allowed';
end;
$function$;

revoke all on function public.authorize_amora_turn_credentials(uuid,uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.authorize_amora_turn_credentials(uuid,uuid)
  to service_role;

commit;

-- Required final-phase checks:
-- * non-participant and malformed conversation IDs return not_participant/invalid_request;
-- * either-direction block returns blocked;
-- * maintenance mode returns maintenance;
-- * 10 requests in five minutes are allowed, the 11th returns rate_limited;
-- * window reset permits requests again; concurrent calls cannot bypass the counter;
-- * Auth deletion cascades the user's rate-limit row;
-- * authenticated/anon cannot execute the RPC or read the rate-limit table.
