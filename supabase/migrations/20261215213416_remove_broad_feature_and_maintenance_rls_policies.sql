do $$
declare r record;
begin
  for r in
    select n.nspname as schema_name,c.relname as table_name,p.polname as policy_name
    from pg_policy p
    join pg_class c on c.oid=p.polrelid
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public'
      and (
        (p.polname='amora_maintenance_gate' and c.relname <> 'profiles')
        or p.polname in (
          'amora_feature_communities_enabled',
          'amora_feature_events_enabled',
          'amora_feature_group_dates_enabled',
          'amora_feature_music_enabled',
          'amora_feature_discover_enabled',
          'amora_feature_moments_enabled',
          'amora_feature_premium_memberships_enabled'
        )
      )
  loop
    execute format('drop policy %I on %I.%I',r.policy_name,r.schema_name,r.table_name);
  end loop;
end $$;
