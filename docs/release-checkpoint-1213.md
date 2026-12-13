# Ginata release verification · 13 December 2026

Public fd6f145 and private 7d6d1ba have the same backend tree 10dba2585a9abd32684dacf9a50d84b4e5c3c8f3. Both are for review. No production writes.

## Local verification

| Check | Evidence |
|---|---|
| Backend | 186 passed with disposable PostgreSQL 17 and SQLite, including simultaneous approvals and holds. This run started before the last correction patch. The three registration audit tests passed separately with the patch, including stale correction rejection and old-link revocation. Warnings remain. |
| Flutter | 101 passed with DIRECT_BOOKING and STOREFRONT_SHARING enabled. Defaults had 100 passed and one skipped. Web release compilation succeeded using a local test API. Never distribute that build. |
| Worker and marketing | Eight Node tests passed. Local Chromium checked four marketing pages at 320, 390, 768 and 1280 with no horizontal overflow. Mocked guest flow passed at all four widths, including conflict recovery and retry with the same key. |
| Email | Simulated Brevo requests exercised HTML and plain text, retry after throttling and uncertain timeout handling. Inbox delivery remains unverified. |

## Production observations

| System | Read-only evidence | Release gate |
|---|---|---|
| Render ginata-backend | Main of xjijou/Ginata, automatic deployments on. Live 599407ed512c1f4bcaf0f6c29548eea2bbe769e6, dep-dcf7kkvf3r2c7380987g. | Connected service metadata did not expose environment values. Verify EMAIL_PROVIDER=gmail, BOOKING_EMAIL_PROVIDER=brevo, BREVO_API_KEY and BREVO_FROM_EMAIL server-side. Keep BOOKING_MAIL_ENABLED and DIRECT_BOOKING_ENABLED off during rollout. |
| Supabase | Only ginata-production was visible. Migration 20261213104701 ginata_staff_workspace_and_generated_unit recorded. Read-only catalog query found zero of the seven booking tables. | No production migration applied. Rehearse backend/migrations/20261213_booking_calendar_storefront.sql on a compatible staging baseline. Verify restore point, repeatability, foreign keys, RLS and grants. Preserve legacy capacities. |
| Cloudflare | [Revision marker](https://ginata-application.pages.dev/deployment.json) returned 2e3b9b5905abbab43ad15d145e7b9bbc3b7c2d49. The website, /app/, /privacy, /account-deletion and /download responded. /admin redirected to /app/?console=admin. | Wrangler lacked authenticated non-interactive access. Check GINATA_API_ORIGIN and DIRECT_BOOKING at build and Worker runtime, plus STOREFRONT_SHARING on both and Render. Confirm authenticated admin access separately. |
| Brevo | Active Gmail sender, no domains in the connected domain listing. No production booking queue table to inspect. | Confirm a controlled sender domain, DKIM/DMARC, transactional permission, quota and staging secrets. Review pending jobs again before enabling delivery. |
| Android | Public download matched SHA-256 0743b670e91649b0bedbb7830f5864d9882f994f0e3f441ed484fab9bdb368e6. Earlier private 1.0.4 predates this combined release. | Preserve both signing histories. Verify separate upgrade paths and build numbers for public 1.0.2 and device 1.0.3. Never distribute staging builds. |

## Changes for review

- Owner inbox uses descending creation time and ID, a tenant-scoped cursor and 20 visible requests per page. Past decisions remain after the request deadline. History cards have no decision actions. Mail events expose kind, attempt count and status. Provider acceptance does not establish delivery.
- HTML and plain-text booking messages use the existing HTTPS adapters. Gmail account mail and invitations remain unchanged. Never replay uncertain events without reconciling provider logs.
- Public guest submission receipts return only ID, form state and the ETA and flight number just submitted. Registration pages and successful submissions carry no-store and noindex. Cached listing responses also carry noindex and no-referrer.
- Public bookings use distinct guest records even if contact details match. Manual bookings reuse exact contact and name matches only. A guest correction requires the current guest ID. It creates an isolated guest, revokes prior links and issues a fresh link for a confirmed stay. Share it again manually. Submitted forms, invoices, payments, stale edits and later stay states block this operation. Release the backend before clients.
- Marketing canonical URLs, social metadata, robots and sitemap cover four public pages. Verify content types after promotion.

## Outstanding acceptance and implementation

1. Provide isolated API, PostgreSQL and Pages staging with separate secrets and controlled inboxes. Recheck signup, reset, staff acceptance, live Gmail and Brevo delivery and failures. Create a synthetic listing and revocable storefront there. Keep private form tokens out of reports.
2. Finish host-controlled check-in delivery, reminder cancellation, receipts on verified payment, balances, arrival and checkout messages, staff and subscription schedules, delivery and bounce webhooks, suppression and one moderated review per stay. Exercise restart recovery, expired sessions, failed payments and rate limits.
3. Finish unit-specific holds and cross-property transfers with inventory locks, pricing and financial safeguards. Recheck live iCal and optional Google Forms in isolation. Validate brand imagery, galleries, storefront date and guest filters and individual link rotation.
4. Run the full Basic, Pro, Premium, Super Admin, manager, cleaner, viewer, guest and unrelated organization matrix. Repeat staff invite, revocation, task lifecycle, financial exports, billing transitions and audit checks in browsers. Check onboarding, themes, assistive technology, actual Android ARM devices and iPhone Safari. Earlier emulator evidence covers an older build.
5. After staging passes obtain release approval. Verify recovery, apply only approved missing additions, deploy the private backend and smoke test authentication and bookings, then release matching Pages and Worker. Pilot features and enable reconciled mail. Test controlled production accounts before signing and publishing Android artifacts.

## Rollback

Stop new intake, pause storefront access and booking mail, preserve owner decisions and reconcile uncertain jobs. Restore Pages 2e3b9b5 and Render 599407e if compatible with current data. Retain additive tables and existing reservations. Never blindly replay jobs or replace signing keys.
