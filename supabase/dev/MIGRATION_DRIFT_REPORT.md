# Development migration history reconciliation

**Checked:** 2026-12-16  
**Development Supabase project:** `lirnvuitsjiwpumaugev`  
**Git branch:** `amora-prelaunch`

## Finding

The development database reports **79 applied migrations**, while this repository contains **50 ordered SQL migration files** under `supabase/migrations/`.

The following database migrations do not currently have a matching ordered SQL file in the repository:

- `20261214204248_amora_core_schema_snapshot`
- `20261215081616_visible_profile_membership_labels`
- `20261215212822_add_incognito_profile_privacy`
- `20261215212858_enforce_incognito_on_profile_maintenance_policy`
- `20261215213029_tighten_media_storage_policies`
- `20261215213202_secure_membership_payment_records`
- `20261215213356_enforce_incognito_across_discovery_endpoints`
- `20261215213416_remove_broad_feature_and_maintenance_rls_policies`
- `20261215213452_complete_incognito_rls_visibility_rules`
- `20261215213501_allow_incognito_profiles_to_liked_members`
- `20261215213506_keep_initiated_incognito_likes_visible`
- `20261215213519_require_server_side_like_quota_enforcement`
- `20261215213602_hide_incognito_profiles_from_boost_ranking`
- `20261215213630_restrict_member_discovery_helper_rpcs`
- `20261215214101_add_priority_likes`
- `20261215214357_add_secure_speed_dating_sessions`
- `20261215214410_harden_speed_date_session_decisions`
- `20261215214428_allow_early_speed_date_decisions`
- `20261215214559_require_speed_date_preference_profiles`
- `20261215214633_add_finish_speed_date_rpc`
- `20261215214655_require_finished_speed_date_before_choice`
- `20261215214727_bind_speed_date_signals_to_session_members`
- `20261215214740_enforce_speed_date_decision_deadline`
- `20261215214907_add_astrology_compatibility_lookup`
- `20261215215104_limit_astrology_to_visible_adult_profiles`
- `20261215215141_remove_duplicate_match_notifications_trigger`
- `20261215215206_cancel_speed_dates_after_member_block`
- `20261216063554_add_missing_foreign_key_indexes`
- `20261216063710_consolidate_member_profile_and_payment_policies`

The original baseline is stored as `supabase/dev/CORE_SCHEMA_SNAPSHOT.sql`, but the applied baseline migration record is not represented as a numbered file under `supabase/migrations/`.

## Why this matters

The development database has schema changes that cannot all be recreated from the checked-in migration sequence alone. A clean environment, future developer, or production release cannot safely reconstruct the current development schema from the repository history as it stands.

## Additional recovery work

A development-only `CURRENT_PUBLIC_FUNCTIONS.sql` file now records the 73 current public function definitions and is included in the static preflight. This improves function-source traceability, but it does **not** recover the missing ordered migrations or the complete table, trigger, policy, grant, and storage DDL. The 29 missing migration records therefore remain a release-reconciliation task.

## Safe handling

- Do not reset the development database.
- Do not merge the development database branch into production as a shortcut.
- Do not apply the development snapshot to production.
- Before production release, reconstruct and review the missing SQL migrations (or create a reviewed, idempotent baseline/reconciliation migration), then verify the resulting schema against a fresh staging database.
- Keep production credentials and production migrations separate from this development work.

This report records migration drift; it is not itself a database migration and makes no database changes.
