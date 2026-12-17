-- Atomic ownership-preserving Web Push subscription save — DRAFT ONLY.
-- Run after Group 2 bundle 03 creates amora_push_subscriptions.
-- Called only by manage-push-subscription using the service-role key.

begin;

do $preflight$
begin
  if to_regclass('public.amora_push_subscriptions') is null then
    raise exception 'Push subscription table is missing; apply the Group 2 push schema first';
  end if;
  if not exists (
    select 1
    from pg_catalog.pg_index i
    join pg_catalog.pg_class t on t.oid=i.indrelid
    join pg_catalog.pg_namespace n on n.oid=t.relnamespace
    where n.nspname='public'
      and t.relname='amora_push_subscriptions'
      and i.indisunique
      and pg_get_indexdef(i.indexrelid) ilike '%(endpoint)%'
  ) then
    raise exception 'Push subscription endpoint unique index is required';
  end if;
end
$preflight$;

create or replace function public.save_amora_push_subscription(
  p_user_id uuid,
  p_endpoint text,
  p_p256dh text,
  p_auth_key text,
  p_expiration_time bigint,
  p_user_agent text
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_id uuid;
begin
  if p_user_id is null
     or p_endpoint is null or length(p_endpoint) not between 20 and 2048
     or p_p256dh is null or length(p_p256dh) not between 20 and 256
     or p_auth_key is null or length(p_auth_key) not between 8 and 256
     or (p_user_agent is not null and length(p_user_agent) > 512)
     or (p_expiration_time is not null and p_expiration_time <= 0) then
    return 'invalid_subscription';
  end if;

  insert into public.amora_push_subscriptions (
    user_id,endpoint,p256dh,auth_key,expiration_time,user_agent,updated_at,last_seen_at
  ) values (
    p_user_id,p_endpoint,p_p256dh,p_auth_key,p_expiration_time,p_user_agent,now(),now()
  )
  on conflict (endpoint) do update
    set p256dh = excluded.p256dh,
        auth_key = excluded.auth_key,
        expiration_time = excluded.expiration_time,
        user_agent = excluded.user_agent,
        updated_at = now(),
        last_seen_at = now()
    where public.amora_push_subscriptions.user_id = excluded.user_id
  returning id into v_id;

  if v_id is null then
    return 'already_linked';
  end if;
  return 'saved';
end;
$function$;

revoke all on function public.save_amora_push_subscription(uuid,text,text,text,bigint,text)
  from public, anon, authenticated, service_role;
grant execute on function public.save_amora_push_subscription(uuid,text,text,text,bigint,text)
  to service_role;

commit;

-- Final test cases:
-- * Two accounts racing to claim one endpoint: exactly one wins; the other gets already_linked.
-- * Same account refreshes endpoint keys: updated successfully.
-- * Malformed endpoint/keys/user-agent/expiration are rejected.
-- * anon/authenticated cannot execute the RPC or read/write the subscription table.
