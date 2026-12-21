# Ginata launch-day handoff

## 21 December 2026 | Release 1.0.0 build 25

**Keep the existing service open and hold wider onboarding.** The eight launch checks still need owner or live acceptance steps. Preserve customer records, use disposable accounts for write tests and keep M-Pesa collection off.

### Released and tested

- [Backend PR 10](https://github.com/xjijou/Ginata/pull/10) merged into xjijou/Ginata main. Render ginata-backend deployed ff2efeb. Production now checks persistent database and storage settings and guards against leaving a shared workspace without an eligible owner. No configuration edits or new migrations. Manual support handles shared workspace closure.
- The default backend run passed 290 tests. All 24 PostgreSQL cases skipped there passed separately. An isolated PostgreSQL run exercised property creation and editing, a booking, finances and simultaneous owner departures. One owner remained. Targeted cases confirmed a refused departure preserves task photos and a safe departure retains worker history. The existing web guard passed 212 Flutter checks with storefront sharing enabled.
- Production root reported the merged revision. Five restricted routes returned 401 without authentication. The database-backed plans endpoint returned successfully. A signed-in test emulator retained its session and opened property photos, Calendar, Reservations and Finances. The post-deployment comparison found no changes in the monitored host status, entitlement, session or property and booking counts.
- The [signed Android build 25](https://github.com/ginataapp-debug/Ginata.application/releases/tag/android-v1.0.0-build.25) came from 311de1c. Access checks continue in the full-screen task photo viewer. The public APK matched the local checksum, upgraded build 24 on Android 13 and retained the test session after a process restart. Signed AAB verified locally. No Play submission.
- Web commit 26748a3 updates the [download page](https://ginata.co.ke/download). All five theme checks passed. Both live download routes now point to the verified file. The host and admin sign-in screens passed browser checks in portrait, landscape and desktop sizes.
- The 21 December encrypted public-table snapshot restored successfully and row comparisons passed. Private file bodies, provider accounts, secrets and database grants require separate recovery. Never use a rehearsal schema directly for production recovery.

### Remaining acceptance work

1. Run the owner's deferred private file backup in the protected recovery environment. Recount storage before starting.
2. Open and verify the encrypted archive, rehearse a separate private restore and compare file hashes and permissions.
3. Complete fresh Google sign-in on web and Android and confirm the original workspace.
4. Confirm the real administrator can open Hosts and Payments. Sign out and check Back and Reload.
5. Repeat worker revocation, replacement and owner history checks on physical devices, with a task photo open.
6. Verify external identity deletion and file cleanup retries on disposable data. Preserve the shared-workspace support process until confirmed.
7. Check a signed-in database request after natural idle and a complete test-property write cycle. Do not force downtime on the production service.
8. Privately confirm rotation of any exposed or reused credentials, then check test-account verification and reset delivery. Keep Gmail for account mail and Brevo for bookings.

For rollback, retain the previous API and web revisions for comparison. Avoid reintroducing unsafe owner deletion. Prefer a forward correction. An Android rollback requires a new, higher version code signed by the existing key.

## 20 December 2026 | 16:00 EAT launch checks

- API 0dbc3c4 unchanged. Host and admin web pages opened. The web font fix in 4aaad15 passed on production with the external font server blocked. Test the current revision in a fresh browser after the staff change.
- The isolated staff test used an accepted invitation, Premium workspace and two homes. The worker received one turnover and only the assigned home. Revocation blocked the active browser session, messages and photo. The owner retained the messages and byte-identical image. The Android emulator installed host build 23 and Admin 1.0.1. Full staff workflow evidence is from a local browser and isolated backend. No customer account was changed.
- A denied background request could leave stale assignment labels in memory. The new board clears cached data on 401 or 403 and keeps it for transient failures. All 209 Flutter checks and targeted analysis passed. 101 backend permission, tenant and platform checks passed. An additional admin console test used an isolated identity provider. Android 23 predates this board change.
- Verified the 18 December encrypted database snapshot by restoring 53 tables and 876 rows locally. Checked 167 constraints and 54 indexes. Removed the temporary database. This snapshot predates subsequent activity. Private storage recovery still needs the owner. All 32 remote document references matched. Reconcile 11 legacy documents, 15 old property covers across four workspaces, two logos and one avatar. Do not automatically reassign any unlinked photos.
- The owner admin is verified and linked. Fresh Android Google sign-in reached the provider. Complete the owner login and check Hosts and Payments privately. Verify the storage backup before broad onboarding. Recheck Google Forms and iCal with owned test accounts. Keep M-Pesa off. Do not use any unverified release as a public download.


## 20 December 2026 | Production build 23 and the 16:00 Nairobi launch decision

The API guard is live. This supersedes the local-only build 23 note. Render deployed xjijou/Ginata main 18c0567. Cloudflare served ginataapp-debug/Ginata.application main acc20ad. The download update follows in this commit.

- Booking creation and date or unit changes reject unavailable inventory. Historical guest-count edits remain possible. The complete API run passed 263 tests plus all 24 isolated PostgreSQL cases. No database migration, manual record edits, new payment processing or email provider changes.
- 207 earlier Flutter checks, 19 web tests, marketing metadata and all five marketing themes passed. Chrome opened the production host app and admin login at 360 × 780, 780 × 360 and 1280 × 720. Anonymous requests to properties, reservations, expenses, team operations and admin session returned 401. One initial API call timed out after 25 seconds. Repeat warm checks succeeded. Recheck cold launch before admitting hosts.
- [Universal Android 23](https://github.com/ginataapp-debug/Ginata.application/releases/tag/android-v1.0.0-build.23) retained the signed-in test host on Android 13. One of two homes was available. Only active homes appeared in the picker. No reservation was submitted. APK SHA-256 ea5e0d392ad4a43131543a4d3dbe857f91675f32339e75014382093b7cfce6e2. Google Play upload and device delivery remain unverified. Use version code 24 or higher next.
- Production RLS covers all 53 public tables with zero direct anonymous or authenticated CRUD grants. Storage contains 47 private objects totalling 13,643,296 bytes. Six simulated recovery tests passed. Production media recovery is unverified.

**Hold public onboarding until the following checks pass.** Run the private media vault with the owner at the recovery laptop. Confirm a private restore and reconcile 11 older documents and six images. Check a fresh Google login, verified admin Hosts and Payments, a signed-in worker after revocation, owner access to history and private photos, and owned iCal and Google Forms integrations. Keep M-Pesa disabled. Restrict testing to disposable workspaces. No public launch is scheduled.


## 18 December 2026 · Build 19 and first-host pilot

- Release source 1a65aed. [Signed APK](https://github.com/ginataapp-debug/Ginata.application/releases/tag/android-v1.0.0-build.19) SHA-256 `db41fdea5cc55ab6966a360ee9b874387953e41d42a474c667c7543cd0b979a7`. Verified public download and Android update from build 17 through 18 to 19 on PHQ110. The app retained its host session. Selected Lagoon House in Settings, checked Home in both orientations, restored portrait lock.
- The homepage no longer advertises the notification gallery. Five keyboard-accessible theme choices share a preference with Flutter web on the same origin. Native preferences remain local. Lagoon House uses current workspace figures, DM Sans, an aqua gradient and responsive cards. The Home gradient extends behind the toolbar and the marketing header fades into the page.
- Flutter analysis passed. 196 tests passed. Local marketing checks covered five themes including 648×679. Browser dashboard used fixture data at widths 320, 390, 648, 844 and 1280.
- Signed-in Android Admin Overview, Hosts and Payments loaded live, read only. Protected endpoints returned 401 when signed out. Admin Google handoff, recovery, suspension and exports were tested with fixtures. No production account, billing or database edits.
- See [first-host pilot](first-hosts.md) for outreach and the launch gates. Recheck new signup and recovery, guest mail, invite acceptance and media recovery before increasing volume. Verify a real payment and plan activation before advertising paid onboarding. No automatic payment rollout.

## 18 December 2026 · Build 17

- Release source fb35d8b. [Android universal APK](https://github.com/ginataapp-debug/Ginata.application/releases/tag/android-v1.0.0-build.17) matches build 16's signer. Public download checked against SHA-256 `b5785caffe5ba346473cef3725b6890c7aa806fc9b45de3a4f96f75474b1c244`.
- [Notification clouds](https://ginata.co.ke/app/?preview=clouds) offers 10 selectable animations. Settings stores the selection per device. Forest Mist is the default. The gallery uses sample data.
- Quick start follows navigation targets and retains progress across rotation. Short landscape uses a floating panel. Messages adjusts for keyboard space. Marketing updates cover theme contrast, landscape menu scrolling, preview states and the gallery link.
- Verified with Dart analysis, 195 Flutter tests, release web build, Chromium gallery selection and persistence, a fixture-based host guide walkthrough and four marketing themes at eleven widths. Run `python scripts/test_marketing.py` with Playwright and Chromium installed to check contrast and interactions.
- Installed over build 16 on PHQ110 with ADB. Confirmed checksum, signed-in launch, portfolio, changes to three palette presets, and both sample document views without saving account changes. Native sign-in and background alerts still need separate checks.
- Home uses a dark banner for every theme. Document colours show live invoice and receipt samples, a selection marker and a warning for pale ink. Verify live /deployment.json and the download button after Pages finishes.
- Backend 39d8f55 was tested in the combined local checkout. 239 SQLite suite tests passed, with 24 skips covered by 24 passing isolated PostgreSQL cases. Review dependency deprecations.  Prior backend and backup follow-ups remain separate. No database or backend changes in this release.

## 17 December 2026 · Build 16 and remote work

- Release source b1d877d. Eclipse Noir theme names now use active card contrast. The connected PHQ110 retained the session and appearance across the in-place update. Verified the corrected labels on device. All 191 Flutter tests passed, including all 16 theme label combinations. Dart analysis clean.
- Universal Android 1.0.0+16 SHA-256 632eabba6e263f2d783940a769c74a9ffd4a14c59a8cc2029f8e26c9bf530206. Signing certificate matches 15. GitHub download, local and installed APK hashes match. Low memory Windows builds succeeded with one Gradle worker, 1 GB heap, serial GC and two active processors.
- Website revision bfd0caf for the prior release passed deployed admin return checks at five widths with a synthetic intent. The browser page now uses a vertical card and an accessible Open Ginata Admin action.
- See [Cloud and mobile setup](codex-mobile.md). Bash syntax, separate checkout selection and rejection of a shared path passed. Cloud setup and its Linux dependency installs have not run. The owner must publish the hosted environment. The connected Android ChatGPT app reported workspace Remote disabled. Pairing requires workspace approval. Never transfer local release keys to the cloud environment.
- The production backup, cold-start and native sign-in limits listed below still apply. Leave M-Pesa deferred.

## 17 December 2026 · Build 15 launch checks

- Render ginata-backend main 39d8f55 deployed first. Three warm public responses with the matching revision took 0.766, 0.250 and 0.250 seconds from the test machine. Liveness runs without waiting for a synchronous worker. Failed transient database probes retry with backoff for booking and browser push. The earlier 30-second delay has no confirmed cause. Repeat real cold-start and authenticated timing checks.
- Owners can review former staff messages and private photos after deactivation or property unassignment. Review history is read only without a current assignment. Replacements see only their own messages. The completed list still returns up to 30 tasks. No migration or billing change. Twelve staff tests and 54 runtime and booking tests passed, including 24 isolated PostgreSQL cases.
- Source 8f1e94b adds assignment controls, priority, due dates and partial-save feedback. Eclipse Noir adds graphite surfaces, lighter type, shorter card radii and page transitions. Settings, Homes, dashboard, tasks, Messages, calendar and marketing pages have theme-specific adjustments. Dark status text found in the browser review was corrected. 190 Flutter tests passed. Static analysis clean. Site layout passed all four themes at 11 widths on four pages.
- Android Admin Google sign-in reached the live overview. Host Chrome returned to the signed-in Homes screen from Google. Native host APK already had a session. The admin Google return page previously inherited a horizontal search-result row and a conflicting link color. The new single-column card passed 320, 360, 390, 768 and 1366px synthetic Android intent checks. Repeat a fresh native Google login after deployment.
- Backup rehearsal of the 16 December snapshot recreated 53 tables, 740 rows, 167 constraints and 54 indexes in isolated PostgreSQL and rolled back. This excludes managed Auth, roles, RLS policies and private media. The local restricted media vault passed six synthetic tests including 104 mock objects. Live 42-file backup remains pending secure local setup and a separate passphrase. Recount storage before use.
- M-Pesa remains deferred. Only 26 of 36 synthetic role outputs completed this cycle before the model rate limit. Three engineering assignments completed. The marketing follow-up stopped before agent signoff, so the release lead ran the responsive layout checks.
- PHQ110 in-place upgrade from 14 to 15 retained the session. Confirmed the installed hash and matching signing certificate. Calendar View shrank from 118 × 66 to a visible 83 × 34 logical pixels with 48 height for touch. Tapping opened the inspector with Edit booking. Five host workflow tests passed with an extra size regression assertion.
- On this phone opened Team tasks > Completed work > QA13 gallery test > Review history. The previously deactivated worker's reply and private checkmark photo reopened from production, read-only label present, composer absent. No additional invitations or customer data changes.
- Universal Android 1.0.0+15, SHA-256 a21d445ed0868c0b29b9e7504d3c17fcf58a26f0b8211f78ad23dcaf6d3142e0.

## 17 December 2026 · Build 14

- Source efdfbef. Brighter guest templates, one-tap personalisation, task and property header, emerald sent bubbles and lighter replies. No change to authentication, message delivery or storage.
- 186 Flutter tests passed including new 320px light and dark checks. Static analysis clean. Web release compiled. Captured guest template and conversation previews in Chrome using synthetic messages.
- Android 1.0.0+14 signed with the build 13 certificate. Installed over 13 on PHQ110, session retained. Verified Templates, Team and both sides of a completed conversation. Verified the GitHub download against the installed APK and local signature. SHA-256 a9964e08d5f0b21f36d4da4f89eda4f9d21d631afdf8d30dfe673c1349616d6e.
- The API limits completed history to 30 tasks assigned to current staff. The earlier synthetic photo thread disappeared from this list after deactivation. Keep revocation intact. Decide on owner-only archival access and retention before widening availability. No new gallery upload on 14.
## 17 December 2026 · Physical Android and production checks

- Build 13 website deployed at 5856b0a. Verified Cloudflare revision on ginata.co.ke, mobile download button, sign-in controls, home, Admin, privacy and deletion page responses. Downloaded 65,374,046 bytes from GitHub and verified the published hash against the signed and installed APK.
- Upgraded the connected PHQ110 directly from build 11 to 13 in profile 0. Host session persisted. Host selected a synthetic 420 × 420 checkmark in the native picker. The invited worker retrieved the private image, decoded it, replied and completed the task. The host reopened the same image and completed history returned the task. Deactivation revoked the worker session with 401. Only a synthetic test photo was used.
- The live host subscription endpoint reported live_checkout false. Keep M-Pesa off until the merchant setup is ready. Web checkout unavailable notice confirmed visually using mocked plan data. Published build is unchanged by the later server time fix.
- Team review included 36 role outputs in 10 groups, plus mobile, backend and marketing engineering reviews. The synthetic advisory run is separate from a full simulation. Zep is not connected. Local notes and setup remain on D outside the repository.
- Still open for wider distribution: fresh Google sign-in with the host and admin apps on the same phone, coverage beyond the PHQ110, cold start measurement, recovery of any failed storage cleanup and independent media backup verification. Preserve existing sessions during further tests.
- Render ginata-backend main 2de2637 is live. Ten staff checks passed. Verified the same conversation displayed 00:11 Nairobi time instead of 21:11 after the server timestamp fix. The host reopened the private photo after restart.


## Build 13 · Launch review, 16 December 2026

- API main 8b92dc0 on Render ginata-backend, deployment dep-dchfik8m7kps73au83kg. Live health confirmed. Batch booking schema reflection, post-commit private photo cleanup and production checkout readiness flag. No new schema change. Failed storage deletes require reconciliation. No charges enabled.
- Web and Android source 4cd9e53. Bounded staff photo reads and revoked access clears the chat. Marketing and web plan screens reflect unavailable M-Pesa checkout. Keep Gmail for accounts and invoices, Brevo for bookings.
- Signed [Android 1.0.0 build 13](https://github.com/ginataapp-debug/Ginata.application/releases/tag/android-v1.0.0-build.13). Same signing certificate as build 12. SHA256 7d85fbea310f91ac3c57b6c092202860a7391cec99453c8186d0eb616c0b4aba.
- 184 Flutter tests and clean Dart analysis. 99 backend passes and 24 skipped, followed by 49 passes for the booking suite with isolated PostgreSQL enabled, including the skipped cases. Web compiled. Chrome screenshot at 390px showed the unavailable checkout notice with synthetic plan data. The browser text assertion failed to locate the rendered text and the separate Chrome widget runner stalled. The marketing site passed layout checks at four widths.
- Remaining checks before wider promotion include physical Android upgrade from build 12, sign-in and gallery testing, another cold-start sample and storage retention checks. No device was attached during this review. Do not infer the cause of the earlier 30-second timeout from the two-second startup logs.
- Team review notes are local on D. No guest data was sent to the review model. The simulation workspace is independent of Ginata. A Zep key is still required for graph simulations. Do not put keys in either repository.


## Build 12 release · 16 December 2026

This entry supersedes earlier candidate notes. Production recovery exercise repeated locally (53 tables, 740 rows). Applied staff_task_photos on production Supabase. Render ginata-backend deployed xjijou/Ginata main 3bf4289 via dep-dchb25p42hec73chksq0 and health returned that revision. Live controlled invite arrived in Gmail. Verified assignment, both message directions, two private photo uploads and downloads, no anonymous access, completion history, deactivation and revoked session. Two synthetic test objects remain in private ginata-media. Keep Gmail for account and staff mail, Brevo for booking mail. Payments deferred.

[Signed Android 1.0.0 build 12](https://github.com/ginataapp-debug/Ginata.application/releases/tag/android-v1.0.0-build.12) at 5168521 is published. Public APK redownload verified, 65,374,046 bytes, SHA256 10be2fd210555f33c83f04976cb310cc9ab7b40db8a3afcaf00496669583b8f6. Signing certificate matches build 11. Local release web build passed. Cloudflare preview at f1038f2d passed. Check apex deployment.json after this main branch deployment. Physical phone disconnected and local emulator stalled, so verify an in-place Android upgrade, gallery picker and fresh Google login before broad distribution. Preserve the keystore and private backups. Roll forward with a higher version code if an APK correction is needed.

## 16 December · Staff photo review in development

[Build 11 PR](https://github.com/ginataapp-debug/Ginata.application/pull/21) at 5b47e00 is the last signed candidate. Verified Book plus View on an occupied day on PHQ110 and opened the booking inspector. Disposable guest registration passed and test dates were released. Worker account deactivated. The phone still uses the host session.

The separate codex/task-evidence branches add task photo confirmation, conversation bubbles, full screen zoom and recent completed work. These features are not in build 11. The browser worker used the public app first, then the local candidate with the live API. Photo tests used simulated storage. Seven backend tests and 183 Flutter tests passed. Analysis clean.

1. Review [API PR 9](https://github.com/xjijou/Ginata/pull/9) at 3bf4289. Back up before applying backend/migrations/20261216_task_photos.sql. Verify the private ginata-media bucket, service access and no anonymous read on task-evidence. Deploy backend first. Never use public property-images for evidence.
2. Check staff and owner uploads on a disposable assignment. Verify cancellation, oversize images, unrelated users, reassignment, private downloads after restart and completed history. Check retention of evidence after task deletion. The UI displays recent completed assignments for active staff. Photos are optional and do not mark a task done.
3. Merge the calendar PR before the stacked staff UI. Increment version code to 12 before packaging, rebuild web and sign with the existing key. Test on PHQ110 before publishing. Roll back clients first, then backend, leaving the additive column intact. No photo migration or deployment has run.

## 16 December 2026 · Build 11 candidate and live mail

Production backend 01fe410, Render dep-dchancec6qcc73c3gr5g. Booking delivery is enabled on Brevo. Gmail handles everything else. Four templates arrived in Gmail, then a live test booking delivered guest and host notices and the approval. One older guest approval is held in booking_mail_events to avoid a retroactive send. Five stale events were skipped. Disable BOOKING_MAIL_ENABLED to stop booking delivery. Earlier notes below are historical.

Test workspace restored to Premium with expiry unchanged. Staff invite in Gmail, browser worker, PHQ110 owner, one assigned test home, issue submission, assignment, two-way messages and completion verified. Worker denied five restricted paths. Disposable staff deactivated. Phone saw worker reply within 8 seconds on build 10, new booking notification within 10 seconds on build 11. Foreground polling is not guaranteed instant. Approved test via API, retried idempotently and submitted guest details.

Build 11 signed with existing certificate and installed in place on PHQ110, device SHA256 15dd029a2095094bd20df3e1322ea241a8ce1565160574da0bd0e2a446a850e4. D:/ginata-followup-outputs/mobile-d/Ginata-1.0.0-build11-universal.apk. Analysis clean, 183 tests passed and web compiled. Calendar now checks whole stays by home/unit. Responsive booking details, raised View action and guided host/staff onboarding. Website still build 10. Review before publication. M-Pesa deferred. Preserve signing key, DB, private storage and backups. Never commit secrets.

**16 December 2026 · Nairobi · Invoice Studio and Android build 10 are live**

The owner has accepted Ginata Admin. The live guest request, owner approval, Google admin login and staff communication paths passed. **A controlled launch on [ginata.co.ke](https://ginata.co.ke/) is reasonable once the first checklist is signed off.** Keep unverified features out of launch claims. This is a handoff, not a release approval.

## 1. Before inviting the first hosts

Check off each item with a name, time and result. Use the designated test workspace. Keep credentials, codes, private share links and customer records out of the issue tracker.

- [x] **Engineering · Confirm live versions.** The [web revision](https://ginata.co.ke/deployment.json) and [API health](https://ginata-backend.onrender.com/) matched the release record below. The public download matched the signed build.
- [ ] **Release lead · Check cold starts.** Open the site, host app, Admin and one shared property on mobile data after Render has been idle. Record first-load time, any 5xx responses and recovery. Check Render logs and database health.
- [ ] **Owner · Decide what guests will be promised.** Gmail handles account mail and invites. Separate booking emails are off. Until tested, tell guests to save the request reference and have the host communicate approval or decline directly. A request alone does not reserve dates. Assign someone to monitor the booking inbox.
- [x] **Engineering · In-place host upgrades on PHQ110.** On 16 December the signed public APK upgraded build 6 to 7. Test build 8 upgraded 7 and retained the authorized Premium session. Both host and Admin remained installed.
- [x] **Engineering · Build 9 on PHQ110.** Android upgraded in place, the installed digest matched, the host session remained signed in and both document previews showed the saved logo. Host and Admin return links resolved to their respective apps.
- [x] **Engineering · Invoice Studio on build 10.** The installed digest matched the signed candidate. After the backend deployment the saved business logo appeared on all six live PDFs on PHQ110. Verified Minimalist Luxury, Classic Monograph and Modern Corporate for invoices and receipts.
- [x] **Engineering · Release order.** [Render #5](https://github.com/xjijou/Ginata/pull/5) deployed first. Phone checks passed before publishing the APK and [app #17](https://github.com/ginataapp-debug/Ginata.application/pull/17). See [the rollout record](production-rollout.md).
- [ ] **Host QA · Check delivery.** Send a test invoice to a controlled inbox and compare totals, layout and logo with the viewer. This release check did not send guest mail.
- [ ] **Engineering + owner · Additional Android checks.** Test fresh Google sign-in in each app with both installed. Verify a saved edit across Android and web. Keep the signing key and avoid downgrading devices.
- [ ] **Host QA · Make one disposable property.** Create, edit and reopen it. Check guest limit, bedrooms, rate, fees, photos and cover image. Test the individual link, a selected group and all active properties. Test sold-out dates, over-capacity, simultaneous requests, decline, cancellation, revoked links and dates reopening. The approval and duplicate approval paths already passed live.
- [x] **Host QA · Premium logo on build 8.** The phone displayed the existing workspace logo in both document previews. The live invoice and receipt PDFs contained the correct image. Replacement and removal passed in isolation. To change it, use More → Money & documents → Invoice Studio → Business logo → Upload logo, then export a new copy.
- [ ] **Host QA · Durable files.** Recheck private downloads and business details with disposable live data after review. The isolated profile upload, reload and removal passed. Reconcile the eleven legacy references against private backups. Capture fresh property image and PDF hashes around the next planned deployment.
- [x] **Operations · Restore exercise.** Verified an encrypted 16 December application snapshot in isolated PostgreSQL, including the current tables. See the rollout record for scope.
- [ ] **Operations · Recovery and signing.** Confirm managed Supabase recovery, a separate private media backup, a recovery owner and protected recoverable copies of the database decryption and Android signing keys outside the development PC. Keep the original signing key for updates.
- [ ] **Support · Publish only working links.** Apex privacy, account deletion, download, app and Admin links passed. Use the apex domain until www resolves and redirects correctly. Confirm the support inbox, launch owner and rollback contact.

## 2. Before enabling or advertising these features

| Area | Owner and remaining acceptance check | Safe position until passed |
| --- | --- | --- |
| Booking email | Brevo blocked the Render IP on the controlled retry. Match the IP against Render’s outbound list and verify the bookings sender and reply forwarding. Recheck queued events, including three tied to the cancelled QA stay. Test pending, approval and decline with controlled recipients and verify skipped jobs. | Keep booking mail off during setup. Preserve Gmail for everything else. |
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
| Production backend | [xjijou/Ginata main · 01fe410](https://github.com/xjijou/Ginata/commit/01fe410ce37a8216faee9494819846bdd3a14d23) on Render ginata-backend |
| Web and admin | [Ginata.application main · f875bc0](https://github.com/ginataapp-debug/Ginata.application/commit/f875bc08f650e3677fe7cce02f733765a082d156) on Cloudflare Pages. Documentation commits may be newer. |
| Production database | Supabase ginata-production. The booking and push migrations have already run. Do not replay them. Keep storage private. |
| Android host | [1.0.0 build 10](https://ginata.co.ke/download.html) · ke.co.ginata.app · 65,210,206 bytes |
| Android package | [Release and checksum](https://github.com/ginataapp-debug/Ginata.application/releases/tag/android-v1.0.0-build.10) · SHA-256 3e3c095f02ca09dd3da0d1dd2d8e2724a8160a52b9bde58c44dab67636b61e26 |
| Android admin | 1.0.1 build 2 · ke.co.ginata.admin · [Android build guide](../admin-app/android/README.md) |
| Operations | [Deployment evidence and SHA-256 values](production-rollout.md) · [Admin guide](../admin-app/live/README.md) · [Master handoff](handoff.md) |

If a payment is duplicated, another host's records appear, the same unit is double-booked or sign-in fails broadly, pause the affected feature and new invitations. Preserve timestamps and redacted request IDs. Review Render logs, Supabase health and Cloudflare deployments. Restore the last verified compatible build if needed. Do not drop tables, restore an old database over new bookings, rotate signing keys or change mail providers as a routine rollback. Recheck login, one guest quote, host access and staff isolation before reopening.

For later work, review [the product roadmap](ginata-product-roadmap.md). Guest reviews, extra automation, expense approvals, staff escalation and native push belong to a later release unless explicitly added to launch scope. Keep development files on D. Do not merge historical draft PRs wholesale.
