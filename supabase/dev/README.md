# AmoraConnect development environment

This folder contains development-only setup material for the free Supabase project lirnvuitsjiwpumaugev.

- CORE_SCHEMA_SNAPSHOT.sql creates the original Amora database structure without copying member rows, messages, photos, payment records or auth users.
- CURRENT_PUBLIC_FUNCTIONS.sql captures current public function definitions for development preflight only; it is not a complete schema dump or production migration.
- OWNER_BOOTSTRAP.md explains how to create the first development owner and a separate support-staff test account.

The latest pre-launch migrations add:
- owner-controlled public feature switches and maintenance mode;
- row-level feature gates for Discover, Moments, Communities, Group Dates, Events, Music and paid memberships;
- maintenance-mode restrictions for authenticated database and private storage access;
- server-side guards for member RPCs and Paystack checkout;
- a support-only staff workspace, with the other staff scopes still locked.

See `MIGRATION_DRIFT_REPORT.md` for the completed reconciliation of all 79 development migration versions. Apply the ordered migrations to a fresh staging database and verify them before any production schema release.

Never apply the development schema snapshot or development-only test setup to production. Production changes must use the ordered migration files under supabase/migrations and require explicit launch approval.

The amora-prelaunch branch app is configured to use the development project's URL and publishable key. Do not replace these with production credentials until an explicit approval to publish AmoraConnect.
