-- Private storage for browser push subscriptions. Pre-launch only.
begin;

create table if not exists public.amora_push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth_key text not null,
  expiration_time bigint,
  user_agent text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  constraint amora_push_endpoint_length check (length(endpoint) between 20 and 2048),
  constraint amora_push_p256dh_length check (length(p256dh) between 20 and 256),
  constraint amora_push_auth_key_length check (length(auth_key) between 8 and 256),
  constraint amora_push_user_agent_length check (user_agent is null or length(user_agent) <= 512)
);

create index if not exists amora_push_subscriptions_user_id_idx
  on public.amora_push_subscriptions(user_id);

alter table public.amora_push_subscriptions enable row level security;
revoke all on public.amora_push_subscriptions from public, anon, authenticated;
grant all on public.amora_push_subscriptions to service_role;

comment on table public.amora_push_subscriptions is
  'Private Web Push endpoint credentials. Access only through authenticated server-side Edge Functions; never expose subscription keys to clients.';

-- The server-side push sender reads the notification row before resolving
-- the recipient's private push endpoints.
grant select on public.notifications to service_role;

commit;
