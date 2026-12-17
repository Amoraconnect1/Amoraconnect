-- AmoraConnect production compatibility candidate 03/07 — DRAFT, STAGING ONLY.
-- Source migrations 25–36 of the 80 post-baseline migrations, exact source order.
-- Core schema snapshot intentionally excluded; this is not approved for production.
-- SOURCE: supabase/migrations/20261214204642_notification_quiet_hours_and_grouping.sql
-- SHA: df4494472e36687586537a6a5d3e0c827f917d66
-- Notification grouping and quiet-hours preferences.
-- Pre-launch only: validate in a separate development database before launch.

begin;

alter table public.member_notification_preferences
  add column if not exists group_notifications boolean not null default true,
  add column if not exists quiet_hours_enabled boolean not null default false,
  add column if not exists quiet_hours_start time not null default time '22:00',
  add column if not exists quiet_hours_end time not null default time '08:00',
  add column if not exists quiet_hours_timezone text not null default 'UTC';

alter table public.member_notification_preferences
  drop constraint if exists member_notification_preferences_quiet_hours_timezone_check;
alter table public.member_notification_preferences
  add constraint member_notification_preferences_quiet_hours_timezone_check
  check (length(quiet_hours_timezone) between 1 and 64);

alter table public.member_notification_preferences
  drop constraint if exists member_notification_preferences_quiet_hours_distinct_check;
alter table public.member_notification_preferences
  add constraint member_notification_preferences_quiet_hours_distinct_check
  check (quiet_hours_start <> quiet_hours_end);

create or replace function private.amora_notification_quiet_hours(p_user_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  preference record;
  local_clock time;
begin
  select quiet_hours_enabled, quiet_hours_start, quiet_hours_end, quiet_hours_timezone
    into preference
  from public.member_notification_preferences
  where user_id = p_user_id;

  if not found or preference.quiet_hours_enabled is not true then
    return false;
  end if;

  if exists (select 1 from pg_catalog.pg_timezone_names where name = preference.quiet_hours_timezone) then
    local_clock := (now() at time zone preference.quiet_hours_timezone)::time;
  else
    local_clock := (now() at time zone 'UTC')::time;
  end if;

  if preference.quiet_hours_start < preference.quiet_hours_end then
    return local_clock >= preference.quiet_hours_start
       and local_clock < preference.quiet_hours_end;
  end if;

  return local_clock >= preference.quiet_hours_start
      or local_clock < preference.quiet_hours_end;
end;
$function$;

revoke all on function private.amora_notification_quiet_hours(uuid)
  from public, anon, authenticated;

create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    (case
      when p_type = 'new_match' then coalesce(
        (select pref.likes_matches from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      when p_type = 'new_message' then coalesce(
        (select pref.messages from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      when p_type in ('moment_like','moment_comment') then coalesce(
        (select pref.moments from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      when p_type in ('community_post','event_rsvp','event_cancelled') then coalesce(
        (select pref.community_activity from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      when p_type = 'music_share' then coalesce(
        (select pref.music_discovery from public.member_notification_preferences pref
         where pref.user_id = p_user_id), true)
      else true
    end)
    and case
      when p_type in (
        'new_match','new_message','moment_like','moment_comment',
        'community_post','event_rsvp','event_cancelled','music_share'
      ) then not private.amora_notification_quiet_hours(p_user_id)
      else true
    end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text)
  from public, anon, authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204648_amora_push_subscriptions.sql
-- SHA: 6a50d6364399db48a258cfc2b9252a42aefe9e26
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


-- SOURCE: supabase/migrations/20261214204652_amora_support_tickets.sql
-- SHA: 7aed72533c105b780cc675bb93c6e66a331b8d89
-- Private support requests submitted by signed-in members.
begin;

create table if not exists public.amora_support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category text not null check (category in ('technical','account','membership','payment','privacy','other')),
  subject text not null check (length(trim(subject)) between 4 and 100),
  message text not null check (length(trim(message)) between 15 and 3000),
  status text not null default 'open' check (status in ('open','in_progress','resolved','closed')),
  staff_reply text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint amora_support_reply_length check (staff_reply is null or length(staff_reply) <= 3000)
);

create index if not exists amora_support_tickets_user_created_idx
  on public.amora_support_tickets(user_id, created_at desc);
create index if not exists amora_support_tickets_status_created_idx
  on public.amora_support_tickets(status, created_at desc);

alter table public.amora_support_tickets enable row level security;
drop policy if exists "Members create their own support requests" on public.amora_support_tickets;
create policy "Members create their own support requests"
  on public.amora_support_tickets for insert to authenticated
  with check (auth.uid() = user_id);
drop policy if exists "Members read their own support requests" on public.amora_support_tickets;
create policy "Members read their own support requests"
  on public.amora_support_tickets for select to authenticated
  using (auth.uid() = user_id);

revoke all on public.amora_support_tickets from public, anon;
grant insert, select on public.amora_support_tickets to authenticated;
grant all on public.amora_support_tickets to service_role;

comment on table public.amora_support_tickets is
  'Private support requests. Members can create and read only their own tickets; staff access must use a trusted server-side role.';

commit;


-- SOURCE: supabase/migrations/20261214204659_admin_payment_reporting.sql
-- SHA: d7da8a22e210fd0e4ce3d7cd8f8f1a2658b708bf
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
    'captured_unapplied_count',count(*) filter(where p.status='captured_unapplied'),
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


-- SOURCE: supabase/migrations/20261214204704_admin_support_centre.sql
-- SHA: 30ba889728ea7343d86fc15251be79b23462bf8a
-- Admin-only support inbox and audited staff replies.
-- Staged on amora-prelaunch; apply to a separate development database only.
begin;

create table if not exists public.amora_support_ticket_audit (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.amora_support_tickets(id) on delete cascade,
  actor_id uuid not null references auth.users(id) on delete restrict,
  action text not null check (action in ('reply','status_change')),
  previous_status text,
  new_status text,
  created_at timestamptz not null default now()
);
alter table public.amora_support_ticket_audit enable row level security;
revoke all on public.amora_support_ticket_audit from public, anon, authenticated;
grant all on public.amora_support_ticket_audit to service_role;

create or replace function public.admin_list_support_tickets(p_status text default 'all')
returns table (
  ticket_id uuid,
  member_id uuid,
  category text,
  subject text,
  message text,
  ticket_status text,
  staff_reply text,
  created_at timestamptz,
  updated_at timestamptz,
  member_username text,
  member_display_name text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if p_status not in ('all','open','in_progress','resolved','closed') then
    raise exception 'Invalid support status';
  end if;
  return query
    select t.id,t.user_id,t.category,t.subject,t.message,t.status,t.staff_reply,
           t.created_at,t.updated_at,p.username,p.display_name
    from public.amora_support_tickets t
    left join public.profiles p on p.id=t.user_id
    where p_status='all' or t.status=p_status
    order by case when t.status in ('open','in_progress') then 0 else 1 end,
             t.created_at desc
    limit 100;
end;
$$;
revoke all on function public.admin_list_support_tickets(text) from public, anon;
grant execute on function public.admin_list_support_tickets(text) to authenticated;

create or replace function public.admin_reply_support_ticket(
  p_ticket_id uuid,
  p_reply text,
  p_status text default 'in_progress'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_previous_status text;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if p_reply is null or length(trim(p_reply)) < 2 or length(p_reply) > 3000 then
    raise exception 'Reply must contain between 2 and 3000 characters';
  end if;
  if p_status not in ('open','in_progress','resolved','closed') then
    raise exception 'Invalid support status';
  end if;

  select status into v_previous_status
    from public.amora_support_tickets
   where id=p_ticket_id
   for update;
  if v_previous_status is null then
    raise exception 'Support ticket not found';
  end if;

  update public.amora_support_tickets
     set staff_reply=trim(p_reply), status=p_status, updated_at=now()
   where id=p_ticket_id;

  insert into public.amora_support_ticket_audit
    (ticket_id,actor_id,action,previous_status,new_status)
  values
    (p_ticket_id,(select auth.uid()),'reply',v_previous_status,p_status);
end;
$$;
revoke all on function public.admin_reply_support_ticket(uuid,text,text) from public, anon;
grant execute on function public.admin_reply_support_ticket(uuid,text,text) to authenticated;

commit;


-- SOURCE: supabase/migrations/20261214204709_admin_activity_log.sql
-- SHA: 0e0fc54fbe001706a876c3204276107dbeab5d52
-- Private admin activity feed for support actions.
-- Stage on amora-prelaunch; apply only to an isolated development database first.
begin;
create table if not exists public.amora_admin_activity_log (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references auth.users(id) on delete restrict,
  action text not null check (action in ('reply','status_change')),
  ticket_id uuid not null references public.amora_support_tickets(id) on delete restrict,
  previous_status text,
  new_status text,
  created_at timestamptz not null default now()
);
create index if not exists amora_admin_activity_log_created_idx on public.amora_admin_activity_log(created_at desc);
alter table public.amora_admin_activity_log enable row level security;
revoke all on public.amora_admin_activity_log from public, anon, authenticated;
grant all on public.amora_admin_activity_log to service_role;
create or replace function public.capture_amora_support_admin_activity()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.amora_admin_activity_log(actor_id,action,ticket_id,previous_status,new_status,created_at)
  values(new.actor_id,new.action,new.ticket_id,new.previous_status,new.new_status,new.created_at);
  return new;
end;
$$;
revoke all on function public.capture_amora_support_admin_activity() from public, anon, authenticated;
drop trigger if exists capture_amora_support_admin_activity on public.amora_support_ticket_audit;
create trigger capture_amora_support_admin_activity after insert on public.amora_support_ticket_audit
for each row execute function public.capture_amora_support_admin_activity();
create or replace function public.admin_list_activity_log(p_limit integer default 50)
returns table(activity_id uuid,actor_id uuid,action text,ticket_id uuid,previous_status text,new_status text,created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  if p_limit is null or p_limit<1 or p_limit>100 then raise exception 'Limit must be between 1 and 100'; end if;
  return query select l.id,l.actor_id,l.action,l.ticket_id,l.previous_status,l.new_status,l.created_at
    from public.amora_admin_activity_log l order by l.created_at desc limit p_limit;
end;
$$;
revoke all on function public.admin_list_activity_log(integer) from public, anon;
grant execute on function public.admin_list_activity_log(integer) to authenticated;
commit;


-- SOURCE: supabase/migrations/20261214204714_admin_staff_permissions.sql
-- SHA: 7e93f7a0189cba1a48abe743a8ae8ec130e6d202
-- AmoraConnect owner-managed staff permission registry.
-- This registry does not add staff to amora_admins; existing privileged admin RPCs stay owner-only.
-- Stage on amora-prelaunch. Apply only to an isolated development database.
begin;
create table if not exists public.amora_admin_staff_permissions (
 user_id uuid primary key references auth.users(id) on delete cascade,
 role text not null check(role in ('moderator','support','trust_safety')),
 permissions text[] not null default '{}',
 granted_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint amora_staff_permissions_allowed check (
  permissions <@ array['support','moderation','verification','member_lookup','payments_view','health_view']::text[]
 )
);
alter table public.amora_admin_staff_permissions enable row level security;
revoke all on public.amora_admin_staff_permissions from public,anon,authenticated;
grant all on public.amora_admin_staff_permissions to service_role;

create or replace function public.admin_list_staff_permissions()
returns table(user_id uuid,role text,permissions text[],granted_by uuid,created_at timestamptz,updated_at timestamptz)
language plpgsql stable security definer set search_path=''
as $$
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 return query select s.user_id,s.role,s.permissions,s.granted_by,s.created_at,s.updated_at
 from public.amora_admin_staff_permissions s order by s.created_at desc;
end;
$$;
revoke all on function public.admin_list_staff_permissions() from public,anon;
grant execute on function public.admin_list_staff_permissions() to authenticated;

create or replace function public.admin_set_staff_permissions(p_user_id uuid,p_role text,p_permissions text[])
returns void
language plpgsql security definer set search_path=''
as $$
declare v_permissions text[];
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_user_id is null or p_user_id=(select auth.uid()) then raise exception 'Choose another member account for staff access'; end if;
 if p_role is null or p_role not in ('moderator','support','trust_safety') then raise exception 'Invalid staff role'; end if;
 if p_permissions is null or cardinality(p_permissions)<1 or cardinality(p_permissions)>6 then raise exception 'Choose between one and six permission scopes'; end if;
 if exists(select 1 from unnest(p_permissions) p where p not in ('support','moderation','verification','member_lookup','payments_view','health_view')) then
  raise exception 'One or more permission scopes are not allowed';
 end if;
 select array_agg(distinct p order by p) into v_permissions from unnest(p_permissions) p;
 insert into public.amora_admin_staff_permissions(user_id,role,permissions,granted_by)
 values(p_user_id,p_role,v_permissions,(select auth.uid()))
 on conflict(user_id) do update set role=excluded.role,permissions=excluded.permissions,granted_by=excluded.granted_by,updated_at=now();
end;
$$;
revoke all on function public.admin_set_staff_permissions(uuid,text,text[]) from public,anon;
grant execute on function public.admin_set_staff_permissions(uuid,text,text[]) to authenticated;

create or replace function public.admin_revoke_staff_permissions(p_user_id uuid)
returns void
language plpgsql security definer set search_path=''
as $$
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_user_id is null then raise exception 'Staff user ID is required'; end if;
 delete from public.amora_admin_staff_permissions where user_id=p_user_id;
end;
$$;
revoke all on function public.admin_revoke_staff_permissions(uuid) from public,anon;
grant execute on function public.admin_revoke_staff_permissions(uuid) to authenticated;
commit;

-- IMPORTANT: these rows are permission assignments only. Do not change is_amora_admin()
-- to include staff. Each staff-facing RPC must separately check its matching scope
-- using the permission registry before staff access can be enabled.


-- SOURCE: supabase/migrations/20261214204721_global_platform_settings.sql
-- SHA: ed57be519f0c84681c470ac7585f21c631084147
-- Owner-managed central Amora platform feature settings.
-- Feature flags are stored centrally; application/server enforcement is a separate required launch task.
-- Stage on amora-prelaunch. Apply only to an isolated development database.
begin;
create table if not exists public.amora_global_settings (
 setting_key text primary key check(setting_key in (
  'discover_enabled','moments_enabled','communities_enabled','group_dates_enabled',
  'events_enabled','music_enabled','premium_memberships_enabled'
 )),
 setting_value boolean not null default true,
 updated_by uuid not null references auth.users(id) on delete restrict,
 updated_at timestamptz not null default now()
);
alter table public.amora_global_settings enable row level security;
revoke all on public.amora_global_settings from public,anon,authenticated;
grant all on public.amora_global_settings to service_role;

create or replace function public.admin_get_global_settings()
returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare result jsonb;
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 select coalesce(jsonb_object_agg(setting_key,setting_value),'{}'::jsonb) into result from public.amora_global_settings;
 return result;
end;
$$;
revoke all on function public.admin_get_global_settings() from public,anon;
grant execute on function public.admin_get_global_settings() to authenticated;

create or replace function public.admin_set_global_settings(p_settings jsonb)
returns void
language plpgsql security definer set search_path=''
as $$
declare entry record;
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_settings is null or jsonb_typeof(p_settings)<>'object' then raise exception 'Settings must be a JSON object'; end if;
 if (select count(*) from jsonb_each(p_settings))>7 then raise exception 'Too many settings supplied'; end if;
 for entry in select key,value from jsonb_each(p_settings) loop
  if entry.key not in ('discover_enabled','moments_enabled','communities_enabled','group_dates_enabled','events_enabled','music_enabled','premium_memberships_enabled')
     or jsonb_typeof(entry.value)<>'boolean' then
    raise exception 'Invalid setting: %',entry.key;
  end if;
  insert into public.amora_global_settings(setting_key,setting_value,updated_by,updated_at)
  values(entry.key,(entry.value #>> '{}')::boolean,(select auth.uid()),now())
  on conflict(setting_key) do update set setting_value=excluded.setting_value,updated_by=excluded.updated_by,updated_at=now();
 end loop;
end;
$$;
revoke all on function public.admin_set_global_settings(jsonb) from public,anon;
grant execute on function public.admin_set_global_settings(jsonb) to authenticated;
commit;


-- SOURCE: supabase/migrations/20261214204726_admin_staff_permission_audit.sql
-- SHA: 8199502227b5a3b07154deea7c8b7bcb0c1d751e
-- Immutable owner-visible audit trail for staff permission changes.
-- Apply only to an isolated development database after 202612140031_admin_staff_permissions.sql.
begin;
create table if not exists public.amora_admin_staff_permission_audit (
 id uuid primary key default gen_random_uuid(),
 target_user_id uuid,
 actor_id uuid,
 action text not null check(action in ('granted','updated','revoked')),
 role text,
 permissions text[] not null default '{}',
 created_at timestamptz not null default now()
);
create index if not exists amora_staff_permission_audit_created_idx
 on public.amora_admin_staff_permission_audit(created_at desc);
alter table public.amora_admin_staff_permission_audit enable row level security;
revoke all on public.amora_admin_staff_permission_audit from public,anon,authenticated;
grant all on public.amora_admin_staff_permission_audit to service_role;

create or replace function public.capture_amora_staff_permission_change()
returns trigger
language plpgsql security definer set search_path=''
as $$
declare v_action text; v_user uuid; v_role text; v_permissions text[];
begin
 if tg_op='INSERT' then
  v_action:='granted'; v_user:=new.user_id; v_role:=new.role; v_permissions:=new.permissions;
 elsif tg_op='UPDATE' then
  v_action:='updated'; v_user:=new.user_id; v_role:=new.role; v_permissions:=new.permissions;
 else
  v_action:='revoked'; v_user:=old.user_id; v_role:=old.role; v_permissions:=old.permissions;
 end if;
 insert into public.amora_admin_staff_permission_audit(target_user_id,actor_id,action,role,permissions)
 values(v_user,(select auth.uid()),v_action,v_role,coalesce(v_permissions,'{}'::text[]));
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$$;
revoke all on function public.capture_amora_staff_permission_change() from public,anon,authenticated;
drop trigger if exists amora_staff_permission_audit_trigger on public.amora_admin_staff_permissions;
create trigger amora_staff_permission_audit_trigger
 after insert or update or delete on public.amora_admin_staff_permissions
 for each row execute function public.capture_amora_staff_permission_change();

create or replace function public.admin_list_staff_permission_audit(p_limit integer default 50)
returns table(id uuid,target_user_id uuid,actor_id uuid,action text,role text,permissions text[],created_at timestamptz)
language plpgsql stable security definer set search_path=''
as $$
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_limit is null or p_limit<1 or p_limit>100 then raise exception 'Limit must be between 1 and 100'; end if;
 return query select a.id,a.target_user_id,a.actor_id,a.action,a.role,a.permissions,a.created_at
 from public.amora_admin_staff_permission_audit a order by a.created_at desc limit p_limit;
end;
$$;
revoke all on function public.admin_list_staff_permission_audit(integer) from public,anon;
grant execute on function public.admin_list_staff_permission_audit(integer) to authenticated;
commit;


-- SOURCE: supabase/migrations/20261214204828_security_and_policy_hardening.sql
-- SHA: ff28e80f03bb2ad8fa76feeaf83f5127077f2233
-- AmoraConnect security and RLS performance hardening.
-- Apply only after the feature migrations; staged for pre-launch validation.
begin;

-- Trigger-only SECURITY DEFINER functions must not be exposed as RPC endpoints.
revoke all on function public.protect_profile_verified_flag() from public, anon, authenticated;
revoke all on function public.remove_match_after_block() from public, anon, authenticated;

drop policy if exists "Members create their own support requests" on public.amora_support_tickets;
create policy "Members create their own support requests"
  on public.amora_support_tickets for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Members read their own support requests" on public.amora_support_tickets;
create policy "Members read their own support requests"
  on public.amora_support_tickets for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Members manage own discovery location" on public.member_discovery_locations;
create policy "Members manage own discovery location"
  on public.member_discovery_locations for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Members manage their own match profile" on public.member_match_profiles;
create policy "Members manage their own match profile"
  on public.member_match_profiles for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Matched members can read conversation messages" on public.messages;
create policy "Matched members can read conversation messages"
  on public.messages for select to authenticated
  using (exists (
    select 1
    from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id = messages.conversation_id
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  ));

drop policy if exists "Matched members can send conversation messages" on public.messages;
create policy "Matched members can send conversation messages"
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (
      select 1
      from public.conversations c
      join public.matches m on m.id = c.match_id
      where c.id = messages.conversation_id
        and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
        and not public.are_users_blocked(m.user_a, m.user_b)
    )
  );

drop policy if exists "Members can undo their own passes" on public.profile_passes;
create policy "Members can undo their own passes"
  on public.profile_passes for delete to authenticated
  using ((select auth.uid()) = from_user_id);

drop policy if exists "Members can send super likes" on public.profile_super_likes;
create policy "Members can send super likes"
  on public.profile_super_likes for insert to authenticated
  with check (
    (select auth.uid()) = from_user_id
    and from_user_id <> to_user_id
    and exists (
      select 1 from public.profiles p
      where p.id = profile_super_likes.to_user_id
        and p.is_discoverable = true
        and p.visibility in ('public','members')
    )
  );

drop policy if exists "Members can view super likes involving them" on public.profile_super_likes;
create policy "Members can view super likes involving them"
  on public.profile_super_likes for select to authenticated
  using ((select auth.uid()) = from_user_id or (select auth.uid()) = to_user_id);

drop policy if exists "Members can delete their rejected verification request" on public.verification_requests;
create policy "Members can delete their rejected verification request"
  on public.verification_requests for delete to authenticated
  using ((select auth.uid()) = user_id and status = 'rejected');

drop policy if exists "Members can read their own verification request" on public.verification_requests;
create policy "Members can read their own verification request"
  on public.verification_requests for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Members can resubmit rejected verification" on public.verification_requests;
create policy "Members can resubmit rejected verification"
  on public.verification_requests for update to authenticated
  using ((select auth.uid()) = user_id and status = 'rejected')
  with check (
    (select auth.uid()) = user_id
    and status = 'pending'
    and reviewer_id is null
    and reviewed_at is null
    and review_note is null
    and split_part(selfie_path, '/', 1) = ((select auth.uid())::text)
  );

drop policy if exists "Members can submit their own verification request" on public.verification_requests;
create policy "Members can submit their own verification request"
  on public.verification_requests for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and status = 'pending'
    and reviewer_id is null
    and reviewed_at is null
    and review_note is null
    and split_part(selfie_path, '/', 1) = ((select auth.uid())::text)
  );

commit;


-- SOURCE: supabase/migrations/20261214204859_global_table_privilege_hardening.sql
-- SHA: 27cba766fd699aff79a52f259181e4ddb2738f48
-- Remove table privileges that bypass row-level security on every public table.
-- Server-side code retains only its required CRUD grants.
begin;

revoke all privileges on all tables in schema public from anon;
revoke truncate, references, trigger, maintain on all tables in schema public
  from authenticated, service_role;

commit;


-- SOURCE: supabase/migrations/20261215044517_public_feature_flags_and_maintenance.sql
-- SHA: 5fe04c532320860e8a4fb60b8efd141a0de66bca
-- Public-safe feature availability and owner-controlled maintenance mode.
-- This migration is for the isolated development database only.
begin;

alter table public.amora_global_settings
  drop constraint if exists amora_global_settings_setting_key_check;
alter table public.amora_global_settings
  add constraint amora_global_settings_setting_key_check
  check (setting_key in (
    'discover_enabled','moments_enabled','communities_enabled',
    'group_dates_enabled','events_enabled','music_enabled',
    'premium_memberships_enabled','maintenance_mode'
  ));

create or replace function public.admin_set_global_settings(p_settings jsonb)
returns void
language plpgsql security definer set search_path=''
as $$
declare entry record;
begin
 if not public.is_amora_admin() then
  raise exception 'Owner administrator access required' using errcode='42501';
 end if;
 if p_settings is null or jsonb_typeof(p_settings)<>'object' then
  raise exception 'Settings must be a JSON object';
 end if;
 if (select count(*) from jsonb_each(p_settings))>8 then
  raise exception 'Too many settings supplied';
 end if;
 for entry in select key,value from jsonb_each(p_settings) loop
  if entry.key not in (
    'discover_enabled','moments_enabled','communities_enabled',
    'group_dates_enabled','events_enabled','music_enabled',
    'premium_memberships_enabled','maintenance_mode'
  ) or jsonb_typeof(entry.value)<>'boolean' then
    raise exception 'Invalid setting: %',entry.key;
  end if;
  insert into public.amora_global_settings(setting_key,setting_value,updated_by,updated_at)
  values(entry.key,(entry.value #>> '{}')::boolean,(select auth.uid()),now())
  on conflict(setting_key) do update
    set setting_value=excluded.setting_value,updated_by=excluded.updated_by,updated_at=now();
 end loop;
end;
$$;
revoke all on function public.admin_set_global_settings(jsonb) from public,anon;
grant execute on function public.admin_set_global_settings(jsonb) to authenticated;

create or replace function public.get_amora_public_settings()
returns jsonb
language sql stable security definer set search_path=''
as $$
 select jsonb_build_object(
  'discover_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='discover_enabled'),true),
  'moments_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='moments_enabled'),true),
  'communities_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='communities_enabled'),true),
  'group_dates_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='group_dates_enabled'),true),
  'events_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='events_enabled'),true),
  'music_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='music_enabled'),true),
  'premium_memberships_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='premium_memberships_enabled'),true),
  'maintenance_mode',coalesce((select setting_value from public.amora_global_settings where setting_key='maintenance_mode'),false)
 );
$$;
revoke all on function public.get_amora_public_settings() from public;
grant execute on function public.get_amora_public_settings() to anon,authenticated;

commit;
