# AmoraConnect development environment

This folder contains development-only setup material for the free Supabase project `lirnvuitsjiwpumaugev`.

- `CORE_SCHEMA_SNAPSHOT.sql` creates the original Amora database structure without copying member rows, messages, photos, payment records or auth users.
- `OWNER_BOOTSTRAP.md` explains how to assign the first development owner after a test account signs up.

Never apply the schema snapshot to production. Production changes must use the ordered migration files under `supabase/migrations`.

The `amora-prelaunch` branch app is configured to use the development project's URL and publishable key. Do not replace these with production credentials until an explicit launch approval is given.
