# Ginata launch-day handoff

**16 December 2026 · Nairobi · Release candidate**

The owner has accepted Ginata Admin. The live guest request, owner approval, Google admin login and staff communication paths passed. **A controlled launch on [ginata.co.ke](https://ginata.co.ke/) is reasonable once the first checklist is signed off.** Keep unverified features out of launch claims. This is a handoff, not a release approval.

## 1. Before inviting the first hosts

Check off each item with a name, time and result. Use the designated test workspace. Keep credentials, codes, private share links and customer records out of the issue tracker.

- [ ] **Release lead · Confirm the live versions.** Compare [web revision](https://ginata.co.ke/deployment.json) and [API health](https://ginata-backend.onrender.com/) with the release record below. Open the site, host app, Admin and one shared property on mobile data after Render has been idle. Record first-load time, any 5xx responses and recovery. Check Render logs and database health.
- [ ] **Owner · Decide what guests will be promised.** Gmail handles account mail and invites. Separate booking emails are off. Until tested, tell guests to save the request reference and have the host communicate approval or decline directly. A request alone does not reserve dates. Assign someone to monitor the booking inbox.
- [ ] **Engineering + owner · Check host Android build 7 on hardware.** The website file and signature passed. The app installed this session was **Admin**. Check the host install or upgrade without removing old profiles, sign in, switch away and return, and verify a saved edit appears on web. Test the Google return with both apps installed. Old preview builds may have a different package or signing key. Do not uninstall a user's existing copy to solve a conflict.
- [ ] **Host QA · Make one disposable property.** Create, edit and reopen it. Check guest limit, bedrooms, rate, fees, photos and cover image. Test the individual link, a selected group and all active properties. Test sold-out dates, over-capacity, simultaneous requests, decline, cancellation, revoked links and dates reopening. The approval and duplicate approval paths already passed live.
- [ ] **Host QA · Check durable files on the current build.** Upload and remove a profile photo. Edit business name, logo and document template. Open an invoice, receipt and finance export on a small phone. Check totals and logo aspect ratio. Compare a saved property photo and both PDFs after a planned restart or deployment. Older restart checks passed. Confirm private files still reject unauthenticated access.
- [ ] **Operations · Recovery and signing.** Confirm a current Supabase recovery point and a separate private media backup. The previously restored SQL snapshot predates the latest tables. Record backup time and recovery owner. Verify the Android signing key has a protected, recoverable copy outside the development PC. Never replace the original key for an update.
- [ ] **Support · Publish only working links.** Use the apex domain in ads, QR codes, support material and email. The www hostname failed DNS resolution during this check. If public materials use www, configure that custom domain in Cloudflare Pages, verify TLS and redirect to the apex with path and query intact. Recheck [privacy](https://ginata.co.ke/privacy), [account deletion](https://ginata.co.ke/account-deletion) and [download](https://ginata.co.ke/download.html). Confirm a monitored support inbox, a launch owner and a rollback contact.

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
| Android admin | 1.0.1 build 2 · ke.co.ginata.admin · [Android build guide](../admin-app/android/README.md) |
| Operations | [Deployment evidence and SHA-256 values](production-rollout.md) · [Admin guide](../admin-app/live/README.md) · [Master handoff](handoff.md) |

If a payment is duplicated, another host's records appear, the same unit is double-booked or sign-in fails broadly, pause the affected feature and new invitations. Preserve timestamps and redacted request IDs. Review Render logs, Supabase health and Cloudflare deployments. Restore the last verified compatible build if needed. Do not drop tables, restore an old database over new bookings, rotate signing keys or change mail providers as a routine rollback. Recheck login, one guest quote, host access and staff isolation before reopening.

For later work, review [the product roadmap](ginata-product-roadmap.md). Guest reviews, extra automation, expense approvals, staff escalation and native push belong to a later release unless explicitly added to launch scope. Keep development files on D. Do not merge historical draft PRs wholesale.
