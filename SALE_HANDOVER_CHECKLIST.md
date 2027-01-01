# AmoraConnect — Sale and Ownership Handover Checklist

This document is a practical handover plan for a potential acquisition. It is not a substitute for a signed sale agreement or legal advice. Complete the checks with the buyer before transferring control.

## 1. What is proposed for sale

- [ ] Confirm the exact legal seller and confirm they control the repository, brand assets and other materials being sold.
- [ ] Agree the exact assets included: application source, project documentation, AmoraConnect branding/artwork that the seller owns, and agreed configuration/migration materials.
- [ ] Agree the final price, currency, payment method, payment-clearing condition, handover date and any post-sale support in writing.
- [ ] State that the buyer receives the right to modify, extend, redesign, rebrand and commercially operate the transferred materials, subject to third-party licences and rights the seller does not own.
- [ ] List any excluded assets, accounts, personal information, services and credentials in the signed agreement.

## 2. Accounts and services — transfer safely

The buyer should preferably create their own provider accounts and receive transferred project ownership through the provider's supported process. Do not hand over personal account passwords.

- [ ] GitHub: agree whether the repository will be transferred to the buyer's GitHub account/organization or delivered as a complete source archive. Confirm access and ownership transfer only after cleared payment.
- [ ] Vercel: buyer creates/uses their own team and project; transfer the project using Vercel's supported transfer process where eligible, or redeploy from the transferred repository.
- [ ] Supabase: buyer creates/uses their own organization/project and performs an agreed database/schema migration. Do not assume a project transfer is available or that a database copy includes all provider settings, secrets, auth configuration, storage objects, policies or functions.
- [ ] Paystack: seller's merchant account, login, settlement bank details and secret credentials are excluded. Buyer opens/uses their own merchant account and configures their own API credentials, webhook URL and webhook secret.
- [ ] Domains, email, analytics, app-store accounts and other external services: list separately and transfer only if the seller owns them and the provider permits it.
- [ ] Rotate or revoke seller-controlled credentials only as part of a coordinated cutover after any required reconciliation and once the buyer's replacement configuration is ready.

## 3. Security and privacy

- [ ] Review the complete repository history and current files for accidentally committed secrets; rotate any credential that may have been exposed. A basic source scan is not a complete history audit.
- [ ] Confirm no personal passwords, API tokens, service-role keys, Paystack secret keys, private member records or private support material are included in the buyer package.
- [ ] Confirm the buyer demo uses synthetic or otherwise lawfully shareable data; do not provide private member records as a sales asset.
- [ ] Agree how any existing member accounts, personal data, payment records and legal obligations will be handled. Do not transfer personal data merely because the source code is sold.
- [ ] Review public commit metadata and repository visibility; remove unnecessary personal contact details from future public-facing materials where appropriate. Do not rewrite repository history without a separate risk review.

## 4. Intellectual property and licences

- [ ] Verify ownership or permission for the AmoraConnect name, logo, illustrations, photographs, fonts, icons, templates and other creative assets.
- [ ] Inventory third-party libraries and assets and retain their applicable licence notices/attributions.
- [ ] Decide whether a licence should be added for original seller-owned code and assets, and include the agreed assignment/licence terms in the signed sale agreement.
- [ ] Do not promise exclusive ownership of third-party components or rights that cannot legally be transferred.
- [ ] The repository currently has no root-level LICENSE file on the inspected main branch. This is a documentation gap, not proof that the seller owns every component.

## 5. Technical condition disclosed to the buyer

The buyer should be told that the site is deployed, but the project is not represented as a fully production-validated, revenue-generating business.

Known items requiring further validation or development include:

- Production-specific database migration compatibility and isolated staging validation.
- Full authentication and member-account journeys.
- Payment lifecycle, cancellation/failure handling, owner reconciliation and buyer-owned Paystack configuration.
- Actual owner/admin dashboard and administration workflows.
- Dating, matching, messaging, community, event and group-date user journeys.
- Storage/privacy rules, notifications, PWA installation/offline behaviour and responsive browser testing.
- Current payment-secret removal was reported by the seller but has not been independently verified; treat the live payment setup as requiring buyer-side configuration and testing.
- No independently verified active-user, subscriber, recurring-revenue or profitability figures are claimed.

The buyer should independently test the current deployment and review the repository, database schema, Edge Functions, RLS policies, storage policies and provider settings before accepting the project.

## 6. Suggested closing sequence

1. Sign a written asset purchase and IP transfer/ licence agreement identifying the exact assets and exclusions.
2. Buyer completes technical and legal due diligence and confirms acceptance of the disclosed condition.
3. Buyer pays using the agreed method. Verify cleared funds independently; do not rely on screenshots or payment promises.
4. Create buyer-owned GitHub, Vercel, Supabase and Paystack accounts/configuration.
5. Transfer repository/project ownership or deliver the agreed source and documentation package.
6. Migrate only the database, storage assets and records expressly agreed and lawfully transferable. Keep private member data out unless there is a lawful, documented basis and appropriate notices/consents.
7. Buyer configures fresh secrets, domains, webhooks, auth redirect URLs, storage settings and deployment settings.
8. Run agreed smoke tests in the buyer's environment; buyer confirms receipt and acceptance.
9. Remove seller's access and rotate/revoke seller-held credentials after successful cutover, while preserving records the seller is legally required to retain.
10. Record final handover date, transferred assets, exclusions and any agreed support period.

## 7. Items not to do before a buyer is confirmed

- Do not delete the production database, member records or storage objects.
- Do not disable or remove backend services that may still be needed for the live site without a coordinated plan.
- Do not publish private keys, secrets, account credentials or personal member data.
- Do not transfer personal GitHub, Supabase, Vercel or Paystack logins.
- Do not claim the product is fully production-ready, profitable or has active users without evidence.
- Do not merge/deploy unrelated production changes merely to make the sale listing look more complete.

## 8. Handover sign-off

- [ ] Sale agreement signed by both parties.
- [ ] Payment independently confirmed as cleared.
- [ ] Included and excluded assets acknowledged.
- [ ] Ownership/licence rights and third-party restrictions acknowledged.
- [ ] Buyer-owned provider accounts configured.
- [ ] Agreed source, documentation and transferable assets delivered.
- [ ] Buyer test/acceptance recorded.
- [ ] Seller access and credentials safely revoked/rotated after cutover.
- [ ] Final handover record saved by both parties.
