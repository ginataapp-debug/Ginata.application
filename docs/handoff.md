# Ginata development handoff

## 29 December 2026 – Sitemap and Brevo follow-up

- Owner reported submitting the sitemap. Live checks passed for all four sitemap entries, robots, public HTML, beacon placement, privacy disclosure, web version and the Android build 27 download digest. Indexing status remains unverified.
- Backend [draft PR 18](https://github.com/xjijou/Ginata/pull/18) keeps provider settings out of account errors. 103 tests passed locally. Production remains at f0f30d3. First probe exceeded 30 seconds, then the service recovered.
- Brevo rendered both onboarding messages without sending. Anonymous previews contained no unsubscribe destination and the test inbox was not in Contacts. Keep the workflow inactive. The staging service still lacks a dedicated Brevo API key. See the free tools guide for next steps. Private media recovery remains deferred.

## 29 December 2026 – Zero-budget launch tools

- See [setup and verification](free-launch-tools.md). Cloudflare Web Analytics is already enabled. Main commit 3bac2d7 corrects the existing privacy disclosure only. Do not publish the old Search Console file without confirming ownership. After owner setup, Cloudflare and Google Public DNS both returned one Google verification TXT record for ginata.co.ke. Keep it in place. The four-page sitemap and robots.txt passed the live checks. Search Console ownership and submission status require the owner dashboard.
- Brevo Ginata Free workflow 1 is inactive. Confirmed manual entry with no re-entry, welcome email, two-day delay and calendar tip. Templates 1 and 2 were confirmed inactive. No sends or imports. The dedicated staging API key remains missing and the owner deferred private media recovery.
- GA4 opt-in on marketing pages and minimal backend Sentry counters are prepared only on the review branch. No live account, DSN, measurement ID or extra deployment is configured for either. The Sentry changes require review in the Render source repository. No Android release change.
- Passed 30 local tests with the optional SDK installed (617 warnings), including authentication, staff, mail and fault filtering. Public metadata and isolated JavaScript consent tests passed. Check actual in-product dashboards separately once connected.

## 29 December 2026 – Recovery and staging mail

- Restored the new encrypted application snapshot from 18:27 UTC into a disposable PostgreSQL instance. Compared 554 rows across 53 public tables, rebuilt 167 constraints and 54 indexes, then removed the local test database. The harness enables RLS on restored tables. It does not recreate or verify production policies, grants, Auth, storage objects or full disaster recovery.
- Private media inventory unchanged at 48 objects. The owner deferred credential entry. No private file recovery is claimed.
- Confirmed the Brevo sender is active. Saved provider and sender on ginata-staging-api with deployment disabled. The owner deferred the dedicated API key. Add BREVO_API_KEY in Render and deploy staging. Check any IP restrictions and arrange staging web access for the test recipient. Anonymous /app/ returned 401.
- 28 local tests passed across test_email_delivery.py, test_auth.py and test_staff_workspace.py with 616 warnings. New mocked Brevo cases check the actual invitation endpoint, delivery status, HTML and text links, acceptance and revocation after provider rejection or throttling.
- Pending live staging checks after configuration: disposable signup and verification, password reset and sign-in, Premium viewer invitation delivery and acceptance, permission boundaries and removal. Do not use production credentials or send real hosts test mail.

## 29 December 2026 – Build 27 published

- [Universal APK and checksum](https://github.com/ginataapp-debug/Ginata.application/releases/tag/android-v1.0.0-build.27) from fc402cb. Signature matches build 26. Verified alignment and ARMv7, ARM64 and x86_64 libraries. Downloaded the public artifact and verified SHA-256 960cb6f87fc6b27727c9ff49515f4da41e2980231e5033a3b3fdc7d5cbf29492. Android 13 emulator upgraded the installed production package from 6 to 27, cold launched, then opened sign-in by pulling the star.
- Main e407b4f updated the download. Site metadata passed. Verified the public download page points to 27, /app/version.json reports 27, and the home, admin and app pages returned 200. Page checks do not establish authenticated admin access. Backend reported operational at f0f30d3. No production migration, subscription change or backend deployment. iPhone remains paused.
- Premium staging login on Android succeeded. Upgraded the separate staging app from 4 to 27 without clearing data. Skip returned to the signed-in workspace and loaded revenue, recent stays and five active properties. Viewer invitation creation returned 201 with email_sent false. Gmail received no invitation. Revoked the link and confirmed revoked status in staging. Isolated STARTTLS test passed invitation acceptance, cleaner alerts, checkout, checklist, Ready, private replies and access denials. Used a temporary certificate generated with Python cryptography because the local OpenSSL executable failed to start.
- Production password reset message reached the test Gmail inbox. No password was changed. Pending tests include verification and reset code consumption and delivery of a staff invitation. Configure dedicated staging Brevo credentials and a verified sender on ginata-staging-api, ensure the recipient can access staging behind its access gate, then retest through acceptance.
- Restored the 23 December database snapshot locally (53 tables, 513 rows). Private media inventory was 48 objects and 15,000,302 bytes. Eight sample recovery checks passed. No current private media archive verified. On the recovery machine use LaunchBackup29.ps1 and CheckRecovery.ps1 in the protected MediaVault folder. Confirm counts before running. Complete a fresh database restore rehearsal as well. Keep all keys and passphrases local.

## 29 December 2026 – Host agenda and holiday QA

- Public site deployed from main at e9ea218 and 8ab9a28. Confirmed ginata.co.ke serves the updated script, lodge video and contrast CSS. Tested the flip clock, date rollover, snow, smoke, tap and rotate behaviour with local fixtures and mobile browser profiles. Pixel Chrome and WebKit checks passed. Native iPhone work paused.
- Branch codex/host-agenda-holiday-qa at f24ab7b contains the Flutter updates. The dashboard uses the visible workspace refresh to recompute Nairobi arrivals and departures, sorted by outstanding work and time. The schedule can expand past three rows. No automated messages, payments or changes to reservations.
- Ran 237 Flutter tests with STOREFRONT_SHARING=true. All passed. Changed-file analysis clean. The Android 13 x86_64 emulator installed and launched a separately packaged debug-signed QA build. Checked the earlier seasonal build through to sign-in by pulling the star. Signed-in device acceptance, official signing, native release and production hosting of the new APK remain pending.
- Backend suite against disposable local databases passed 226 tests and skipped 24 PostgreSQL cases, then all 24 passed separately on a fresh loopback PostgreSQL 17 cluster. Stopped that test server. No production database or provider settings changed. Dependency warnings need a separate review.
- Run python scripts/check_host_workflows.py --report /path/to/host-checks.json from the repository with backend dependencies, Flutter packages, Node and Chrome installed. Use --only for backend, frontend, metadata or holiday. Set GINATA_TEST_POSTGRES_URL only for a disposable local ginata_test database. The script records a review result on skipped cases. No scheduled job was enabled.
- Release checks remaining include verification of private media restore, owner Google sign-in, live invitation and email delivery. Keep payments and iPhone work deferred. Verify the actual release signing identity before replacing a live download.

## 22 December 2026 – Host email and offline recovery

- Render ginata-backend deployed xjijou/Ginata PR 16 from main at 1ea381664f40529b1340d60168699f6e6c6c3a40. The public root returned operational and the Google Forms sync completed a cycle. Keep Brevo primary. Gmail authorization still requires renewal before switching back. The fallback only applies when Gmail is selected and fails definitively.
- A new isolated production QA host received signup confirmation and password reset mail in the controlled Gmail inbox after deployment. No code was copied to logs or GitHub. Live code submission, sign-in after reset and session revocation still require the private QA prompt. The account remains unverified. Other mail categories including invitations, invoices, booking and billing were not triggered against real hosts. No financial operations were performed.
- Cloudflare Pages deployed PR 27 at 389a9aefd1e12cbac225b45cc6a3578eed06d906 after the backend went live. Checked the production reset dialog and a simulated interrupted session in Chrome at 375 × 780. Flutter mounted without a page error. Previous local runs passed 61 backend, 24 PostgreSQL and 21 Flutter tests. All 17 JavaScript checks passed.
- Private buckets contained 47 objects totalling 13,643,296 bytes. Local recovery tools passed 8 sample tests. A production archive has not been verified. Run the local Media26 shortcut on the recovery laptop. Never paste secrets or codes into chat, tickets or logs.
- To repeat the private email check use the local Email26 shortcut. Use only messages addressed to the QA alias shown there. A second reset checks session invalidation. Credentials are generated per run and discarded.
- Published signed universal Android 1.0.0 build 26 from 389a9ae. Verified the signing certificate, alignment, three architectures and public SHA-256 7342c038b6d82d1cd19c02bfc3f52c15e8784f9cfd6f9c6ca66d48726b9bdb82. The PHQ110 upgraded from 25 without uninstalling and opened to sign-in. No host account was accessed. Keep payments disabled until merchant authorization, callback validation and sandbox reconciliation are complete.

## 22 December 2026 — Recovery and reconnect

The live API switched to Brevo after Gmail authorisation failed. A new reset message arrived in the verified test inbox. No live password change. The offline-retry branch removes the redundant health check, retries the session on resume, handles failed retries without logging out, and keeps retry controls below errors on small screens. Changing the password reset email clears stale entries and resent codes are cleared. The client uses the generic eligibility response.

21 Flutter tests passed, including portrait and landscape with enlarged text. Dart analysis passed. This branch is independent of the admin privacy redesign. Review, build and publish separately. No production web or APK replacement in this branch.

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


## 18 December 2026 · Social launch and local Android testing

- Marketing pages now describe short-stay management in Kenya. The home and download pages use a 1200 × 630 branded link preview. The homepage includes Organization, WebSite and SoftwareApplication JSON-LD with current monthly KES offers. Run scripts/test_site_metadata.py and scripts/test_marketing.py after pricing or website changes. Public indexing and search ranking are not guaranteed.
- The local Release folder contains Ginata-social.zip with the eight-page guide, editable copy, signup links, campaign assets and trackers. Check handle availability and ownership before posting. No social accounts were created.
- Open Ginata Phone/Start Ginata.cmd on the local Windows workstation. This ignored folder stores the Android 13 device and Quick Boot image. SDK tools remain on D. Use adb -s emulator-5576 to avoid targeting a USB phone. No Play Services on this image. Use test records only because the release APK targets production.
- Build 19 and the backend remain unchanged. Verify mailbox delivery and backup recovery before scaling beyond the pilot.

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

**Start here for launch day** · [Remaining checks, launch decisions, release record and recovery](launch-day.md). This checklist supersedes older open-task lists.

**16 December 2026 · Brevo IP restriction.** Backend 01fe410 is live. Booking mail remains off after the updated-key test. Match the blocked IP with Render and follow [the retry handoff](production-rollout.md). Keep Gmail for other messages. M-Pesa is limited to host subscription sandbox work. No charges have been activated.

**16 December 2026 · Production is on build 10.** [Backend #5](https://github.com/xjijou/Ginata/pull/5) went live on Render first at 2c2a3b2. Verified the business logo in every invoice and receipt style on PHQ110. [App #17](https://github.com/ginataapp-debug/Ginata.application/pull/17) is live at f875bc0 on Cloudflare Pages. [Download the signed Android app](https://ginata.co.ke/download.html). The [production record](production-rollout.md) covers checks, hashes and recovery. Earlier review and candidate notes below are historical. Keep the saved logo, workspace settings, original signing key and private backups. Use D only for local work.

**16 December 2026 · Earlier build 10 review.** [App #17](https://github.com/ginataapp-debug/Ginata.application/pull/17) and [Render #5](https://github.com/xjijou/Ginata/pull/5) include the redesigned Invoice Studio, working workspace styles and generated document changes. The signed test APK is installed on PHQ110. The public download is still build 7. Review the backend first. The [rollout record](production-rollout.md) separates the live phone checks from the new PDF generator tests and lists artifacts on D. Keep existing keys, Gmail, data and document archives intact.

**16 December 2026 · Build 9 installed on PHQ110.** [App #17](https://github.com/ginataapp-debug/Ginata.application/pull/17) and [backend #5](https://github.com/xjijou/Ginata/pull/5) contain the same backend tree. The updated app protects profile edits, cleared document fields and logo uploads. See [the rollout record](production-rollout.md) for test coverage, legacy files, the signed APK and remaining checks. Review the Render changes first. Production remains on 31cc563 and the public APK remains build 7. Keep Gmail, production data and existing signing keys. Use D only.

### Earlier checkpoint

**16 December 2026 · Premium document logos on the test phone.** Review [draft PR #17](https://github.com/ginataapp-debug/Ginata.application/pull/17) on `codex/premium-document-logo` and [the rollout record](production-rollout.md). Host build 8 is installed on PHQ110. The website still offers build 7. The app now reads the current workspace logo in Invoice Studio and the template preview. Check More → Money & documents → Invoice Studio → Business logo. Use Upload logo and export a fresh PDF to change an earlier copy. The host avatar is separate. No new backend deployment, entitlement change or migration is needed. Follow the [launch checklist](launch-day.md) before publishing the candidate. Keep work on D.

### Earlier on 16 December

**16 December 2026 · Android Admin 1.0.1 and launch checks.** Read the [latest production handoff](production-rollout.md), [Android build notes](../admin-app/android/README.md) and [admin sign-in guide](../admin-app/live/README.md). Installed on PHQ110 and confirmed the Google admin login, host access checks, closed-tab desktop delivery, live shared booking, Gmail invitation and host/staff communication. Render 31cc563 suppresses delayed confirmations on cancelled stays. Host Android remains 1.0.0 build 7. Outstanding checks include phone lock-screen delivery and live Google Forms authorization. Keep Gmail. Work on D only.

### Previous checkpoint

**16 December 2026 · Connected Admin and browser alerts are live.** Start with [production checks and remaining work](production-rollout.md) and the [Admin guide](../admin-app/live/README.md). Cloudflare Pages serves 5fe91d8 and Render serves b7bab8d. Later documentation and test commits can be newer. The [Admin sign-in page](https://ginata.co.ke/admin/) replaces the old redirect. The offline prototype on PR #16 stays outside the production build. Keep Gmail and Android 1.0.0 build 7. The owner opted for browser push only. Real device delivery and a privileged production sign-in still need confirmation.

### Earlier checkpoints

**16 December 2026** · Start with the [production release and remaining checks](production-rollout.md). Web release 7b5f463 includes Android 1.0.0 build 7 and floating in-app alerts. Render 3e1ae7d adds owner alerts when guests request a booking and speeds up all-homes searches. The [separate admin draft](https://github.com/ginataapp-debug/Ginata.application/pull/16) uses fictional data. Use [Super Admin](https://ginata.co.ke/admin) for the live console. Older checkpoints below are historical.

**Earlier checkpoint · 15 December 2026** · The host APK is now public. See the [release verification](production-rollout.md) and [standalone admin draft](https://github.com/ginataapp-debug/Ginata.application/blob/codex/admin-app-draft/admin-app/README.md). The admin prototype is an offline design review only. The live Super Admin console and backend are unchanged.

**15 December rollout** · [Production deployment, database recovery, phone tests and next steps](production-rollout.md). Start with the latest guest link, Android and marketing kit checkpoint. Render and Cloudflare now have guest booking and portfolio sharing. Earlier pre-deployment notes below are historical.

**Previous checkpoint · 15 December 2026** — [Ginata 1.0.0 release status and remaining acceptance checks](release-1.0.0.md). This supersedes the deployment and test status below. Backend candidate dc2d7e3 and the matching web draft include Share all active homes, the guarded guest request flow and staff invitation fixes. Live production remains unchanged.

**Start with the [14 December developer handoff and remaining work](domain-calendar-status.md).** It supersedes older branch and deployment instructions.

## 14 December 2026 · Production domain transition

- The owner authorized a domain-only release. Private main 1e77301 deployed to ginata-backend as dep-dcft69d9el5s73as0mo0. POST preflight for /api/v1/auth/login allowed https://ginata.co.ke and the legacy https://ginata-application.pages.dev and denied https://staging.ginata.co.ke. The public Google authorization URL endpoint returned https://ginata.co.ke/app/ as redirect_to. This only tests URL creation.
- Production main deployed e77f265 then b075fd1 (verified by deployment.json). It targets https://ginata.co.ke/ and /app/. It redirects the exact former Pages host temporarily with 302, keeps the listing path and dates, updates the Flutter callback, and mirrors the private backend changes. Existing browser sessions and local storage are origin-specific. Users may need to sign in again. No database migration or provider change was part of the patch.
- Supabase production Authentication → URL Configuration must allow https://ginata.co.ke/app/ with the trailing slash. Preserve Android and legacy callbacks. The owner confirmed saving the callback on 14 December. The initial host rule returned 200 on legacy HTML pages, so b075fd1 uses exact Worker entry routes. Verified server 302 from the old host for /, /app/, signup with query, admin, privacy, download and a synthetic listing path with query. The new app, marketing site, admin entry, privacy and download returned 200. Still verify Google sign-in with an approved account and a real signed listing. Rollback if necessary by reverting the web change first. Previous web revision 2e3b9b5 and backend 599407e.
- 78 backend tests, 14 Flutter auth tests, 3 edge tests and a release web build passed locally. No signed-in production write tests. Staging custom host has changed from production content to a preview Worker 404. Keep the original Pages branch preview for testing until staging settings are coordinated. Reconcile production URL changes when bringing release or staging work into main. Never copy a staging launcher to production.

## Release checkpoint · 13 December 2026 · Premium staff, Super Admin, and guest listings

- Render source is [xjijou/Ginata main](https://github.com/xjijou/Ginata/tree/main). Its first rollout commit [7da7e44](https://github.com/xjijou/Ginata/commit/7da7e4440c36cfbbeda70ec64c003053acfa01e1) deployed before the web app. This public tree mirrors the backend and schema at [599407e](https://github.com/xjijou/Ginata/commit/599407ed512c1f4bcaf0f6c29548eea2bbe769e6), which adds uncached guest date checks and supplies the listing served by Cloudflare Pages. Pages revision [38992a5](https://github.com/ginataapp-debug/Ginata.application/commit/38992a52ebe993dd59569e9b54db6c0f3da5882c) served the signed pilot listing. The first request took 818 ms and the second 183 ms with an edge cache hit. A host hold changed the result of an immediate uncached availability check. The verified Pages origin was then configured as Render's PUBLIC_LISTING_BASE_URL for new shares. Render deployed the config as dep-dcf7kkvf3r2c7380987g. A new live share link and its uploaded cover photo both used Pages, with a photo cache hit. Existing Render links remain supported. The iCalendar export parsed a new manual hold, then the pilot removed that hold.
- The additive staff and unit schema migrations were applied to Ginata production before the first backend rollout. All three staff tables have RLS and no client SELECT grants. The 18 legacy unit records kept their capacity values and unmarked provenance. The migration never guesses whether a legacy unit was auto-generated.
- A disposable owner workspace received time-limited Premium with auto-renew off. Gmail received both invitations and a separate assignment alert. The first invite used localhost. Setting Render's APP_URL to the Pages origin corrected the second live invite to /app/. The invited cleaner completed the checkout checklist, the owner saw Ready, and they exchanged private messages. A second invited account saw no assigned work and received 404 for that conversation and 403 for admin. Booking create and edit rejected more than two guests on a two-person pilot unit.
- The Super Admin screens are from the partner's [PR #5](https://github.com/ginataapp-debug/Ginata.application/pull/5). Local verification used 168 backend tests, 79 Flutter tests, a release web build targeting Render, and the STARTTLS acceptance harness. Administrative billing writes were tested with local fixtures. A clean browser opened the live admin entry at /admin. No production customer billing writes were used for admin QA. After the final Render restart, the private Supabase photo, invoice PDF and receipt PDF all matched their pre-restart SHA-256 hashes.
- Pages caches only signed listing markup for 60 seconds and uploaded cover images for five minutes, per Cloudflare location. The listing form checks dates with the current API, returning only availability. Guests contact the host to book. Existing external image URLs remain external. The checkout capacity check belongs to the backend and is also exercised without the Pages cache.
- Android [version 1.0.2 build 4](https://github.com/ginataapp-debug/Ginata.application/releases/tag/v1.0.2) was built and published for ARM64 devices running Android 7.0 or newer. The APK passed apksigner, manifest, and ZIP alignment checks. Device installation was not tested. Pages revision c3166d0 published the direct Android link at /download. The public APK download was fetched and matched the signed local artifact byte for byte. The fingerprint and APK checksum are in the release notes. This is Ginata's first release key, stored in the restricted Ginata signing directory under the Windows user profile. Back it up before your next release. See [Android release procedures](android-release.md).

## Start here · 13 December 2026 · capacity fix and application audit

Use [PR #10](https://github.com/ginataapp-debug/Ginata.application/pull/10) on `codex/host-experience`. Tested source is [`7149d6c`](https://github.com/ginataapp-debug/Ginata.application/commit/7149d6cf3bafa7e083a8c2eb6c80c4e2dbafdb51). The [staff rollout handoff](ginata-staff-rollout-handoff.md) records the earlier staff work and the partner's separate admin and marketing PRs.

### What changed and passed

- **Capacity.** The original two tests failed because the generated unit always held four guests. Generated units now store a provenance flag and mirror property capacity, bedrooms and bathrooms, including zero bedrooms or bathrooms. Booking create and edit apply the same limits. Without a unit, a saved property limit wins, then the generated unit's fallback. Without saved values the generated unit retains the defaults of four guests, two bedrooms and two bathrooms. Explicit custom units retain their own limits. Leave legacy unit flags false until an owner can identify the generated records from reliable evidence. A name or a match on old defaults is insufficient; the migration does not rewrite old capacity or booking data.
- **Scheduling.** The capacity regression covers exact limits, increasing capacity, confirmed booking edits, selecting a smaller unit, same-day checkout and arrival, and a manual block that cannot be overridden. New coverage lives in [the standard backend test suite](../backend/tests/test_property_capacity.py). Three Flutter tests check that the booking dialog displays the same limit for generated, custom, and property-only stays.
- **Guest forms.** Expired and revoked links return no guest name or reservation ID. Before review the guest may correct their submission; once the host approves it, the public form is closed and the API preserves the approved details. Sharing refreshes expired, unsubmitted links. Cancellation revokes them. Chromium at phone width opened a disposable form, submitted it, saw the approved screen, and received HTTP 410 after cancellation. The browser sent no messages externally.
- **Finance.** A draft no longer counts as booked revenue, occupied nights, or pending balance. Confirmed and checked-in or checked-out stays still count, and verified payments use the cash ledger. The report UI and CSV/PDF identify verified net profit separately from projected net host profit. A test compared a partial payment, pending balance and expense across the summary and both downloads.
- **Staff.** Invited accounts accepted real test email via an isolated STARTTLS inbox. Assigned staff saw checkout unlock their work, completed it, exchanged task messages with the owner, and the owner saw Ready. The unassigned account, viewer and a different organisation were denied access. The rehearsal used disposable PostgreSQL. Both additive migrations ran twice, preserved an old unit, and kept direct client roles out of staff tables. See the [staff rollout handoff](ginata-staff-rollout-handoff.md) for the live acceptance and signing dependencies.

### Verification of this checkpoint

| Check | Result |
|---|---|
| All backend tests on temporary SQLite | 160 passed using `python -m pytest -q -n 3 backend/tests --disable-warnings` with `pytest-xdist`. The normal nonparallel command is also supported. |
| Flutter and web | 77 passed using `flutter test --no-pub`. The release web build passed with the localhost API. See the [390 px grid](design/capacity-audit-grid.png) and [390 px list](design/capacity-audit-list.png) captured against the local API with synthetic records. |
| Static analysis | `dart analyze lib test` exited successfully with seven pre-existing `curly_braces_in_flow_control_structures` informational findings. |
| Staff and migration rehearsal | PostgreSQL (local PGlite) plus STARTTLS passed; migration tests verified RLS, grants and legacy values. |
| Current live revisions | Render's dashboard reports `df3b521`, and the Pages [production revision marker](https://ginata-application.pages.dev/deployment.json) shows `de4c007`. This review branch has not been promoted. |

### Next handoff

1. Compare `7149d6c` with the active API in `xjijou/Ginata`. Keep Gmail HTTPS delivery, the verification cutoff, calendar exports, Supabase storage and Google integrations. Reconcile the two reviewed migration files with the actual staging schema. Leave the current production migration bypass in place and coordinate an explicit migration, API-first deployment and rollback point with the service owner.
2. Repeat the staff pilot on a Premium test workspace with a controlled Gmail inbox. Verify actual invitation and assignment delivery, verification and reset, and assignment access after a real reassignment. Rehearse calendar and booking writes concurrently on staging PostgreSQL before promotion. Runtime acceptance remains open for Google Forms, host-controlled Airbnb and Booking.com feeds, physical-phone WhatsApp handoff, screen readers and signed Android upgrades. Include a decision on how portfolio occupancy should count multi-unit properties and holds, and check refunds against the payment provider rather than treating a booking status as money returned.
3. Keep the partner's [Super Admin redesign](https://github.com/ginataapp-debug/Ginata.application/pull/5) separate. It remains a review for the genuine billing, subscription-search and reactivation changes. Follow its [rollout plan](https://github.com/ginataapp-debug/Ginata.application/blob/codex/ginata-admin-console/docs/ginata-admin-console-handoff.md) for staging. The live admin shortcut is from the earlier release. Use [issue #1](https://github.com/ginataapp-debug/Ginata.application/issues/1) to find earlier checkpoints.

---

## Previous checkpoint · 13 December 2026 · original capacity reproduction

At this checkpoint the property list layout had been fixed and the booking capacity mismatch still reproduced. The latest checkpoint above records the fixes and current rollout status.

Ginata helps short-stay hosts manage properties, guest registration, stays, calendar, payments, documents and staff. Owners and staff use the same Flutter app with separate logins. A guest receives a private form link. Staff should only see their assigned work. Keep the wider audit open until each workflow has evidence.

### Find the right copy

| Location | What to use |
|---|---|
| [Ginata.application PR #10](https://github.com/ginataapp-debug/Ginata.application/pull/10) | Current integration review, branch `codex/host-experience`. Code checkpoint `b32480a` follows `3ede194`. The README links to this file. Start here even if sent only this document. |
| [Calendar #9](https://github.com/ginataapp-debug/Ginata.application/pull/9) | #10 is based on `codex/calendar-holds` at `711072f`. Inspect the combined diff against main before release. Public main was `de4c007` at handoff. It lacks the reviewed property corrections. |
| [Backend repository](https://github.com/xjijou/Ginata) | The backend maintainer controls Render and Supabase. The public tree includes Python code for local tests and review. A commit here does not prove the backend was deployed. Obtain the private branch and compare before porting. |
| [Website](https://ginata-application.pages.dev/) and [app](https://ginata-application.pages.dev/app/) | Cloudflare Pages serves the marketing folder at the root and Flutter at /app/. Last teammate report listed Pages `de4c007` and Render `df3b521`. Recheck both deployment dashboards before using those values. No production verification in this checkpoint. |

### Set up a new machine

Use a fresh directory. If you already have a checkout, inspect `git status -sb` first and preserve existing changes. Use Python 3.12 and Flutter 3.44.6 as the tested reference. From a POSIX shell with Git, Python and Flutter installed, run

```sh
git clone --branch codex/host-experience https://github.com/ginataapp-debug/Ginata.application.git
cd Ginata.application
git log -2 --oneline
git switch -c fix/generated-unit-capacity
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements.txt pytest aiosmtpd
python -m pytest -q backend/tests/test_property_capacity.py
```

On Windows use `py -3.12 -m venv .venv` and `.venv\Scripts\Activate.ps1`. If #10 has merged and the branch is gone, start from the verified merge commit containing both test files. No live credentials are needed. The pytest configuration in `backend/tests/conftest.py` selects temporary SQLite. Keep that configuration in effect because the full suite drops and recreates test tables. Never point tests at a real database.

### Release blocker · property capacity

The explicit test above fails twice at this checkpoint. It uses a disposable owner and the unit ID the booking dialog selects automatically. The regular pytest command does not discover this manual file.

| Reproduction | Observed | Required |
|---|---|---|
| Create a two-person studio with zero bedrooms, one bath and no explicit units. Select its generated unit and book three guests. | Unit reports four. HTTP 201 accepts the booking. | Reject three with HTTP 400 and a capacity message. Accept two. |
| Edit the same kind of property to allow six. Select the generated unit and book five. | Unit still reports four. HTTP 400 rejects five. | Accept five with HTTP 201. Reject seven. |

1. Trace `backend/app/api/v1/properties.py` in create_property and update_property. Generated Main Residence starts at four guests, two bedrooms and two bathrooms. Property edits do not synchronize it. The wizard sends the property details in `frontend/lib/screens/property_wizard_screen.dart`.
2. Trace `frontend/lib/screens/manual_booking_dialog.dart` and both create and update validation paths in `backend/app/services/reservation_service.py`. The selected unit takes precedence. Check behaviour with and without a unit ID.
3. Make generated units follow the saved values, including zero bedrooms. Preserve deliberately configured units. Decide with the backend owner how to identify legacy generated records before changing old rows. A matching name alone is unsafe. Document the policy for missing capacity and custom unit limits. Test a hand-configured unit and a multi-unit property.
4. Verify both booking creation and editing, property edits, zero and missing fields, same-day checkout and arrival, and an overlapping manual block. Once both reproductions pass, move them into a normally collected test module, update the command above and record the new suite count.

### What is saved and how to verify it

- Five of nine new widget cases failed before the fix. Missing counts could display “null guests”. At 320 pixels the compact list overflowed. The updated card hides absent guest counts and narrow rows place actions below the summary. The previous change corrected broken punctuation in `properties_screen.dart` and `property_dialogs.dart`. The original wizard tests exercised form entry without checking the portfolio text.
- The new test renders grid and list at widths 320, 390 and 1280 with missing, singular and plural counts. It checks card wording, encoding and layout exceptions. It uses mocked data. Real phones, text scaling, long names, screen readers and all themes still need review.
- The local mail test uses OpenSSL, a temporary database and an isolated STARTTLS listener. It passed invitation acceptance, cleaner-only mail, assignment isolation, checkout, checklist and Ready. It cannot verify Gmail delivery.

Run these additional checks from the repo root with the virtual environment active.

```sh
python -m pytest -q backend/tests
python -m backend.tests.manual.staff_starttls_acceptance
cd frontend
flutter pub get
flutter test test/portfolio_audit_test.dart
flutter test
dart analyze lib test
flutter build web --dart-define=API_URL=http://localhost:8000/api/v1 --base-href=/app/ --no-web-resources-cdn --no-wasm-dry-run
```

**Local results for code checkpoint b32480a**

| Check | Result | Interpretation |
|---|---|---|
| Standard backend suite | 152 passed, 2,859 warnings | Temporary SQLite. Review warnings separately. |
| Capacity reproductions at `b32480a` | **2 failed** | The current [standard capacity tests](../backend/tests/test_property_capacity.py) replace the former explicit manual command. |
| Flutter suite | 74 passed | Includes [nine portfolio cases](../frontend/test/portfolio_audit_test.dart). |
| [Local STARTTLS acceptance](../backend/tests/manual/staff_starttls_acceptance.py) | Passed | No external messages or production accounts. |
| Dart analysis | 7 informational findings | Missing braces on single-statement conditionals. No warnings or errors reported by the analyzer. |
| Web build and Android | Previous web build passed at the earlier host checkpoint. Neither build repeated for this patch. | The older calendar APK does not include the host workspace or the portfolio fixes. |

For the next pull request, include the two test outcomes before and after the change, a phone screenshot of both property views, and the commit tested. Link the [handoff issue](https://github.com/ginataapp-debug/Ginata.application/issues/1) so the thread remains discoverable.

The build command above targets localhost and is for local verification only. For a release, supply the appropriate environment’s API URL. To test interactively with a local API running on port 8000, use `flutter run -d chrome --dart-define=API_URL=http://localhost:8000/api/v1`. The default API in `frontend/lib/services/api_service.dart` points at Render. Use only test accounts and synthetic data.

### Coordinate releases across both repositories

- [#2 refresh](https://github.com/ginataapp-debug/Ginata.application/pull/2), [#3 staff](https://github.com/ginataapp-debug/Ginata.application/pull/3) and [#8 conversations](https://github.com/ginataapp-debug/Ginata.application/pull/8) overlap with #10. The teammate reported a combined `codex/staff-release-reconciled` in their checkouts. It was absent from this public origin when checked. Ask the maintainer for both exact commits or review branches and compare the SQL and API contracts. Keep a single task workspace.
- [#4 Gmail](https://github.com/ginataapp-debug/Ginata.application/pull/4) is historical on the public side. The teammate reported Gmail HTTPS working on Render. Preserve the live implementation, signup cutoff and iCal support. The teammate’s PostgreSQL rehearsal reportedly passed migration checks but stopped at SMTP TLS during invite testing. The local SQLite mail result does not close that staging gap.
- Keep [#5 admin](https://github.com/ginataapp-debug/Ginata.application/pull/5) separate. Verify reactivation, plan changes, suspension, audit history and non-admin denial in a disposable organisation. [#6 marketing and guide](https://github.com/ginataapp-debug/Ginata.application/pull/6) is separate too. #7 document work merged. Check current PR states again before merging anything.
- Follow the detailed release checks under Host workspace in the history below. Confirm staging exists before migrations. Record prior revisions and database recovery point. Roll out the reviewed migration and Render API first, verify health, Gmail codes, staff access and bookings, then publish matching Pages assets. If checks fail, stop promotion and restore a compatible previous app/API pair with the service owner. Preserve data and avoid destructive SQL rollback. Build a fresh APK only from the accepted code.

### Remaining audit and next handoff

- [ ] Run a disposable Premium owner, assigned cleaner, unassigned staff member, viewer and second organisation through invitations, assignment, reassignment, private replies, maintenance, checkout, readiness and revocation. Confirm unauthorized access is denied from the API.
- [ ] Check the HTML guest form link, WhatsApp sharing, submission review, expiry, cancellation and mobile keyboard. Test calendar blocks across Properties, Calendar, bookings and exported feeds.
- [ ] Compare labels and actual totals for gross, collected, pending, refunds, expenses, invoices and receipts. Check theme contrast, refresh, offline errors, keyboard focus and reduced motion. Record device, route, fixture, expected and observed result for each failure.
- [ ] Use the [product roadmap](ginata-product-roadmap.md) for direct booking, reviews, expenses and subscription ideas. A roadmap entry is not evidence of release. See the [staff plan](ginata-staff-implementation-plan.md), [screens](design/README.md) and [Android notes](android-release.md).
- [ ] Before leaving, prepend a dated checkpoint here and link it from the next PR. Include owner, both repository branches and SHAs, deployed revisions or “unverified”, exact tests and failures, migration state, blockers, first next command and rollback point. Never paste credentials, private guest links or personal data.

**Suggested first instruction for the next Codex session**

> Read docs/handoff.md on ginataapp-debug/Ginata.application branch codex/host-experience. Verify the checkout, run the two explicit capacity reproductions, then fix generated unit capacity without overwriting custom units. Cover booking edits and legacy data. Run both suites, continue the audit checklist and update the handoff with evidence. Keep production unchanged.

---

## Earlier checkpoint history

## Host workspace · 13 December 2026

Review branch `codex/host-experience` builds on calendar PR #9. [View the phone, calendar and admin captures](design/README.md). Admin screenshots show the separate PR #5 using sample data. This branch does not ship that admin rewrite.

### What changed

- Mobile Host Profile & Brand Studio has Brand, Profile and Preview tabs. Check the business logo and host photo separately. The floating bottom bar respects reduced motion. The quick start guide covers host and staff workflows.
- Messages has Templates for guest text and Team for Premium team operations. Assign a property and a task, then open Task messages. Staff use their own login and My work today. Replies are scoped to the task and assigned worker and refresh every 15 seconds while open. This does not send push notifications for replies.
- Confirming a stay automatically creates its guest form. Share through Stays or Guest Check-ins using Copy link or WhatsApp. Links open the HTML form at /fill. Sharing refreshes an expired unsubmitted link. Cancellation revokes links. Keep private links out of logs and screenshots.
- Desktop month view has a compact day inspector. Property bed and bath labels, template colors and revenue progress contrast were corrected.

### Release checks for the next developer

1. Compare with the other maintainer’s private `codex/staff-release-reconciled` before merging. This review incorporates staff work from #3 and the conversation UI from #8. Avoid applying those changes twice. Preserve the working Gmail HTTPS flow, signup cutoff, iCal and calendar conflict checks.
2. Compare the private migration `backend/migrations/20261213_staff_task_messages.sql` with this model. Verify id, task_id, staff_id, author_id, body and created_at, foreign keys and the task index. Reconcile existing records before enforcing staff_id. Check staff_property_assignments, staff_task_alerts, operational_tasks.staff_id and checklist. Test against a staging Postgres copy with RLS and anonymous/authenticated grants revoked. Table creation alone will not upgrade an existing message table.
3. Deploy the reconciled API to staging first. Test owner, cleaner, viewer and a second organisation. Verify invitation, turnover, reply, reassignment isolation, checklist, cancellation, access loss and a double booking across blocked dates. Check real Gmail verification and password reset using designated test accounts.
4. Then test the web build on staging. Share a confirmed stay in a private browser, submit once, review as owner, and check revoked links. Check WhatsApp handoff on a phone, large text, screen readers, all themes and reduced motion. Release Render before Cloudflare after staging passes. Build a fresh APK for this release. The earlier calendar APK has none of these host changes.

Local verification passed with 152 backend tests, 65 Flutter tests and a Flutter release web build. Screenshots use fixture data. Production, staging Postgres, external delivery and physical devices were not tested in this pass.

## Calendar blocks · 13 December 2026

Review branch `codex/calendar-holds` starts at Pages baseline `de4c007`. This is a separate feature from the staff and admin releases. The live API had the external block list and per-property calendar when checked. The new write routes require a backend release.

- Owners select **Calendar → Block dates** or open a property's calendar. Select the first and last nights inclusive. Select a block and confirm **Unblock** to remove its whole interval. Imported channel holds stay read-only.
- The API takes an exclusive end date. A block covering the nights of 1 and 2 February ends on 3 February. Guests can check out on the 1st or arrive on the 3rd. A manual block covers all units and cannot override an existing stay. A booking override cannot bypass a host block.
- Port the changes in `backend/app/api/v1/properties.py` and `backend/app/services/reservation_service.py` to the current Render source. Keep Gmail, iCal, private media, public links, and staff code there. Confirm the existing external_calendar_blocks table and owner role. No schema changes on this baseline. The iCal export publishes only Unavailable for holds. External services poll on their own schedule.
- Run the calendar regression in `backend/tests/test_platform.py` and race a block against a booking on staging PostgreSQL. Check property row locks on both write paths. Confirm 403 for a staff member, cross-tenant 404, no override, and the time boundaries above. Test the shared property flow in the private backend separately if it accepts bookings. The web repository has no guest reservation write endpoint.
- Deploy Render first. Verify POST /api/v1/properties/{property_id}/blocks and DELETE /api/v1/properties/{property_id}/blocks/{block_id}, then check the calendar, feed, edit and create flows on a test property. Smoke-test Gmail verification and reset in a controlled inbox. Publish the matching Pages bundle and sign Android with the original release key. Record both deployed revisions.
- Local checks passed with temporary SQLite, the Flutter suite and a phone-sized block and unblock test. The preview APK uses a separate package ID and test signature and connects to live Render. It needs the backend routes to save blocks. Keep it out of the production download page.


**Updated 11 December 2026.** Start on `ginataapp-debug/Ginata.application` → `main`. Read this checkpoint, then use the [roadmap](ginata-product-roadmap.md) for feature requirements and release checks.

## Production readiness checkpoint, 12 December 2026

- Render backend revision [7911d0e](https://github.com/xjijou/Ginata/commit/7911d0ebb3158b3c2d7eeced3f4f019c1e0ce7a6) applies a signup verification cutoff of **19:59 EAT**. Hosts created earlier remain eligible for their existing login and sessions. Keep the cutoff fixed. The older global flag applies to all accounts and is not needed for this policy. Gmail provides delivery over HTTPS.
- The backend now serializes iCal exports with proper line folding and escaping. Verify the import using a feed controlled by the host before certifying the Airbnb and Booking.com integrations.
- Web and Android share the Flutter theme controller. Desktop Settings sits at the bottom of the web sidebar. Marketing and app tabs apply appearance changes as they happen. In Guest Forms, Google consent can open from a browser button click and failed guest check-in loads can be retried.
- Google Forms imports check-in responses and matches them to existing stays. The production acceptance test requires a test Google account and a form edit link. Test a real response, retry and disconnect. Direct booking requests from public listings remain tracked separately in the roadmap.
- Android production signing requires the owner's release key. Release builds disable app backup and cleartext traffic. Test installation and upgrades on a physical phone before publishing the APK and enabling the download link.
- Remaining product acceptance includes the reviewed mobile PDF and Estates work, financial metric layouts, business branding and the new-host setup tour, staff/property permissions, subscription and M-Pesa reconciliation, and the direct-booking roadmap.

## Web release and owner testing

| Surface | Where to open it | What to verify |
|---|---|---|
| Marketing site | [Workspace preview](https://ginata-application.pages.dev/#workspace) | Change Appearance, refresh the page, and confirm the selection stays. |
| Signed-in app | [Ginata web app](https://ginata-application.pages.dev/app/) | In Settings → Appearance, try Current Ginata, Sage Glass, and Boutique Stays. |
| Profile photo | Dashboard or Settings profile circle | With an authorized test account, upload an image under 5 MB, reload, then remove it from the profile. |
| Deployment | [Pages revision marker](https://ginata-application.pages.dev/deployment.json) | Match the marker to GitHub `main` before accepting the live build. |

## What has been implemented

- **Appearance.** Current Ginata keeps the existing layout. Sage Glass prioritizes today's schedule on soft-green surfaces. Boutique Stays adds a photo-led property card and warm cream surfaces. On wider screens the two new themes can show agenda and finances side by side.
- **Web continuity.** Marketing and Flutter web share the appearance preference when served on the same browser origin. Android uses device-local storage. Backgrounds are static. The Pages build now bundles the Flutter renderer it uses.
- **Profile.** The dashboard and Settings avatar open the photo editor. Upload and removal use the existing authenticated account API. Initials remain available as a fallback. This release includes no API or database migration.
- **Host UI.** The dashboard notification bell opens the notification panel, and dashboard refresh failures expose a retry action. Pricing copy uses current default entitlements for calendar sync, branding, and staff access.
- **Design evidence.** [Staff phone and host readiness mockup](design/staff-workspace.png) uses fictional data. It illustrates task acceptance, checklists, issue reporting, and a host readiness view. The staff permissions and booking automation behind those screens are future work.

## Verification and release boundaries

- Scoped Flutter analysis passed. All 56 Flutter tests passed, including appearance persistence, the avatar editor, and multipart upload and removal with a mocked API.
- The Pages package built locally. Chrome loaded the packaged website and Flutter web app on the same origin and rendered both new palettes. The marketing selector, persistence after refresh, cross-tab update, and staff prototype were browser-tested.
- Signed-in photo upload and removal still need a live test with an authorized account. Android device smoke testing and a signed APK are pending. The web release does not publish an Android build.
- The prior backend test run had 140 passes and six failures caused by a hard-coded Windows path. In a temporary Linux-adapted copy, all 16 tests in the affected module passed. The path fix is still pending in the repo.
- Cloudflare Pages serves the site and web app from this repo. The API is on Render and uses Supabase. Treat the Render deployment repository and database as separate ownership boundaries. Confirm the backend branch with its maintainer before proposing any release. The uploaded backend snapshot at `ed26438` matched this repo's backend and schema at the previous checkpoint. The live backend branch has not been compared.

## Open work in priority order

| Priority | Work | First check or completion criterion |
|---|---|---|
| Release acceptance | Live themes and avatar, then Android | Verify the exact Pages revision, test signed-in appearance switching and avatar upload/removal, and test a real Android device. Check whether removing a photo should also delete its stored file and reclaim quota. |
| Access and auth | Staff role enforcement, property assignment, and account recovery | Before adding staff automation, write role/property access checks for a narrow workflow. With backend maintainer access, trace Super Admin provisioning, email verification and reset delivery, Google redirects, and Supabase grants with read-only diagnostics first. |
| Booking | Photo-first public listing and request-to-book | Keep iCal links separate from guest links. A request appears in Stays. Approval rechecks availability atomically, and overlapping confirmations for one unit cannot both succeed. |
| Staff operations | Browser sign-in, assignments, tasks, and readiness | Assigned staff see only authorized properties and tasks. One confirmed booking creates a deduplicated task set and alerts the right team. Reschedules and cancellations update pending tasks. |
| Guest follow-up | Saved reviews and private guest pages | After checkout, a guest can submit one review through a private link. The host can see it on the correct property. |
| Finance and documents | Expenses, receipts, reimbursement, reports, and delivery | Add expense receipt and approval flow on top of the ledger. Preserve PDF logo proportions and use consistent financial totals in apps and exports. Verify production email delivery and show accurate status. |
| Distribution and product | Signed APK, pricing, and marketing accuracy | Publish a signed Android release, test upgrade installation, connect the download button, and verify the plans shown on the website against actual entitlements. Keep the marketing preview aligned with the app. |
| Operational reliability | Portable tests, calendar sync, storage, and billing | Fix the Linux test path, add CI, show stale calendar feeds, test durable storage and restoration, and verify M-Pesa callbacks and reconciliation before offering guest payments. |

Keep proposed plan upgrades in the [roadmap](ginata-product-roadmap.md) until the capabilities and entitlements are tested. Suggested split is direct booking and day-to-day hosting for Pro and staff automation, approvals, and owner reporting for Premium.

## How to pick up the work

1. Open the [GitHub handoff issue](https://github.com/ginataapp-debug/Ginata.application/issues?q=is%3Aissue+%22Ginata+web+release+handoff%22) and follow the linked changes and latest checkpoint.
2. For the next fix, make a branch from the appropriate repository and open a draft PR. Record the deployed revision, what changed, exact test results, what is still blocked, and the first action for the next person.
3. Keep frontend and backend PRs paired when a change spans both. Confirm the deployment order with the service owner. For independent work, use separate branches and link them in the handoff issue.

> Continue Ginata from the branch and checkpoint in the handoff issue. Read the roadmap, reproduce the first unresolved item, check the current branch and deployed revision, then update the handoff with what passed and the next step.

## Highlands Admin review

Pair application draft #24 with xjijou/Ginata draft #13. Review docs/admin-support.md on the API branch. Overview has priority reviews, account support, plan and subscription shortcuts, reports and audit activity. Users → Manage includes verified inbox recovery and audited session revocation. Assisted closure is disabled by default. Use --dart-define=ASSISTED_CLOSURE_ENABLED=true only after backend and privacy approval.

Run pytest from the API root with the API root on PYTHONPATH, GINATA_REQUIRE_SUPPORT=1 and the path to this checkout's admin-app/tests/test_connected.py. Chrome passed with simulated OAuth, local mail and SQLite at 13 viewport widths. Device verification, retention review and deployment remain pending. IntaSend is a separate onboarding task. No new payment provider was activated.

## Highlands release and appearance

Render deployed backend e9cbb64 before Cloudflare Pages deployed 8d34d2e. The upgraded dashboard opened on the physical Android phone. The owner-approved cleanup removed five empty synthetic signups and one inactive QA login without task history. Preserve disabled staff records referenced by historical tasks and photos. Keep the main QA host and two staff for permission tests. No new payment integration was deployed.

Admin Android 1.0.2 build 3 adds a local four-theme preference with WebView DOM storage still disabled. Paired browser test passed for all four themes, 13 widths, support and device sign-out using synthetic records. Check live appearance after the next Pages build. No live resets, deletions through Admin or payment changes were tested.
