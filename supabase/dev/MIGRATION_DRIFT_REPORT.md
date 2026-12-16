# Development migration history reconciliation

**Status:** <badge>Resolved in repository</badge>  
**Checked:** 2026-12-16  
**Development Supabase project:** `lirnvuitsjiwpumaugev`  
**Git branch:** `amora-prelaunch`

## Result

The development database reports **79 applied migrations**. The repository now contains **79 ordered SQL migration files**, with every filename matching the exact applied `version_name` in `supabase_migrations.schema_migrations`.

- Restored 29 migration files from the exact SQL statements retained in Supabase migration history.
- Renamed the other 50 migration files to match their exact applied version prefixes.
- Compared the renamed files with the recorded SQL. All matched exactly except `discover_age_distance_preferences`, which differed only in formatting/line wrapping; the repository now uses the exact recorded statement.
- No SQL was executed during this recovery. No database migrations were applied to development or production as part of this file-history repair.

## Verification

The ordered migration filenames were compared against all 79 applied database records by both version and name. The pre-launch checks now read the ordered migration directory directly, rather than relying on the development-only public-function snapshot.

## Remaining safeguards

- Do not reset the development database.
- Do not apply the development snapshot to production.
- Before production release, apply the reviewed ordered migrations to a fresh staging database and verify the resulting schema.
- Keep production credentials and production migrations separate from this development work.

This report records repository reconciliation; it is not itself a database migration and makes no database changes.
