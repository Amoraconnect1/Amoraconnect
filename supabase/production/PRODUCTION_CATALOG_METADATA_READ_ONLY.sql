-- READ ONLY production catalog metadata export.
-- Contains schema/security metadata only; no member rows, payment records or Storage objects.
-- Intended for the manually triggered production schema-export workflow.

select jsonb_pretty(jsonb_build_object(
  'server_version', current_setting('server_version'),
  'extensions', (
    select coalesce(jsonb_agg(jsonb_build_object('name', extname, 'version', extversion) order by extname), '[]'::jsonb)
    from pg_extension
  ),
  'public_tables', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'name', c.relname,
      'rls_enabled', c.relrowsecurity,
      'force_rls', c.relforcerowsecurity
    ) order by c.relname), '[]'::jsonb)
    from pg_class c
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relkind in ('r', 'p')
  ),
  'public_functions', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'name', p.proname,
      'identity_arguments', pg_get_function_identity_arguments(p.oid),
      'returns', pg_get_function_result(p.oid),
      'security_definer', p.prosecdef,
      'config', p.proconfig,
      'acl', p.proacl::text
    ) order by p.proname, pg_get_function_identity_arguments(p.oid)), '[]'::jsonb)
    from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public'
  ),
  'public_policies', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', tablename,
      'name', policyname,
      'command', cmd,
      'roles', roles,
      'using', qual,
      'with_check', with_check
    ) order by tablename, policyname), '[]'::jsonb)
    from pg_policies
    where schemaname='public'
  ),
  'public_api_role_table_grants', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', table_name,
      'grantee', grantee,
      'privilege', privilege_type
    ) order by table_name, grantee, privilege_type), '[]'::jsonb)
    from information_schema.role_table_grants
    where table_schema='public'
      and grantee in ('anon','authenticated','service_role')
  ),
  'public_api_role_column_grants', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', table_name,
      'column', column_name,
      'grantee', grantee,
      'privilege', privilege_type
    ) order by table_name, column_name, grantee, privilege_type), '[]'::jsonb)
    from information_schema.column_privileges
    where table_schema='public'
      and grantee in ('anon','authenticated','service_role')
  ),
  'default_privileges', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'owner', pg_get_userbyid(d.defaclrole),
      'schema', coalesce(n.nspname, '<global>'),
      'object_type', d.defaclobjtype,
      'acl', d.defaclacl::text
    ) order by pg_get_userbyid(d.defaclrole), coalesce(n.nspname, '<global>'), d.defaclobjtype), '[]'::jsonb)
    from pg_default_acl d
    left join pg_namespace n on n.oid=d.defaclnamespace
    where d.defaclnamespace=0 or n.nspname='public'
  ),
  'storage_buckets', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id', id,
      'name', name,
      'public', public,
      'file_size_limit', file_size_limit,
      'allowed_mime_types', allowed_mime_types
    ) order by id), '[]'::jsonb)
    from storage.buckets
  ),
  'storage_object_policies', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'name', policyname,
      'command', cmd,
      'roles', roles,
      'using', qual,
      'with_check', with_check
    ) order by policyname), '[]'::jsonb)
    from pg_policies
    where schemaname='storage' and tablename='objects'
  ),
  'realtime_publication_tables', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'schema', schemaname,
      'table', tablename
    ) order by schemaname, tablename), '[]'::jsonb)
    from pg_publication_tables
    where pubname='supabase_realtime'
  ),
  'migration_history', (
    select coalesce(jsonb_agg(jsonb_build_object('version', version, 'name', name) order by version), '[]'::jsonb)
    from supabase_migrations.schema_migrations
  )
))::text;
