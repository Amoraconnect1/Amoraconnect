-- AmoraConnect production compatibility preflight.
-- READ ONLY: safe to run against production or an isolated staging database.
-- This script does not create, alter, delete, grant, or update anything.
-- Run it before designing/applying any production-specific migration.

select 'public_tables' as check_name, count(*)::text as result
from information_schema.tables
where table_schema='public' and table_type='BASE TABLE'
union all
select 'public_rls_disabled_tables', count(*)::text
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind='r' and not c.relrowsecurity
union all
select 'public_functions', count(*)::text
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public'
union all
select 'public_policies', count(*)::text
from pg_policies where schemaname='public'
union all
select 'public_triggers', count(*)::text
from information_schema.triggers where trigger_schema='public'
union all
select 'storage_buckets', count(*)::text
from storage.buckets;

-- Required shared-table columns.
with required(table_name,column_name) as (
 values
 ('profiles','is_verified'),('profiles','incognito_enabled'),
 ('messages','message_type'),('messages','media_path'),
 ('messages','media_mime_type'),('messages','duration_seconds'),('messages','read_at'),
 ('moments','expires_at'),('notifications','moment_id'),
 ('notifications','community_id'),('notifications','event_id'),
 ('notifications','music_share_id'),('profile_likes','is_priority'),
 ('member_reports','reviewed_by'),('member_reports','review_note')
)
select r.table_name,r.column_name,
       case when c.column_name is null then 'MISSING' else 'PRESENT' end as status
from required r
left join information_schema.columns c
  on c.table_schema='public' and c.table_name=r.table_name and c.column_name=r.column_name
order by r.table_name,r.column_name;

-- Feature tables expected by the current full development client.
with required(table_name) as (
 values
 ('verification_requests'),('amora_risk_flags'),('message_reactions'),
 ('member_match_profiles'),('member_profile_public_details'),
 ('member_discovery_locations'),('member_safety_settings'),
 ('member_message_preferences'),('member_notification_preferences'),
 ('member_date_plans'),('member_profile_gallery'),('member_entitlement_usage'),
 ('amora_communities'),('amora_community_members'),('amora_community_posts'),
 ('amora_group_dates'),('amora_group_date_members'),('amora_events'),
 ('amora_event_rsvps'),('amora_music_shares'),('amora_profile_boosts'),
 ('amora_speed_date_queue'),('amora_speed_date_sessions'),
 ('amora_admins'),('amora_admin_staff_permissions'),
 ('amora_admin_staff_permission_audit'),('amora_admin_activity_log'),
 ('amora_support_tickets'),('amora_support_ticket_audit'),
 ('amora_push_subscriptions')
)
select r.table_name,
       case when t.table_name is null then 'MISSING' else 'PRESENT' end as status,
       coalesce(t.row_security::text,'n/a') as rls_enabled
from required r
left join (
 select c.relname as table_name,c.relrowsecurity as row_security
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='public' and c.relkind='r'
) t on t.table_name=r.table_name
order by r.table_name;

-- Required storage buckets and intended privacy.
with required(bucket_id,is_public) as (
 values ('chat-media',false),('profile-media',true),('verification-selfies',false)
)
select r.bucket_id,r.is_public as expected_public,b.public as actual_public,
       case when b.id is null then 'MISSING'
            when b.public is distinct from r.is_public then 'PRIVACY_MISMATCH'
            else 'PRESENT' end as status
from required r left join storage.buckets b on b.id=r.bucket_id
order by r.bucket_id;

-- Notification constraint and event foreign-key inventory.
select c.conname,pg_get_constraintdef(c.oid,true) as definition
from pg_constraint c
where c.conrelid='public.notifications'::regclass
  and (c.contype='c' or c.contype='f')
order by c.conname;

-- Client RPC dependency presence. Scope lookup to public so a same-named
-- private/extension routine cannot create a false PRESENT result.
with required(function_name) as (
 values
 ('is_amora_username_available'),('get_amora_entitlement_status'),
 ('get_amora_recommendations'),('get_amora_nearby'),
 ('send_amora_like'),('send_amora_priority_like'),('send_amora_super_like'),
 ('select_amora_profile_skin'),('get_amora_visible_profile_skin_selections'),
 ('mark_amora_conversation_read'),('admin_list_member_reports'),
 ('get_amora_speed_date_status'),('get_amora_astrology_compatibility'),
 ('get_amora_public_settings'),('get_amora_visible_profile_memberships')
)
select r.function_name,
       case when count(p.oid)=0 then 'MISSING' else 'PRESENT' end as status,
       coalesce(string_agg(pg_get_function_identity_arguments(p.oid),'; ' order by pg_get_function_identity_arguments(p.oid)),'') as signatures
from required r
left join pg_proc p
  on p.proname=r.function_name
 and p.pronamespace='public'::regnamespace
group by r.function_name
order by r.function_name;

-- Role grants on exposed public tables. Review these alongside RLS predicates.
select grantee,table_name,privilege_type
from information_schema.role_table_grants
where table_schema='public'
  and grantee in ('anon','authenticated')
order by table_name,grantee,privilege_type;
