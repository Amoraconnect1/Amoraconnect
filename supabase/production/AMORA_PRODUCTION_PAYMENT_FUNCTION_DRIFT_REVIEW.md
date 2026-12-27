# Amora production payment function drift review

**Status:** read-only review; documentation only  
**Reviewed:** 2026-12-27  
**Production project:** `jxhisqoyacqxpgcadsom`  
**No production changes:** no migrations, function deployments, payment requests, secrets, or member data were changed.

## Verified live deployment inventory

Supabase production currently reports:

- `initialize-paystack-payment`: ACTIVE, version 7, gateway `verify_jwt=false`.
- `paystack-webhook`: ACTIVE, version 6, gateway `verify_jwt=false`.

Both function bodies were retrieved directly from the production project for this review. Their handlers implement their own bearer-token or Paystack signature validation, respectively; gateway JWT verification being disabled is not by itself a finding.

## Live initializer findings

The deployed version 7 initializer:

- Validates the bearer token through Supabase Auth and uses the authenticated account email.
- Uses server-side `PAYSTACK_SECRET_KEY` and server-defined KES amounts for Plus (KSh 299), VIP (KSh 499), and Premium (KSh 799).
- Still accepts `product=obsidian-diamond` and creates a standalone KSh 70 `profile_skin_purchases` payment.
- This conflicts with the current Amora product decision: Obsidian Diamond is included with Premium and standalone skin checkout is disabled.

The current candidate source snapshot in the release branch is not proof of what is deployed. In particular, the repository initializer source returns HTTP 410 for standalone Obsidian checkout, while the retrieved production v7 function still implements the KSh 70 purchase path. Treat this as confirmed source/deployment drift until a reviewed replacement is safely deployed.

## Live webhook findings

The deployed version 6 webhook:

- Verifies HMAC-SHA512 against the raw request body.
- Verifies the transaction with Paystack and checks KES amount and customer email.
- Handles only `charge.success`; other events, including `charge.failed`, are acknowledged as ignored.
- Handles legacy standalone skin purchases as a direct status update.
- For membership captures, looks up the Auth user before invoking `process_amora_membership_payment`; a deleted/missing account therefore fails before a durable captured-unapplied reconciliation state can be recorded.
- Does not use the newer immutable skin-attempt / captured-unapplied flow present in the candidate webhook source.

The current release-branch webhook source supports signed success/failure event handling and additional captured-unapplied / immutable-attempt paths, but that source is not deployed evidence. Do not claim those protections are live.

## Live membership processing RPC

A read-only catalog query retrieved the production definition of:

`public.process_amora_membership_payment(text,timestamp with time zone)`

It locks the payment row and prevents a second successful processing, but when an active subscription exists it sets:

- `current_period_start = p_paid_at`
- `current_period_end = p_paid_at + interval '30 days'`

This resets the period on early renewal instead of extending unused time from the later of the existing period end or payment time. The reviewed renewal/expiry draft corrects this behavior, but it has not been applied to production.

The production catalog query also returned no `get_amora_membership_payment_status(text)` routine. The candidate client path that relies on that member-scoped status RPC must not be deployed until its database migration and grants are installed and verified.

## Required release gates

1. Reconcile the approved product rule: Obsidian Diamond is Premium-included; disable and remove standalone KSh 70 checkout from the production initializer and webhook path, while preserving historical ledger rows.
2. Stage and validate the payment schema, webhook, and RPC together on a production-shaped database. Include successful, failed, invalid-signature, amount/currency/email mismatch, replay, concurrent callback, deleted-account capture, and early-renewal cases.
3. Ensure provider-confirmed captures for deleted/missing accounts are durably recorded as `captured_unapplied` without granting an entitlement.
4. Install and verify the member-scoped payment-status RPC and its least-privilege ACL before deploying any client that calls it.
5. Correct early-renewal period extension and verify idempotency/concurrency.
6. Only deploy the coordinated, reviewed migration/function/client set after the user explicitly approves the production-impacting deployment. Do not execute live Paystack tests as a substitute for provider test-mode validation.

## Evidence boundary

This review is based on live Edge Function source retrieval, live Edge Function inventory, a read-only production function-definition query, and repository source comparison. No Paystack transaction was initiated. No production function, database object, setting, secret, or payment record was changed.


## Additional candidate-source review — 2026-12-27

A second-pass review of the repository remediation candidates found a product-policy gap that must be resolved before treating them as deployable:

- The candidate initializer correctly returns HTTP 410 for every non-empty `product` request, preventing new standalone skin checkout through that endpoint.
- However, the candidate payment-attempt migration still creates `profile_skin_payment_attempts` with a KSh 70 Obsidian-only constraint and grants service-role access.
- The candidate webhook still accepts successful payments against that attempt table and calls `process_amora_skin_payment`, which can create or update a successful standalone skin entitlement.
- The webhook also retains a legacy `profile_skin_purchases` callback path.

This may be intended only to reconcile historical or already-in-flight charges, but the current candidate does not itself enforce a cutoff proving that an attempt predates standalone checkout being disabled. The initializer's HTTP 410 response alone does not constrain other service-role writers or stale payment references.

**Required correction:** align the policy before staging. Prefer removing the new standalone-attempt creation/processing path if no legitimate pre-cutover attempts exist; otherwise explicitly scope reconciliation to an audited, finite set of pre-cutover references/records and ensure it cannot create new checkout attempts. Preserve historical successful purchase rows as records, but do not grant new standalone entitlements after the policy cutoff. Legacy callback handling must be narrowly justified and tested.

Additional candidate test requirements:
1. Reject a newly created standalone skin attempt after the policy cutoff.
2. Allow only explicitly grandfathered in-flight references, if any are identified from production records.
3. Prove a random/new KSh 70 reference cannot create a skin purchase.
4. Prove Premium membership entitlement grants Obsidian without a standalone payment.
5. Verify the webhook's membership path remains idempotent under duplicate and concurrent callbacks.

This is a repository-candidate finding, not a claim that the live system has changed. No production changes or Paystack transactions were made.
