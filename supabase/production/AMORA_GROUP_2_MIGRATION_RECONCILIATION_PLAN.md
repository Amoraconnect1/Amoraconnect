# Group 2 — Migration History Reconciliation and Safe Rollout Plan

Date: 2026-12-17
Projects:
- Production: `jxhisqoyacqxpgcadsom`
- Development: `lirnvuitsjiwpumaugev`

Method: read-only comparison of Supabase migration ledgers and repository source search.

## Migration ledger comparison

- Production has 18 recorded migrations, beginning 2026-12-12 and ending 2026-12-15.
- Development has 81 recorded migrations, beginning 2026-12-14 and ending 2026-12-16.
- The two ledgers do not represent a common sequential history. Development contains a broad core snapshot and feature/security follow-up migrations; production has its own incremental production setup and hardening history.
- The repository search did not locate source files for the migration names `amora_core_schema_snapshot` or `create_amora_membership_payments`. The applied migration ledger exposes names and versions, not the full SQL source.

## Critical rule

Do not copy development's 81 ledger records into production, and do not mark migrations as applied merely to make the ledgers look aligned. Do not create a synthetic baseline migration that assumes the current development schema without a reproducible SQL source and independent validation.

## Required source recovery before implementation

For every proposed production migration, recover and preserve:
- complete table DDL and column defaults;
- primary/foreign/check/unique constraints;
- indexes and index predicates;
- trigger definitions and trigger function bodies;
- RLS enablement, policies, grants and default privileges;
- function definitions, owners, SECURITY DEFINER settings, search paths and execute ACLs;
- Storage bucket definitions and object policies;
- required extensions and enum/type definitions;
- dependency order and rollback/forward-recovery notes.

If original migration SQL cannot be recovered from the repository or an authorized source, generate a schema snapshot from the development catalog as a *new reviewed source artifact*, not as an inferred reconstruction of the historical migration. Compare the snapshot against both environments before using it.

## Recommended feature rollout batches

1. **Core foundation:** identity/profile columns, usernames, dating preferences, profile visibility, safety/blocking primitives and required indexes.
2. **Matching/discovery:** recommendation and nearby lookup functions, likes, matches, passes, boosts, entitlement usage, incognito visibility rules.
3. **Membership/payments/cosmetics:** plan/entitlement definitions, skin catalog/selections, payment tables and indexes, public settings, atomic payment RPC and exact service-role-only grants.
4. **Messaging/media/social:** messages and read receipts, reactions, media metadata, Moments and moderation, likes/comments, notifications and preferences.
5. **Communities/events/group experiences:** communities, membership/posts, events/RSVPs, group dates, music shares, speed-date queue/sessions and their indexes.
6. **Operations and moderation:** reports, verification requests, risk flags, support tickets, admin/staff permission tables, audit tables, trigger functions and staff/admin RPCs.
7. **Infrastructure integrations:** push subscriptions and delivery, TURN credentials, account deletion, provider secrets and production Edge Functions.

Within each batch, deploy schema before functions, functions before Edge Functions, and server-side dependencies before enabling the corresponding UI feature. Keep feature flags off until the full slice is validated.

## Production-specific protections

- Preserve existing payment records and the current payment RPC/webhook contract.
- Do not cascade-delete financial records or required audit history during account deletion.
- Keep service-role credentials out of browser code.
- Keep admin/audit/risk and push-subscription tables server-only unless a reviewed narrow access policy is explicitly required.
- Maintain private Storage for verification selfies, chat media and Moments.
- Keep production's current working features available while new feature slices are staged.

## Exit criteria for Group 2

Group 2 cannot be marked complete until:
1. The authoritative schema source is recoverable and version-controlled.
2. All development-only tables and columns are classified as production-required, optional, or development-only.
3. Function body/ACL parity for shared RPCs is verified.
4. Every new table has reviewed RLS and grants.
5. Trigger, Storage and foreign-key dependencies are validated.
6. A clean ordered migration set is generated and reviewed.
7. Database-level regression checks are ready for the final testing phase.
8. A production rollout and forward-recovery plan is documented.

No migration was applied, no migration ledger was edited, and no production or development schema/data was changed.
