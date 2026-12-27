# AmoraConnect production migration-history refresh

**Checked:** 2026-12-27  
**Project:** production Supabase project `jxhisqoyacqxpgcadsom`  
**Method:** read-only Supabase migration-history listing  
**Impact:** none; no SQL or migration was applied.

## Current recorded production history

The live project currently reports **22 applied migrations**, not the 18 recorded in the older 2026-12-16 build-plan baseline. The latest recorded migration is `20261224072218`.

| Version | Migration |
|---|---|
| 20261212074634 | create_amora_membership_payments |
| 20261212104228 | grant_membership_payment_access_to_service_role |
| 20261212113419 | create_profile_avatar_storage |
| 20261212133408 | create_profile_skin_selections |
| 20261212145143 | create_amora_moments_and_private_storage |
| 20261212161209 | create_amora_moment_likes_and_comments |
| 20261212181606 | profile_likes_and_mutual_matches |
| 20261212183433 | add_match_notifications |
| 20261213051742 | enable_messages_realtime |
| 20261213053631 | enable_amora_online_presence_channels |
| 20261213060908 | add_missing_foreign_key_indexes |
| 20261213093847 | update_profile_skin_membership_names |
| 20261213162544 | add_member_safety_reports_and_blocks |
| 20261213165130 | enforce_blocks_on_private_messages |
| 20261213182702 | grant_user_blocks_table_access |
| 20261215075013 | production_paystack_atomic_processing_prerequisites |
| 20261215081640 | visible_profile_membership_labels |
| 20261215205605 | tighten_member_privacy_rpc_permissions |
| 20261218030924 | harden_amora_security_and_fk_indexes |
| 20261218031020 | align_public_feature_flags_invoker_view |
| 20261224072204 | amora_admin_helper_foundation |
| 20261224072218 | amora_admin_dashboard_core |

## Consequences for migration planning

1. Refresh every plan/checklist that still says production has 18 applied migrations. The recorded baseline is now 22.
2. Keep the 81-development-migration history separate. Do not replay development history or insert development version rows into production.
3. Reconcile the actual live catalog against these 22 history entries; migration history alone does not prove that every object remains identical to its source.
4. Any new production-specific migration must use a newly generated version after the current latest version and be ordered against the actual live catalog, not the old 18-migration snapshot.
5. The seven candidate bundles remain staging-only drafts. The known bundle 04/05 transaction packaging defects must be corrected and validated before any sequence is considered executable.

## Release status

This refresh closes the migration-history count/date refresh only. It does **not** close production-schema compatibility, full source-to-catalog diff, isolated staging execution, client compatibility, backup/restore, or release approval.

No production data, schema, functions, policies, secrets, payment configuration, or live payments were changed.
