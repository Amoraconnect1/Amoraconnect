-- AmoraConnect production API-role table ACL hardening — DRAFT ONLY.
-- Production audit found stale special privileges on every public table for
-- service_role and four tables for anon/authenticated. Future postgres-owned
-- public tables also inherit Dxtm (TRUNCATE/REFERENCES/TRIGGER/MAINTAIN).
-- Do not execute before a production-shaped clone and API regression tests.

begin;

-- Anonymous members use explicit safe views/RPCs, not direct public-table access.
revoke all privileges on all tables in schema public from anon;

-- These capabilities are not needed by API roles, including service_role.
revoke references, trigger, truncate, maintain
on all tables in schema public
from anon, authenticated, service_role;

-- Existing app tables are owned by postgres. Prevent the same dangerous
-- privileges being silently granted to API roles on future postgres-owned
-- public tables created by the production migration runner.
alter default privileges for role postgres in schema public
  revoke references, trigger, truncate, maintain on tables
  from anon, authenticated, service_role;

commit;

-- Verify no rows are returned:
-- SELECT table_name,grantee,privilege_type
-- FROM information_schema.role_table_grants
-- WHERE table_schema='public'
--   AND grantee IN ('anon','authenticated','service_role')
--   AND privilege_type IN ('REFERENCES','TRIGGER','TRUNCATE','MAINTAIN');
--
-- Verify anon has no direct table grants except the explicitly approved
-- column-level SELECT grant on amora_global_settings added by the public flags
-- reconciliation migration. Test all service_role Edge Function CRUD paths.
