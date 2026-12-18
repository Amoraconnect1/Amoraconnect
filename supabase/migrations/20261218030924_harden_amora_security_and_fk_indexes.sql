-- Production remediation: public feature settings and FK indexes.
-- Applied to production as 20261218030924_harden_amora_security_and_fk_indexes.
-- Follow-up migration 20261218031020 narrows settings access to the invoker view.

grant select on table public.amora_global_settings to anon, authenticated;
drop policy if exists "Public can read Amora feature settings" on public.amora_global_settings;
create policy "Public can read Amora feature settings"
on public.amora_global_settings
for select
to anon, authenticated
using (true);

create or replace function public.get_amora_public_settings()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $function$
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
$function$;
grant execute on function public.get_amora_public_settings() to anon, authenticated, service_role;

drop policy if exists "Matched members can read conversation messages" on public.messages;
create policy "Matched members can read conversation messages"
on public.messages
for select
to authenticated
using (
  exists (
    select 1
    from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id = messages.conversation_id
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  )
);

drop policy if exists "Matched members can send conversation messages" on public.messages;
create policy "Matched members can send conversation messages"
on public.messages
for insert
to authenticated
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

create index if not exists amora_global_settings_updated_by_idx
  on public.amora_global_settings (updated_by);
create index if not exists member_reports_reporter_id_idx
  on public.member_reports (reporter_id);
