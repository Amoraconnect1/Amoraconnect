# AmoraConnect — Asset Sale Term Sheet Template

**Draft for discussion only. Not a signed contract and not legal advice.** Have a qualified lawyer in the relevant jurisdictions review and convert this into a binding agreement before accepting payment or transferring assets.

## 1. Parties and transaction

- Seller legal name: [full legal name]
- Seller contact: [contact details]
- Buyer legal name / company: [full legal name]
- Buyer contact: [contact details]
- Effective date: [date]
- Asset: AmoraConnect dating/social-connection web application and only the specific transferable assets listed in Schedule A.
- Purchase price: **US$8,000**, unless both parties agree in writing to a different final amount.
- Payment currency and method: [agree in writing]
- Payment due date: [date / milestone]

## 2. Assets included

Subject to verification of seller ownership and third-party rights, Schedule A may include:
- Current AmoraConnect source code in the agreed GitHub repository and the specific branch/commit identified at closing.
- Project documentation and handover materials.
- AmoraConnect name, logo, artwork and brand files only to the extent owned or transferable by the seller.
- Agreed database schema, migration files and configuration documentation.
- Agreed domain or other assets only if specifically listed and legally transferable.

**Baseline to identify at closing:** repository URL [confirm], branch [confirm], commit SHA [confirm], live website https://amoraconnect.vercel.app/.

## 3. Rights granted or assigned

After the seller receives the full cleared purchase price, and subject to applicable law and third-party licence terms, the seller assigns or grants to the buyer the rights expressly identified here in seller-owned included assets, including the right to:
- use, copy, modify, extend, maintain and create derivative works;
- redesign, rebrand and change the product name, appearance, features and pricing;
- commercially operate, distribute, host, sublicense or further sell the transferred seller-owned assets.

The parties must select and document whether the transaction is an assignment of ownership or a licence. Do not describe third-party software, fonts, images, APIs or services as exclusively owned by the seller.

## 4. Excluded assets and accounts

Unless separately agreed in writing, the following are excluded:
- Seller's personal GitHub, Vercel, Supabase, Paystack, email, banking and other provider accounts.
- Passwords, access tokens, API keys, service-role keys, webhook secrets, private keys and personal settlement details.
- Seller's personal devices, unrelated projects, personal data and unrelated intellectual property.
- Private member personal data, private messages, identity documents, payment card data and other personal or sensitive records.
- Any third-party service subscription or account that the provider does not permit to be transferred.

The buyer must create buyer-owned provider accounts and configure fresh credentials. Paystack integration code may be included, but the buyer must use their own merchant account, settlement arrangements, API keys and webhook configuration.

## 5. Product condition and disclosures

The buyer acknowledges that the project is being sold in its current condition, subject to the due-diligence materials and disclosures supplied before signing. The project is deployed but requires further production validation and development. Known categories include database/schema compatibility, staging and migration validation, payment lifecycle/reconciliation, admin functionality, user-facing dating/social journeys, privacy/security review and end-to-end device/browser testing.

The listed membership prices are configuration/pricing information, not proof of sales. No active-user, subscriber, recurring-revenue, profit or valuation claim is made unless separately evidenced and attached to this agreement.

The buyer is responsible for its own technical, legal, privacy, security, regulatory and commercial due diligence. Any warranty, indemnity, limitation of liability or support commitment must be specifically negotiated and reviewed by counsel; do not rely on this template to create or waive statutory rights.

## 6. Third-party rights and open work

- Third-party libraries, fonts, media, icons, services and APIs remain subject to their licences and provider terms.
- The third-party asset/licence register must be reviewed and completed; unresolved items must be disclosed and may be excluded or replaced.
- Only the agreed main-branch commit and explicitly listed assets are included. Open pull requests, draft branches, proposed migrations and unmerged/unreleased work are excluded unless listed separately.
- Seller does not promise that third-party accounts, subscriptions, APIs, domains or hosting arrangements will transfer.

## 7. Data protection and member accounts

The parties must agree in writing whether any member data is included. The default is **no private member data transfer**. Any proposed transfer of personal data requires a documented lawful basis, appropriate notices/consents where required, a data minimisation plan, secure transfer method, retention/deletion rules and allocation of legal responsibilities. Do not include private member data in a demo or source archive.

## 8. Payment and closing conditions

- The seller is not required to transfer repository ownership, project control or exclusive rights until the full purchase price is received as cleared funds.
- Both parties independently verify payment through the relevant financial institution/provider. Screenshots, pending transfers or emailed payment notices are not proof of cleared funds.
- Closing date: [date after cleared funds and agreed conditions]
- Transfer sequence: sign agreement; buyer completes due diligence; cleared funds confirmed; transfer agreed assets; buyer configures own services; perform agreed acceptance checks; revoke seller access after successful cutover.
- If payment is by escrow, use a reputable escrow provider and agree release conditions in writing.

## 9. Handover and support

- Handover package: [list exact files, repositories, documentation, schema/migrations and other deliverables]
- Delivery method: [secure method]
- Acceptance window and test criteria: [period and criteria]
- Included transition assistance: [hours / period / scope, or “none”]
- Additional support rate and terms: [if applicable]
- No ongoing support, uptime, feature delivery or maintenance is included unless expressly written here.

## 10. Signatures

Seller: ______________________________  Date: __________

Buyer: _______________________________  Date: __________

## Schedule A — Exact included assets

Complete this schedule before signing. Identify each repository, branch, commit SHA, design file, domain, documentation item, database/schema deliverable and any other asset. For each item, state whether ownership is assigned or a licence is granted and identify any third-party restrictions.

## Schedule B — Excluded assets and known limitations

List excluded accounts, personal information, secrets, third-party services, unverified rights, incomplete features and known technical issues. Attach the current buyer README, sale handover checklist and completed third-party asset/licence register.
