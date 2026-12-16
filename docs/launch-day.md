# Ginata launch-day handoff

**16 December 2026 · Nairobi · Release candidate**

The owner has accepted Ginata Admin. The live guest request, owner approval, Google admin login and staff communication paths passed. **A controlled launch on [ginata.co.ke](https://ginata.co.ke/) is reasonable once the first checklist is signed off.** Keep unverified features out of launch claims. This is a handoff, not a release approval.

## 1. Before inviting the first hosts

Check off each item with a name, time and result. Use the designated test workspace. Keep credentials, codes, private share links and customer records out of the issue tracker.

- [ ] **Release lead · Confirm the live versions.** Compare [web revision](https://ginata.co.ke/deployment.json) and [API health](https://ginata-backend.onrender.com/) with the release record below. Open the site, host app, Admin and one shared property on mobile data after Render has been idle. Record first-load time, any 5xx responses and recovery. Check Render logs and database health.
- [ ] **Owner · Decide what guests will be promised.** Gmail handles account mail and invites. Separate booking emails are off. Until tested, tell guests to save the request reference and have the host communicate approval or decline directly. A request alone does not reserve dates. Assign someone to monitor the booking inbox.
- [x] **Engineering · In-place host upgrades on PHQ110.** On 16 December the signed public APK upgraded build 6 to 7. Test build 8 upgraded 7 and retained the authorized Premium session. Both host and Admin remained installed.
- [x] **Engineering · Build 9 on PHQ110.** Android upgraded in place, the installed digest matched, the host session remained signed in and both document previews showed the saved logo. Host and Admin return links resolved to their respective apps.
- [x] **Engineering · Invoice Studio on build 10.** The signed candidate upgraded PHQ110 in place. Both previews displayed the workspace logo. A Modern invoice and a Classic receipt opened using the current live export service. Reviewed the proposed generator separately using six sample PDFs.
- [ ] **Release lead · Publish the document changes in order.** Review [Render #5](https://github.com/xjijou/Ginata/pull/5) first. After rollout, verify the logo, layout, totals and appearance in a controlled inbox. Then release [app #17](https://github.com/ginataapp-debug/Ginata.application/pull/17) and the matching signed download. See [the rollout record](production-rollout.md) for evidence.
- [ ] **Engineering + owner · Final Android acceptance.** Test a new Google sign-in on each app with both installed. Verify a saved edit across Android and web, then publish the approved APK, version and hash together. Keep the signing key and avoid downgrading devices.
- [ ] **Host QA · Make one disposable property.** Create, edit and reopen it. Check guest limit, bedrooms, rate, fees, photos and cover image. Test the individual link, a selected group and all active properties. Test sold-out dates, over-capacity, simultaneous requests, decline, cancellation, revoked links and dates reopening. The approval and duplicate approval paths already passed live.
- [x] **Host QA · Premium logo on build 8.** The phone displayed the existing workspace logo in both document previews. The live invoice and receipt PDFs contained the correct image. Replacement and removal passed in isolation. To change it, use More → Money & documents → Invoice Studio → Business logo → Upload logo, then export a new copy.
- [ ] **Host QA · Durable files.** Recheck private downloads and business details with disposable live data after review. The isolated profile upload, reload and removal passed. Reconcile the eleven legacy references against private backups. Capture fresh property image and PDF hashes around the next planned deployment.
- [x] **Operations · Restore exercise.** Verified an encrypted 16 December application snapshot in isolated PostgreSQL, including the current tables. See the rollout record for scope.
- [ ] **Operations · Recovery and signing.** Confirm managed Supabase recovery, a separate private media backup, a recovery owner and protected recoverable copies of the database decryption and Android signing keys outside the development PC. Keep the original signing key for updates.
- [ ] **Support · Publish only working links.** Apex privacy, account deletion, download, app and Admin links passed. Use the apex domain until www resolves and redirects correctly. Confirm the support inbox, launch owner and rollback contact.

## 2. Before enabling or advertising these features

| Area | Owner and remaining acceptance check | Safe position until passed |
| --- | --- | --- |
| Booking email | Engineering should review queued events including three from the cancelled QA stay. Confirm stale ones are skipped, select the intended sender and test receipt of pending, approval and decline at controlled addresses. Check retries and duplicate suppression. | Keep booking mail off. Preserve Gmail account email. |
| Android alerts | Owner should enable Browser alerts in Chrome on the phone, allow notifications, close all Ginata tabs without signing out, lock the phone and trigger an owner inbox event. Confirm display, privacy, tap-to-inbox and opt-out. | Desktop Web Push passed. The APKs do not implement native push. |
| Google Forms | A host must connect the Google account owning a disposable form, approve the requested permissions, paste the edit link in Guest Check-ins, submit one matching response, sync twice and confirm one match. Check an unmatched response and disconnect. | Optional. Keep the built-in guest form available. Property sharing handles booking, Forms handles check-in details. |
| Staff turnover | Host and staff should use a disposable reservation to verify checkout creates one correctly assigned cleaning task. Complete its checklist, check the room becomes ready and verify changes after rescheduling and cancellation. | Live manual duties and messages passed. Automated turnover passed isolated tests. |
| iCal | Host should test an actual private external calendar in both directions, including timezone boundaries, changed and cancelled blocks and a second sync without duplicates. Protect feed tokens. | Staging imports and exports passed. Avoid a promise of instant channel sync. |
| Paid plans and M-Pesa | Billing lead should verify trial expiry, Free/Pro/Premium access, upgrades, downgrades, cancellation, renewal, reactivation and sandbox callbacks, including duplicate, failed and late payments. Reconcile balances, expenses, refunds, invoices, receipts, admin totals and exports. | Hold paid promotion or live charging until approved. Do not run real charges for QA. |
| Account recovery | Test a new signup, expired or reused code, reset message and new-password login with an authorized disposable inbox. Check old sessions fail and existing hosts remain eligible. | Admin Google sign-in passed. Do not reset the owner's password as a test. |
| Admin device | Verify CSV save via the Android system picker, idle timeout, explicit logout, back navigation and the offline retry screen. Consider stronger MFA for privileged actions. | Keep Admin distribution separate from the public host download. |
| Accessibility and distribution | QA should cover Safari on iPhone, a tablet, small Android screens, large text, keyboard, safe areas, themes and reduced motion. Review Play Data Safety and store requirements if using Google Play. | Direct APK distribution is the verified path. No Play Store rollout was verified. |

## 3. What passed

- **Admin** · The PHQ110 received the separately signed 1.0.1 update. The actual phone showed the new Google and reset buttons, then Overview and Hosts. Render confirmed Google exchange, admin session, organization list, dashboard, revenue and audit requests. A regular host and staff member were denied admin access.
- **Guest booking** · A shared test property produced a real quote and request. Host approval and a repeated approval created one reservation. Guest details saved successfully. Cancellation freed the test dates. No payment was collected. The new backend skips delayed confirmations for cancelled reservations.
- **Staff** · A real invitation arrived in the controlled Gmail inbox. The invited user saw only the assigned property. Staff reported a task, the host assigned it, both exchanged messages, and staff completed it. Deactivation revoked the session and removed the temporary assignment. Keep the test history for audit.
- **Alerts** · Chrome received a notification through the live gateway with all Ginata tabs closed. The test subscription was removed and the account signed out. This does not confirm delivery on a locked Android phone.
- **Download** · The actual public host APK matched the expected size, SHA-256 digest and package. Archive integrity and the three included Flutter architectures were verified. The Admin APK certificate matched the host certificate.
- **Regression** · 89 focused backend checks, a separate 42-case booking and mail rerun, 18 Node checks, eleven guest browser scenarios and the release web build passed. These suites overlap. The published callback and Admin pages passed the external-script check after the 8299afb header fix. The isolated admin browser test covers ten sections and 13 widths.

## 4. Release record and recovery

| Component | Reference |
| --- | --- |
| Production backend | [xjijou/Ginata main · 31cc563](https://github.com/xjijou/Ginata/commit/31cc563c65b34c0a5e407aeedd0dbfc0d3a075c0) on Render ginata-backend |
| Web and admin | [Ginata.application main](https://github.com/ginataapp-debug/Ginata.application/tree/main). Google sign-in landed in 5f3e5b4, matching backend in 82e4047 and callback headers in 8299afb. Documentation commits may be newer. |
| Production database | Supabase ginata-production. The booking and push migrations have already run. Do not replay them. Keep storage private. |
| Android host | [1.0.0 build 7](https://ginata.co.ke/download.html) · ke.co.ginata.app · 65,746,782 bytes |
| Host test candidate | [1.0.0 build 10](https://github.com/ginataapp-debug/Ginata.application/pull/17) · signed and installed on PHQ110 · public download remains build 7 |
| Android admin | 1.0.1 build 2 · ke.co.ginata.admin · [Android build guide](../admin-app/android/README.md) |
| Operations | [Deployment evidence and SHA-256 values](production-rollout.md) · [Admin guide](../admin-app/live/README.md) · [Master handoff](handoff.md) |

If a payment is duplicated, another host's records appear, the same unit is double-booked or sign-in fails broadly, pause the affected feature and new invitations. Preserve timestamps and redacted request IDs. Review Render logs, Supabase health and Cloudflare deployments. Restore the last verified compatible build if needed. Do not drop tables, restore an old database over new bookings, rotate signing keys or change mail providers as a routine rollback. Recheck login, one guest quote, host access and staff isolation before reopening.

For later work, review [the product roadmap](ginata-product-roadmap.md). Guest reviews, extra automation, expense approvals, staff escalation and native push belong to a later release unless explicitly added to launch scope. Keep development files on D. Do not merge historical draft PRs wholesale.
