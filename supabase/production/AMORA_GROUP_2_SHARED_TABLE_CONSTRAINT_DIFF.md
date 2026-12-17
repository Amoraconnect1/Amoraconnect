# AmoraConnect — Shared Production Table Constraint Diff

**Prepared:** 2026-12-17  
**Baseline:** PRODUCTION_CATALOG_SNAPSHOT_2026-12-16.json  
**Scope:** All captured production public tables touched by the ordered bundles or auxiliary drafts.  
**Status:** Static semantic review of known shared-table deltas; final catalog replay remains Group 12.

## 1. Shared-table constraint decisions

| Table | Production baseline | Candidate delta | Integrity / migration decision |
|---|---|---|---|
| profiles | PK/FK id -> auth.users CASCADE; username regex; case-insensitive unique lower(username); visibility CHECK public/members/private; display name 1–40; bio <=300 | Bundle 01 adds is_verified boolean NOT NULL DEFAULT false; bundle 05 adds incognito_enabled boolean NOT NULL DEFAULT false | Preserve all existing checks and username uniqueness. Existing members are not auto-verified or placed in incognito. No FK or unique-key rewrite. |
| messages | conversation_id and sender_id FKs CASCADE; body CHECK requires 1–5,000 trimmed characters; conversation/created index | Bundle 01 adds message_type, media_path, media_mime_type, duration_seconds, read_at; message_type allowlist text/image/video/voice; media-path/type/duration CHECK; body CHECK permits empty body only for non-text | Keep 5,000-character ceiling and non-empty text messages. Attachment-only media must have a media path; voice duration, when present, is 1–120 seconds. Existing conversation/created index is an exact production overlap guarded by IF NOT EXISTS. |
| member_reports | Reporter/reported IDs NOT NULL with CASCADE; reason/status allowlists; details <=1,000 | Bundle 01 adds reviewed_by SET NULL and review_note <=500; retention draft makes both participant IDs nullable SET NULL, adds anonymized_at and clears both IDs/details/review note/reviewer before Auth deletion | Keep reason/status/timestamps for safety trends, but retain no participant identifiers or free text after either participant deletes their account. Moderation queue must support NULL member IDs. |
| moments | user_id FK CASCADE; media_type image/video; moderation status pending/approved/rejected; caption <=500 | Bundle 02 adds expires_at and a deterministic created_at+24h backfill; trigger maintains expiry; check constrains expiry to after creation and no later than 24 hours; bundle 07 adds moderator metadata | Existing content gets expiry based on original created_at, not migration time. Keep pending content hidden from members. Moderation metadata is nullable until reviewed. |
| membership_payments | user_id NOT NULL FK CASCADE; subscription_id SET NULL; plan plus/vip/premium; amount 299/499/799; currency KES; provider paystack; status pending/successful/failed/refunded; unique reference | Bundle 02 adds captured_unapplied to the membership payment status allowlist; account-retention draft alone changes user_id nullable SET NULL; payment processor guards null owner and duplicate callbacks | Preserve provider reference and financial audit fields. A verified late charge with null owner becomes captured_unapplied and grants no subscription. These responsibilities are now separated and ordered; verify the final combined state in rehearsal. |
| profile_skin_purchases | user_id NOT NULL FK CASCADE; skin_id fixed to obsidian-diamond; amount 70 KES; paystack; status pending/successful/failed; unique reference and unique (user_id,skin_id) | Group 5 safeguards add captured_unapplied; account-retention draft makes user_id nullable SET NULL; separate immutable profile_skin_payment_attempts ledger records retries | A deleted account retains non-identifying purchase history but no skin entitlement. Multiple NULL user_id values after deletion are compatible with PostgreSQL UNIQUE NULLS DISTINCT semantics. Verify the Group 5 status/attempt ledger and account-retention FK change together in rehearsal. |
| notifications | user_id FK CASCADE; match_id NOT NULL FK CASCADE; type CHECK only new_match; unique (user_id,match_id,type) | Bundle 02 makes match_id nullable, adds Moment/community/event/music FKs, eight-type allowlist, event-reference CHECK and event-specific partial unique indexes | Each type must carry exactly its corresponding parent FK. Existing new_match rows remain valid. Producer triggers and unique conflict targets must be sequenced after these columns/checks. |
| amora_global_settings | Existing eight-key CHECK includes maintenance_mode; updated_by nullable FK SET NULL; setting_key PK | Bundle 03 CREATE TABLE IF NOT EXISTS is a no-op on production. Feature RPC allowlist manages seven feature flags and treats maintenance separately | Preserve production's eight-key CHECK and SET NULL FK. Do not replace the table with the narrower development definition or erase maintenance_mode. |
| profile_likes | Unique (from_user_id,to_user_id), no-self CHECK, sender FK and recipient FK CASCADE; recipient index | Bundle 06 adds is_priority boolean NOT NULL DEFAULT false and priority inbox index | Preserve unique directed-pair behavior. Priority is metadata on the existing row, not a second like row. Keep existing recipient index until query plans justify any removal. |
| moment_comments | moment_id/user_id FKs CASCADE; content 1–500; moderation_status pending/approved/rejected | Bundle 07 adds moderated_by SET NULL, moderated_at and moderation_note | Preserve existing content/status checks and ownership FKs. Moderator metadata remains nullable until reviewed. |

## 2. Production tables with no direct shared-table constraint delta

The following captured public tables are not directly altered by the seven candidate bundles' shared-table changes: conversations, matches, membership_subscriptions, moment_likes, private_user_details, profile_passes, profile_skin_selections and user_blocks. Their existing PK/unique/check/FK definitions remain the production baseline. Feature RPCs and policies may reference them, but do not silently change their constraints.

## 3. Exact baseline rules retained

- matches: unordered pair is enforced by user_a < user_b and UNIQUE(user_a,user_b); both member FKs cascade.
- conversations: UNIQUE(match_id); match FK cascades.
- profile_passes: unique directed pair, no-self check and both member FKs cascade.
- user_blocks: composite PK (blocker_id,blocked_user_id), no-self check and both member FKs cascade.
- membership_subscriptions: plan/status CHECKs retained; user_id FK cascade; period boundaries are enforced by entitlement logic, not by client labels.
- private_user_details: one row per Auth user and adult DOB CHECK; DOB remains private.
- moment_likes: composite PK (moment_id,user_id), parent and member FKs cascade.
- profile_skin_selections: one row per member; selection remains entitlement-checked by RPC/trigger rather than a client-editable tier flag.

## 4. Known semantic index overlap

- The candidate priority inbox index begins with to_user_id and therefore overlaps the existing recipient-only profile_likes index for simple equality filtering.
- The priority inbox index adds is_priority and created_at ordering; the existing recipient-only index may still serve queries ordered only by created_at. Retain both until actual query plans are reviewed.
- messages_conversation_created_idx is the sole exact candidate-to-production index overlap and is idempotent.

## 5. Open Group 2 semantic checks

- Confirm every exact production constraint name/action and candidate replacement against a fresh catalog snapshot.
- Review all partial/expression index predicates and any operator-class/collation differences.
- Reconcile duplicate account-retention/payment-status changes before creating the final migration manifest.
- Verify all candidate FK actions, nullability transitions and trigger ordering in the disposable production-shaped rehearsal during Group 12.
- Do not infer a successful rehearsal from this static document.

## 6. Safety

No database was changed. This document is a static compatibility contract and does not authorize migration execution.
