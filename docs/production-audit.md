# Production audit · 15 December 2026

This is the latest checkpoint for both codex/production-1-0-0 branches. Continue from [the release checklist](release-1.0.0.md) after reviewing this page. No live release or migration took place during this audit.

## Physical Android verification · 15 December

The original signed production candidate installed in profile 0 on a PHQ110 running Android 14. The verified production test host signed in and reached Home. The rebuilt 1.0.0+6 universal APK matched the certificate and passed signature and alignment verification. The same-version replacement installed successfully without uninstalling and restored the host session after a cold launch. This does not demonstrate an upgrade from the legacy package. Both builds opened Properties, Calendar, Reservations and More. The new build showed Share all 3 active homes. The unsent message contained three distinct canonical listing URLs. Each responded with HTTP 200, availability and main image metadata, without a calendar feed link. No guest request, message or production data edit was submitted.

Local file D:/ginata-followup-outputs/mobile-d/Ginata-1.0.0-audit-universal.apk. SHA-256 4FE56B96770F4A4BD51A35772FD7D584FC64BF68161FFAA5E26761554FE66D40. Build log audit-apk.log. Production-compatible flags remain off. Rebuild after schema and feature activation. This build previews individual links together. Single storefront and request approval remain tested locally only.

Supabase production readback showed 12 media objects, zero public tables without RLS, zero booking tables, zero Forms sync states and zero imported Forms responses. This does not verify policy correctness or integration delivery. Render and Supabase access worked but neither provided restore evidence. No release, migration or credential change.

## Live evidence

| Area | Observation | Required action |
| --- | --- | --- |
| Render | ginata-backend on xjijou/Ginata main at 1e77301. Root returned 200 in one 2.7 second sample. | Deploy reviewed backend first. A single request cannot establish reliability. Measure cold and warm authenticated reads and poller errors. |
| Supabase | ginata-production has none of seven optional booking tables. Eight checked staff, Forms and storage tables exist. ginata-media is private. | Obtain restore evidence before migration. Verify the storage objects separately. |
| Cloudflare | /deployment.json returned 3fe0f9d0. Only documentation changed to main 42c138a. The apex app returned 200 and /admin redirected to /app/?console=admin. The www hostname returned ENOTFOUND. | Attach www as a Pages custom domain, then check TLS and query-preserving redirect. Keep the apex and staging records. |
| Distribution | The download URL resolved to the 64,767,842 byte GitHub asset on v1.0.2. Candidate 1.0.0+6 uses ke.co.ginata.app instead of com.ginata.app.ginata_app. | Treat as a separate install. Keep the old package available until account and file recovery are verified. Rebuild and sign the final candidate. Confirm which exact GitHub asset the download button fetches. |
| Integrations | Production Render lists Gmail, Google, Supabase, Daraja, signup cutoff and public listing keys. Direct booking, storefront and booking mail switches were absent. | Key names alone cannot prove consent, working credentials or email delivery. Preserve existing Gmail and signup settings. Keep mail off until queued recipients are reviewed. |

## Remaining owner actions

1. Open [Supabase production backups](https://supabase.com/dashboard/project/nwzivgrkvqynhfivvrlq/database/backups). Confirm a usable restore point and record its timestamp. If unavailable, arrange an encrypted logical export and isolated restore check using protected database access. Keep the database, roles and media backup evidence separate. Never restore over production to test. Share only the timestamp and result, or a protected local path on D.
2. Confirm access to the Cloudflare zone and ginata-application Pages project. Add www.ginata.co.ke under Custom domains. This DNS issue does not block the apex app. Confirm preview access and production variables before publishing.
3. Use an authorized separate test inbox for an invited staff member. Complete interactive Google consent for a disposable Forms account. Verify receipt, signup and reset, assignment, checkout, revocation and booking decision messages. Never share passwords, codes or tokens in a ticket.
4. Securely back up the existing Android signing material and its recovery method. Test installation on physical hardware, Google callback routing with both apps installed, and sign-in before removing anything. Rotate previously disclosed credentials through their provider and validate delivery before release.

## Engineering work

- Use private PR 4 and public PR 15 as integration candidates. The open PR inventory included three backend and twelve public PRs. Do not merge all historic PRs sequentially. Review outstanding differences, especially admin billing, staff workflows, Forms and the download path.
- After the backup gate, verify the migration in isolation, RLS and role access, deploy backend with flags off, then enable the intended API features and test on a disposable workspace. Check the Pages worker runtime switches and Flutter compile-time switches together. Verify live listings, revocation, capacity, receipt status and mail. Restart and compare photo, invoice and receipt hashes. Keep the old downloads until acceptance.
- Still missing live proof for Google sign-in after domain changes, Forms import and deduplication, calendar sync from external feeds, staff handoff, admin permissions and billing, and sandbox payment callbacks. Reconcile [the wider product backlog](domain-calendar-status.md) separately, including reviews, automation, unit transfers, staff escalation and expense approvals.
- The latest change derives expired requests from pending records with elapsed deadlines. It adds read-only host history, shows the local deadline and returns the current outcome on a guest retry without duplicating the reservation or email events. No new schema change for this fix.

## Scope and test evidence

The inventory covered 203 tracked source and script files across 11 extensions, approximately 73,700 lines. Python parsing, JavaScript syntax, Dart analysis and targeted manual review have different coverage. The encoding scan flagged a deliberate test assertion. This was not an exhaustive manual review of every line. The uninterrupted rerun passed all 207 backend tests, including SQLite and disposable PostgreSQL coverage. See final-207.log. Local PostgreSQL stopped.

Backend 8ddd589 is mirrored in the web draft. The final booking module passed 30 tests across SQLite and PostgreSQL. Flutter passed 159 tests with both features enabled. Dart analysis was clean. Node passed 14 tests. Chromium passed seven simulated guest flows including expiry, decline and acceptance on retry. The release Flutter web build succeeded at D:/ginata-followup-outputs/mobile-d/audit-web2. The full Pages deployment and public Android release remain pending. Local PostgreSQL stopped.
