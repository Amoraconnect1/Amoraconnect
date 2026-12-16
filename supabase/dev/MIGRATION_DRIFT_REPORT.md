# Development migration history reconciliation

**Status:** Resolved in repository  
**Checked:** 2026-12-16  
**Development Supabase project:** `lirnvuitsjiwpumaugev`  
**Git branch:** `amora-prelaunch`

## Result

The development database reports **81 applied migrations**. The repository now contains **81 ordered SQL migration files**, with every filename matching the exact applied `version_name` in `supabase_migrations.schema_migrations`.

- Restored 29 migration files from the exact SQL statements retained in Supabase migration history.
- Renamed the other 50 migration files to match their exact applied version prefixes.
- Compared the renamed files with the recorded SQL. All matched exactly except `discover_age_distance_preferences`, which differed only in formatting/line wrapping; the repository now uses the exact recorded statement.
- No SQL was executed during this recovery. No database migrations were applied to development or production as part of this file-history repair.

## Verification

The ordered migration filenames were compared against all 81 applied database records by both version and name. The pre-launch checks now read the ordered migration directory directly, rather than relying on the development-only public-function snapshot.

## Signup hardening added after reconciliation

Two development migrations were subsequently applied and added to the repository:
- `20261216072844_prevent_duplicate_username_signup_failures`: adds a privacy-preserving username-availability check and returns a clear conflict message if a simultaneous signup claims the same username.
- `20261216072912_correct_signup_date_validation_regex`: keeps date-of-birth validation aligned with the required YYYY-MM-DD format.

The development database now reports 81 applied migrations, and the repository includes the matching 81 versioned files.

## Remaining safeguards

- Do not reset the development database.
- Do not apply the development snapshot to production.
- Before production release, apply the reviewed ordered migrations to a fresh staging database and verify the resulting schema.
- Keep production credentials and production migrations separate from this development work.

This report records repository reconciliation; it is not itself a database migration and makes no database changes.
