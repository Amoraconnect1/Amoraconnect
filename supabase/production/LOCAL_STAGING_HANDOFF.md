# AmoraConnect — production-shaped local staging handoff

**Purpose:** complete the work that can be prepared without changing production or paying for another Supabase project.

## Safety rules

- Use a disposable local Supabase stack or another isolated database. Never restore this baseline over development or production.
- The schema export is intentionally schema/catalog-only. It contains no production member rows, payment rows, auth users, or Storage objects.
- Keep the age private identity local/offline. Do not commit it, upload it to GitHub, or paste it into chat.
- The GitHub repository is public. Treat every Actions artifact as public unless the workflow explicitly encrypts it. Download and decrypt only on a trusted local machine.
- Do not apply draft migrations to production. Do not deploy Edge Functions or enable missing features as part of this staging exercise.
- Production read-only checks currently show `communities_enabled`, `events_enabled`, `group_dates_enabled`, and `music_enabled` are TRUE, while the production inventory does not show their dedicated tables/RPCs. Treat this as a release blocker. Do not expose these features in a client release until their full dependencies pass staging; any production flag correction requires separate explicit approval.

## Owner-only preparation

1. Generate an age key pair on a trusted local machine:
   ```sh
   age-keygen -o amora-export-key.txt
   age-keygen -y amora-export-key.txt
   ```
2. Keep `amora-export-key.txt` private and backed up securely. The second command prints the public recipient (starts with `age1`).
3. In GitHub repository Settings → Secrets and variables → Actions → Variables, add:
   - Name: `AMORA_EXPORT_AGE_RECIPIENT`
   - Value: the public recipient printed above.
4. PR #6 has already been merged into `main`; the manual, confirmation-gated, encrypted schema-only export workflow is available in the repository Actions tab. Never reveal or paste the database URL secret.
5. The latest recorded export attempt (run #22, 2026-12-22) passed URI parsing and reached the Supabase pooler, but `pg_dump` failed with PostgreSQL `FATAL: password authentication failed` for the configured database user. No schema dump, catalog metadata or encrypted artifact was produced. Earlier 103-character/no-URI-prefix diagnostics belong to older attempts and are not the current failure. Do not keep re-running the workflow, repeatedly replacing the secret, or resetting the database password. The current interim route is read-only catalog comparison through the connected database tools; resume direct export only if a concrete, safe credential-resolution path is established without exposing the secret.
6. Only after the URI issue is resolved and a new run produces an encrypted artifact should the owner download it to a trusted local machine. Decrypt and extract:
   ```sh
   age --decrypt --identity amora-export-key.txt \
     --output amora-production-schema-export.tar.gz \
     amora-production-schema-export.tar.gz.age
   tar -xzf amora-production-schema-export.tar.gz
   ```
7. Inspect archive contents before restore. Confirm it contains only the expected schema dump and catalog metadata. Do not import data or roles.

## Local Supabase setup

Install Docker and the Supabase CLI, then from a clean working directory:

```sh
supabase init
supabase start
supabase status
```

Use a dedicated local project directory or a disposable clone. Do not point local CLI commands at production. Inspect the dump first. Copy the local database URL shown by `supabase status` and restore only after the hostname guard below passes. The default local Supabase database normally listens on `127.0.0.1`; do not use a hosted URL here.

```sh
# Set this manually from the local `supabase status` output.
LOCAL_DB_URL='postgresql://postgres:postgres@127.0.0.1:54322/postgres'

case "$LOCAL_DB_URL" in
  postgresql://*@127.0.0.1:*/*|postgresql://*@localhost:*/*) ;;
  *) echo "Refusing restore: database URL is not loopback/local" >&2; exit 1 ;;
esac

psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 \\
  -f ./amora-production-public-schema.sql
```

Run this only against a fresh disposable local database. If the dump contains Supabase-managed objects that conflict with the local stack, stop at the first error; do not blindly edit or skip statements. Inspect the failing object, determine whether it belongs in the local baseline, and record any explicitly excluded object before continuing. Never substitute a production or shared-development URL.

The export is a production baseline, not a complete hosted Supabase clone. Auth users, Storage object bytes, secrets, Edge Function deployments, network settings and external payment provider state are intentionally absent. Recreate only synthetic actors and test objects locally.

## Validation sequence

1. Run `supabase/production/PREFLIGHT_READ_ONLY.sql` against the restored local baseline and save its output:
   ```sh
   set -o pipefail
   psql "$LOCAL_DB_URL" -X -v ON_ERROR_STOP=1 \\
     -f supabase/production/PREFLIGHT_READ_ONLY.sql \\
     | tee amora-staging-preflight-baseline.txt
   ```
2. Compare the baseline catalog against the inventory and metadata export. Confirm expected production counts before applying any draft.
3. Build the migration chain from the documented dependency map. The live migration histories currently have zero exact version-ID matches (20 production rows vs 81 development rows); two migration names are shared but have different version IDs. Do not run `supabase db push` or replay the development migration folder against production. Reconcile each candidate against the restored production baseline, then apply one reviewed migration wave at a time in a disposable local database.
4. After each wave, rerun the preflight and capture before/after catalog deltas.
5. Run the SECURITY DEFINER actor matrix in `supabase/production/SECURITY_DEFINER_ACTOR_TEST_MATRIX.sql` using synthetic IDs created only in local staging.
6. Run the ACL, RLS, Storage, Realtime, payment replay, retention and account-deletion test suites. Use synthetic data and mocked provider callbacks.
7. Run the existing GitHub Actions disposable validation workflow and Deno type checks.
8. Test the matching client against the migrated local schema. Verify feature-off and maintenance behavior.
9. Record failures and remediation; rerun the full suite from a clean baseline after changes.

## Exit criteria

Staging is not passed until all of the following are evidenced:

- Ordered migrations apply cleanly to the production-shaped baseline.
- No unexpected destructive changes, data loss, privilege broadening or SECURITY DEFINER exposure.
- Anonymous, authenticated, admin, staff and service-role behavior matches the approved actor matrix.
- Incognito, blocked, hidden and non-discoverable profiles do not leak through direct queries or RPCs.
- Existing payment/subscription history survives migration and webhook replay is idempotent.
- Account deletion preserves legally/operationally required payment records and anonymizes moderation references as designed.
- Storage bucket privacy, owner policies, deletion enumeration and signed URL access are verified.
- Realtime publication and notification constraints match the deployed client contract.
- Feature and maintenance gates behave correctly.
- All release CI jobs pass, and an owner approves the production rollout separately.

## Current hold points

- PR #6 is merged. The schema-only workflow is present on `main`.
- The export workflow is paused after a database password-authentication failure at the Supabase pooler; it produced no artifact. Do not repeat password resets or secret replacements.
- The current workflow includes an age recipient value; keep the age private identity local/offline.
- The local decrypt/restore steps still require the owner's machine.
- Production DDL, Edge Function deployment and release merge remain blocked pending successful staging and explicit owner approval.


## Updated export status — 2026-12-24

The previous URI-format issue is no longer the latest observed failure. The latest recorded run parsed the saved URI and reached the pooler, then failed authentication for the configured database user. No export was created. Keep the age private identity local and do not ask the owner to share the database URL or private key.

Read-only catalog comparison is available as an interim path. Latest counts remain materially different (production: 18 tables, 106 columns, 88 constraints, 47 indexes, 37 RLS policies, 6 routines, 4 triggers; development: 49 tables, 339 columns, 253 constraints, 133 indexes, 70 RLS policies, 74 routines, 16 triggers). These counts do not replace a complete schema-only restore, and they do not authorize applying development migrations to production.
