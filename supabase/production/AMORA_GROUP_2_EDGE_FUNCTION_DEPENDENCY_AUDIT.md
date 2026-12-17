# Group 2 — Edge Function and Server-Only Table Dependency Audit

Date: 2026-12-17

Scope: read-only inspection of active Supabase Edge Functions in the Amora development and production projects. No database, function, secret, or deployment changes were made.

## Environment inventory

Production project `jxhisqoyacqxpgcadsom` currently exposes two active Edge Functions:
- `initialize-paystack-payment`
- `paystack-webhook`

Development project `lirnvuitsjiwpumaugev` currently exposes six active Edge Functions:
- `amora-turn-credentials`
- `paystack-webhook`
- `manage-push-subscription`
- `delete-account`
- `initialize-paystack-payment`
- `send-push-notification`

The production project does not yet have the development-only TURN, push-subscription management, account-deletion, and push-delivery functions. This is an environment parity/deployment decision, not an automatic instruction to deploy them.

## Confirmed server-side table dependencies

| Edge Function | Direct database dependencies observed | Architecture implication |
|---|---|---|
| `manage-push-subscription` | `amora_push_subscriptions` | Server-managed write path uses service-role access after verifying the caller's JWT. It checks endpoint ownership and validates supported push hosts and subscription keys. The table must remain inaccessible to arbitrary client writes. |
| `send-push-notification` | `notifications`, `member_notification_preferences`, `amora_push_subscriptions` | Internal webhook-style sender authenticates with a dedicated shared secret, reads the target notification and member preferences, observes feature switches and quiet hours, and cleans expired subscriptions. Preferences and subscription tables are backend dependencies. |
| `paystack-webhook` | `membership_payments`, `profile_skin_purchases`; RPC `process_amora_membership_payment`; Auth user lookup | Payment completion is server-verified against Paystack and account email. Membership activation is delegated to a transactional RPC. Skin payment processing updates the pending purchase row. These payment records must be retained/auditable and must not be cascade-deleted with a member. |
| `initialize-paystack-payment` | `membership_payments`, `profile_skin_purchases`; RPC `get_amora_public_settings` | Pending payment rows are created server-side, with fixed KES plan/skin amounts and maintenance/premium feature checks. Client-supplied amounts are not trusted. |
| `delete-account` | Auth admin API and Storage; full source needs focused follow-up for exact relational cleanup | Account deletion is a privileged server workflow. Its response explicitly says completed purchases are not refunded and eligible payment audit records are retained without the account link. Preserve payment history and deletion audit requirements. |
| `amora-turn-credentials` | Auth verification; external Cloudflare TURN API | No public table dependency observed in the inspected source. It validates a real user session and keeps TURN secrets server-side. |

## Why the ten no-policy tables should not receive blanket member policies

The earlier RLS inventory identified these development tables with RLS enabled but no direct policies:
- `amora_admin_activity_log`
- `amora_admin_staff_permission_audit`
- `amora_admin_staff_permissions`
- `amora_admins`
- `amora_profile_boosts`
- `amora_push_subscriptions`
- `amora_risk_flags`
- `amora_speed_date_queue`
- `amora_support_ticket_audit`
- `member_entitlement_usage`

This inspection confirms `amora_push_subscriptions` is deliberately accessed through trusted Edge Functions using service-role credentials. It should remain server-managed; do not add broad authenticated CRUD policies. The remaining nine tables still require RPC, trigger, admin UI, and server-function tracing before any policy or migration is proposed.

## Notification preference dependency

`send-push-notification` reads these preference fields from `member_notification_preferences`:
- category switches: `likes_matches`, `messages`, `moments`, `community_activity`, `music_discovery`, `product_updates`, `group_notifications`
- quiet-hours controls: `quiet_hours_enabled`, `quiet_hours_start`, `quiet_hours_end`, `quiet_hours_timezone`

It also checks platform feature flags for Discover, Moments, Communities, Events, Music and Group Dates. Any production migration for this table must match the deployed function contract, and the settings UI must be checked for matching defaults and validation.

## Security and deployment observations

1. Both payment functions are configured with gateway JWT verification disabled because Paystack calls the webhook without a member JWT; the webhook independently verifies the Paystack HMAC signature. Payment initialization performs its own member-token validation.
2. Push subscription management has gateway JWT verification enabled and independently calls `auth.getUser` before service-role database operations.
3. Push delivery has gateway JWT verification disabled but requires a dedicated webhook secret of at least 32 characters and validates the notification UUID before reading records.
4. TURN credentials have gateway JWT verification enabled and independently verifies the member token.
5. Service-role usage is confined to server-side Edge Function code in the inspected functions. Never copy service-role credentials into browser code.
6. Development and production Edge Function inventories differ. Do not deploy every development function automatically; first confirm production feature readiness, secrets, provider configuration, database migrations, and UI dependencies.
7. The push sender references additional notification types for communities, events, music and group dates. These feature families must be included in the broader table/RPC/trigger migration map.

## Outstanding Group 2 work

- Trace the remaining no-policy tables through SQL functions, triggers, admin/staff UI and client code.
- Inspect the complete `delete-account` function and its database cleanup/audit contract.
- Verify the exact schema and grants for `process_amora_membership_payment` and `get_amora_public_settings`.
- Reconcile the notification preference schema with the settings UI and push sender.
- Build the production migration series from verified source DDL, not by replaying development migration history.
- Validate all foreign keys, indexes, triggers, grants, RLS policies, Storage references and rollback/forward-recovery steps before production rollout.

## Change log

This document is an audit artifact only. No production schema or data was changed, no Edge Function was deployed, and no secrets were read or modified.
