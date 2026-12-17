# Group 2 — Dating, Discovery, Location and Entitlement RPC Review

Date: 2026-12-17
Environment: development project `lirnvuitsjiwpumaugev`
Method: read-only review of selected SECURITY DEFINER function bodies.

## Likes and matching entry points

- `send_amora_like(uuid)` derives the sender from `auth.uid()`, rejects self/invalid targets, serializes per-user activity with an advisory transaction lock, checks discoverability and visibility, blocks either-direction blocked pairs, enforces plan-based daily limits, and inserts the like.
- `send_amora_priority_like(uuid)` applies the same identity, visibility, block and concurrency checks; it additionally enforces VIP/Premium eligibility and separate daily priority limits.
- `send_amora_super_like(uuid)` applies the same identity, visibility, block and concurrency checks; it enforces tier-specific daily super-like limits and the daily like cap, then writes both the super-like and ordinary-like records.

These are appropriate server-side enforcement points. Frontend limits should be treated as presentation only; the RPCs are authoritative.

## Discovery and location privacy

- `save_amora_discovery_location(latitude, longitude, share_approximate)` validates coordinate ranges, derives the owner from `auth.uid()`, and upserts only that user's location. Sharing is gated by the Discover feature flag and maintenance state.
- `set_amora_nearby_sharing(boolean)` updates only the row owned by `auth.uid()`.
- `get_amora_nearby(radius)` reads only the caller's location as the origin; returns only profiles that opted into approximate sharing; excludes undiscoverable, incognito, hidden-visibility, blocked, already-liked and passed profiles; clamps the radius to 1–200 km; rounds returned distances to 5 km increments; and caps results at 50.

The approximate-distance rounding and opt-in check are important privacy invariants. Do not expose raw coordinates through the client or public profile APIs.

## Entitlement status and profile cosmetics

- `get_amora_entitlement_status()` requires a signed-in user, checks maintenance state, derives the current plan server-side, and computes daily likes, super likes, priority likes, undo-pass usage and monthly boosts. It reads the private `member_entitlement_usage` and `amora_profile_boosts` tables rather than exposing them directly.
- `select_amora_profile_skin(text)` derives the member identity from `auth.uid()`, checks the active membership tier against a fixed skin allowlist, and requires a successful purchase record for the paid Obsidian Diamond skin.
- `get_amora_visible_profile_memberships(uuid[])` returns only active plan labels for the caller, admins, or profiles visible under discovery/visibility/incognito rules.
- `get_amora_visible_profile_skin_selections(uuid[])` applies the same visibility rules and separately checks each skin's tier or successful paid-purchase entitlement.

These RPCs centralize plan and cosmetic authorization. Keep the skin catalog allowlists synchronized between selection and display functions, and test that expired memberships no longer qualify for paid-tier skins.

## Review notes and next tests

1. Verify every member-facing RPC rejects null `auth.uid()` before any write. In `set_amora_nearby_sharing`, the owner predicate means an unauthenticated caller updates no row; an explicit sign-in error would improve clarity but is not required to prevent cross-user writes.
2. Verify all like variants create consistent match/notification records through their triggers and that the advisory lock prevents limit races under concurrent requests.
3. Test mutual blocks, incognito, hidden visibility, opt-out from nearby sharing, coordinate boundaries, radius clamping, and distance rounding.
4. Test all plan limits at boundary values and across UTC midnight/month boundaries.
5. Test expired plan and paid-skin entitlement behavior, including refunds/chargebacks if those are ever supported.
6. Review the remaining match, pass/undo, boost activation, messaging and social RPCs before closing the broader security pass.

No schema, function, grant, policy, data, or production object was changed.
