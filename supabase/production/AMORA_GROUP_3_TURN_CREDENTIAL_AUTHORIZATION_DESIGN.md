# AmoraConnect Group 3 — TURN Credential Authorization Design

**Date:** 2026-12-17  
**Source:** Live development Edge Function `amora-turn-credentials` v2 and current `amora-prelaunch/app.js`.  
**Status:** Design only. No function was deployed or changed.

## 1. Current behavior verified

The development Edge Function:
- requires a valid signed-in Supabase user (JWT gateway verification enabled and `auth.getUser(token)` performed);
- keeps the Cloudflare TURN API key server-side;
- requests short-lived ICE server credentials with a six-hour TTL;
- returns only the ICE server configuration;
- does not currently require a call/conversation/session identifier;
- does not verify that the caller is a participant in an active conversation or Speed Date;
- does not enforce a per-user credential issuance rate limit.

The current development client invokes `amora-turn-credentials` without a request body. It does so before starting either a matched-member call or a Speed Date call.

## 2. Verified call-context contract in the client

The current `amora-prelaunch` call client has two distinct contexts:

### Matched conversation call
- `channelId` is the `conversations.id`.
- `partnerId` is the other matched member.
- Topic is `amora-call:<conversation_id>`.
- The development database has `conversations(id, match_id)` and `matches(id, user_a, user_b)`.
- The server can verify caller/partner membership by joining the conversation to its match row and checking that the two IDs are exactly the match participants.

### Speed Date call
- `channelId` is `amora_speed_date_sessions.id`.
- `partnerId` is the other session participant.
- Topic is `amora-speed-date:<session_id>`.
- The development session row has `participant_a`, `participant_b`, `status`, `starts_at`, `ends_at`, and `decision_expires_at`.
- The server should issue credentials only while the session is actually active and the caller/partner are its two participants. A completed/awaiting-decision session must not start or renew a media call.

## 3. Required server request contract

Replace the bodyless request with a small, explicit JSON contract:

- `contextType`: `conversation` or `speed_date`.
- `contextId`: UUID for the conversation or Speed Date session.
- `partnerId`: UUID of the other participant.

The function must ignore any client-supplied caller ID and derive the caller exclusively from the verified bearer token.

### Conversation authorization
1. Require a non-null authenticated caller.
2. Resolve `contextId` in `public.conversations`, join to `public.matches` on `match_id`.
3. Confirm caller and partner are exactly the two match participants.
4. Reject if the conversation/match is missing, either user is blocked by the other, or the match is no longer active.
5. Do not accept a user-supplied arbitrary Realtime topic as authorization.

### Speed Date authorization
1. Resolve `contextId` in `public.amora_speed_date_sessions`.
2. Require `status='active'`, `starts_at <= now()`, and `ends_at > now()`.
3. Confirm caller and partner are exactly `participant_a` and `participant_b` in either order.
4. Reject if either participant has blocked the other.
5. Preserve the existing-session drain rule only for status/decision operations; TURN media credentials are for an active call, not an awaiting-decision session.

## 4. Rate limiting and abuse controls

Implement a durable per-user issuance limiter before calling Cloudflare. Prefer a narrowly scoped database RPC/table with:
- caller ID derived server-side;
- context type and ID;
- issuance timestamp;
- a rolling-window limit (initial candidate: 6 credential issuances per user per 10 minutes, with a small per-context ceiling);
- service-role-only write/read access;
- no member-selectable access or public table grants;
- bounded retention/cleanup.

The exact threshold should be verified against legitimate reconnect behavior and provider constraints. A process-local in-memory counter is not sufficient because Edge Function instances are ephemeral and horizontally scaled.

The provider credential TTL should be reduced to the minimum practical call duration plus reconnect grace. The current six-hour TTL is much longer than the client call UI timeout and should be justified or shortened after the active call lifecycle is confirmed.

## 5. Client changes required

Update `refreshAmoraIceServers` to accept the active call context and invoke the Edge Function with `contextType`, `contextId`, and `partnerId`.

- For normal calls, pass `activeConversationId` and `activeChatPartnerId`.
- For Speed Dates, pass `amoraSpeedDateSession.session_id` and `partner_id`, with context type `speed_date`.
- For incoming-call acceptance, reuse the verified current channel context; do not infer authorization from a client-side channel string alone.
- On a 401/403 response, fail closed to STUN-only fallback or block call start according to the product decision; never bypass the server authorization failure.
- Ensure channel reconnect does not trigger unlimited TURN credential refreshes.

## 6. Isolated test matrix

- Anonymous request -> 401.
- Valid member with no context -> 400.
- Member supplies another member's conversation ID -> 403.
- Member supplies a conversation with a non-participant partner ID -> 403.
- Unmatched/deleted conversation -> 403.
- Blocked pair -> 403.
- Valid matched conversation participant pair -> 200 with only short-lived ICE credentials.
- Valid active Speed Date participants -> 200.
- Expired, cancelled, completed or awaiting-decision Speed Date -> 403.
- Swapped participant order for a valid pair -> 200.
- Rate threshold exceeded -> 429 without contacting Cloudflare.
- Missing TURN secrets -> 503 with no secret disclosure.
- Cloudflare 4xx/5xx/timeout/malformed response -> safe 502.
- Confirm caller ID cannot be spoofed in request JSON and credential refreshes are bounded.

## 7. Deployment gate

The function must not be deployed to production until:
- the conversation and Speed Date schema/RPC/policy prerequisites are installed and validated on isolated production-shaped staging;
- the rate-limiter migration/RPC is installed and tested;
- the matching client release sends the new context contract;
- Deno type checks and disposable authenticated/unauthorized/upstream-failure tests pass;
- the required TURN secret names are verified present without retrieving secret values.

The current production release client does not yet contain the voice/video call UI, and production lacks the Speed Date schema. This remains a Group 3/Group 7 dependency, not a deploy-now task.


## Client contract implemented in prelaunch — 2026-12-17

The `amora-prelaunch` call client now records context when its private call channel is created and sends:
- `contextType: "conversation"` with the conversation ID for matched chat calls;
- `contextType: "speed_date"` with the active Speed Date session ID for Speed Date calls;
- `partnerId` for the other authenticated participant.

Caller and receiver both use the same stored context when refreshing ICE servers. The client retains STUN fallback if the secure TURN endpoint is unavailable. The new server source and JWT config are staged in the branch but not deployed; the reservation RPC migration and runtime tests must pass first.

## Implementation and disposable CI status — 2026-12-17

The release branch now contains the candidate reservation migration and Edge Function described above. The prelaunch client sends the required context fields for both matched conversations and active Speed Date sessions. The SQL candidate checks exact participants, blocks in either direction, active Speed Date time/status, maintenance behavior and a six-per-ten-minute per-user issuance ceiling protected by a transaction advisory lock.

GitHub Actions release validation run 54 passed the PostgreSQL 17.12 disposable TURN authorization and rate-limit assertions, including nonparticipant/mismatched partner denial, active/expired/inactive Speed Date states, reverse-direction blocking, service-role-only RPC access and the rate threshold. Deno type-check also passed for the TURN Edge Function.

Remaining gate: no Supabase project was migrated and no TURN Edge Function was deployed or request-tested against live Supabase Auth, Realtime or Cloudflare. Isolated production-shaped Supabase staging, secret-presence verification by name only, and authenticated/unauthorized/upstream-failure integration tests remain mandatory.