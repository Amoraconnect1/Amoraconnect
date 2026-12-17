# AmoraConnect Group 10 — Payments and Subscriptions

**Prepared:** 2026-12-17  
**Status:** Checkout client and payment lifecycle candidate work assembled; live provider verification and release reconciliation remain gated.

## Product decisions

- Free: KSh 0.
- Plus: KSh 299/month.
- VIP: KSh 499/month.
- Premium: KSh 799/month.
- Paystack hosted checkout uses KES; personal M-Pesa details are not exposed to members.
- Paid membership purchases are non-refundable, including after account deletion.
- Payment audit records are retained when an account is deleted, with user linkage nulled under the approved retention design.

## Existing payment architecture

- Client invokes `initialize-paystack-payment` with the selected plan.
- Server selects the authoritative amount and currency; client cannot submit its own amount.
- Paystack returns a hosted authorization URL, which the client validates as HTTPS and a Paystack domain before navigation.
- Webhook validates the Paystack signature, reference, amount and currency before applying the payment.
- Payment attempts are idempotent; failed callbacks cannot downgrade a successful payment.
- Pending membership and skin attempts are protected against duplicate checkout.

## Client work added

- Added a payment return route for Paystack's `?payment=callback` redirect.
- Captures the provider reference before cleaning callback query parameters from the URL.
- Added a payment status page that looks up the authenticated member's own membership payment or skin purchase.
- Supports pending, successful and failed states; pending status warns members not to start another checkout while confirmation is unresolved.
- Successful membership status refreshes the member dashboard and skins; successful skin status refreshes the skin catalogue.
- Added a manual status refresh action.
- Clarified KES pricing, hosted Paystack checkout and non-refundable membership disclosure.

## Remaining Group 10 work

- Reconcile abandoned pending checkouts safely with Paystack's transaction verification API; do not simply expire a payment that may later succeed.
- Add support-assisted payment reconciliation and clear guidance for unresolved pending references.
- Verify webhook deployment/version, secrets, provider settings, callback origins and idempotency in production before enabling real checkout.
- Confirm subscription renewal/expiry handling and downgrade behavior.
- Confirm cancellation-at-period-end and plan-change rules.
- Confirm payment receipt/transaction history UI.
- Review tax/receipt requirements and international card/currency behavior before expanding beyond KES.
- Final provider sandbox and real-payment checks require explicit owner approval and remain deferred to the final testing/release phase.

## Member transaction history and pending-payment guidance — 2026-12-17

- Added a member-facing payment history panel covering the latest 20 membership and paid-skin transactions, with product, KSh amount, currency, status, timestamp and provider reference.
- Added a direct entry point from Membership plans and a refresh action that reloads both status and history. Queries are scoped to the authenticated member and rely on owner-read RLS.
- Pending checkout guidance now tells members not to pay again while the reference is unresolved and to contact support for reconciliation.
- This is display/history support only; downloadable receipts, tax-compliant receipts, admin support reconciliation UI, provider settings/secrets and live Paystack verification remain open.

## Release boundary

No payment was initiated, no live provider transaction was made, and no production payment rows, webhook versions, secrets or subscriptions were changed. The client and Edge Function candidate code remain on the development branch.
