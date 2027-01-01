# AmoraConnect — Connect • Date • Belong

AmoraConnect is a dating and social-connection web application with an installable Progressive Web App (PWA) foundation. It is intended for adults, with an initial focus on Kenya and potential international expansion.

## Live website

https://amoraconnect.vercel.app/

## Repository overview

This repository contains the current application source and supporting project materials, including:

- `index.html` — application markup and page structure
- `app.js` — client-side application logic and integrations
- `styles.css` and feature-specific CSS files — application styling
- `manifest.webmanifest` — PWA metadata
- `service-worker.js` — service-worker and caching behaviour
- `supabase/` — selected database, payment and production-readiness documentation
- `tests/` — automated PWA contract and service-worker checks
- `.github/workflows/` — repository automation workflows
- AmoraConnect logo, icon and other visual assets

## Technology and integrations

The codebase uses JavaScript and browser technologies. Supabase is used for backend and authentication/data services, with PostgreSQL as its database platform. The project is hosted on Vercel and includes Paystack payment integration code for membership-related payments.

Third-party accounts, credentials, infrastructure and payment-provider arrangements are not automatically included in a source-code transfer. They must be transferred or recreated through the providers' supported processes.

## Membership model

The configured membership structure is:

| Tier | Listed price |
| --- | ---: |
| Free | KSh 0 |
| Plus | KSh 299 |
| VIP | KSh 499 |
| Premium | KSh 799 |

These are the project's listed prices, not evidence of subscriber numbers or realised revenue.

## Current project status

The website is deployed and the repository contains substantial application code and project assets. However, the project should be treated as a development-stage product requiring further production validation and completion.

Outstanding work includes production database/schema validation, payment lifecycle and owner reconciliation checks, and validation/completion of some user-facing and administrative functionality. The presence of integration code or documentation does not by itself prove that every feature is fully operational in production.

No independently verified active-user, installation, recurring-revenue or profitability figures are claimed in this repository.

## Source-of-truth and pending work

For acquisition review, treat the `main` branch and the live deployment as the current delivered baseline. Open pull requests, draft branches, proposed migrations and candidate fixes are not included in the live product unless they are merged and deployed. The buyer should review each outstanding change separately and decide whether to adopt it.

The inspected main branch has no root-level `LICENSE` file. The sale agreement must therefore expressly state the rights being assigned or licensed in seller-owned code and assets; do not assume that the repository's public visibility grants a buyer or the public any particular reuse rights. Third-party materials remain subject to their own licences. See `SALE_HANDOVER_CHECKLIST.md`, `THIRD_PARTY_ASSET_AND_LICENCE_REGISTER.md`, and `SALE_AGREEMENT_TERM_SHEET_TEMPLATE.md` before closing.

## Development and local preview

This is a browser-based web application. For a local preview, serve the repository root with a local static web server and open `index.html` through that server. Some backend-connected features require valid project configuration and appropriate Supabase policies/functions.

Before making changes intended for production, review the relevant documentation and test in a non-production environment. Do not run unreviewed database migrations or live payment tests against production.

## Security

- Never commit Supabase service-role keys, Paystack secret keys, passwords, access tokens or private credentials.
- Public browser configuration must not be confused with privileged server-side secrets.
- Keep production secrets in the relevant provider's protected environment-variable or secret-management facility.
- Do not include private member records or personal data in public repository files or buyer demonstrations.

## Buyer modification and commercial-use rights

The intended sale can grant the buyer the right to modify, extend, redesign, rebrand and commercially operate the transferred AmoraConnect project and assets. The final purchase agreement should expressly define the rights being transferred, and those rights apply only to materials the seller owns or is legally entitled to transfer. Third-party libraries, fonts, images, services and other licensed materials remain subject to their respective licence terms.

The buyer may choose their own product direction, branding, features, pricing, hosting and backend after acquisition. Any migration or replacement of third-party services is the buyer's responsibility unless a separate written support arrangement is agreed.

## Payment-provider handover

Paystack integration code is included in the project, but the seller's Paystack merchant account, login, settlement bank details and private credentials are excluded from the sale. The buyer must use their own Paystack merchant account and configure their own credentials and webhook settings before accepting payments.

The seller has reported removing the existing Paystack secret from the Supabase function configuration, but that removal has not been independently verified. Treat the current payment setup as requiring buyer-side configuration and testing; do not assume live payments are currently enabled.

## Acquisition and handover

A buyer should perform technical, ownership and licence due diligence before acquisition. Transferable source code, brand assets and documentation can be handed over subject to verification of ownership and third-party licences. Hosting, backend and payment services may require a new owner account, provider-approved transfer or migration.

Private member data and personal account credentials are not part of a standard source-code handover. The final handover should use secure provider-supported ownership transfers or fresh buyer-owned accounts, with credentials shared only through secure channels where strictly necessary.
