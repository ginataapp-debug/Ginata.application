# Ginata developer handoff · 14 December 2026

**Current checkpoint** — [Ginata 1.0.0 release status and remaining acceptance checks](release-1.0.0.md). This supersedes the deployment and test status below.

## Signed-in Android and staging checkpoint · 14 December 2026

Production is unchanged. Continue on D:/ginata-staff-web-release and D:/ginata-staff-backend-release. Both staging remotes use codex/staging-ui. Keep the staging web challenge, separate Android package and mail isolation in place.

* Android 14 PHQ110, user 0, Ginata Staging. Signed in to the disposable Premium host. Home, five properties, calendar, 21 reservations and an accepted request loaded. Tamarind House opened. Reproduced four overflowing KPI cards on its property workspace. Local evidence in D:/ginata-followup-outputs/mobile-d/qa-detail.png. Keep fixture credentials and screenshots out of Git.
* Backend e602f076bbca16c3c5250e74e9b6e708eeb86470 on xjijou/Ginata. Render deployment dep-dcg10h7b9u1s73d8ch3g on ginata-staging-api. Daily tasks returned 500 for nested ORM records. Fixed serialization and query scope, listing filtering and post-checkout access. 199 backend tests passed against disposable databases, 14 website and Worker tests passed.
* Render reported live on the expected revision. Staging readiness and Premium login passed. Daily tasks now return HTTP 200 with one arrival, one departure, three in-house stays and one task. Unsigned access returned 401. The separate test session logged out successfully. One message request timed out during rollout. A repeat returned four threads. The signed-in probe also returned five homes, 21 reservations, 13 tasks, 15 receipts, 20 invoices and 12 expenses.
* Fixed property summary cards by removing a duplicate icon, wrapping labels and selecting columns by available width and font scaling. Made property chips flexible, added a Material surface for stay taps and made stay and invoice labels readable. Added PropertyWorkspaceScreen to mobile layout coverage for empty and populated responses.
* Physical phone walkthrough across this checkpoint included Home, Homes, Calendar, Stays, the accepted request, More, Share homes, Team operations, Members, Message templates and Team, Brand, Profile, Preview, Stay Tracker, Guest Check-ins, Finances, Invoice Studio, Receipts, Reports, monthly and annual Premium billing views, guide, Settings and Notifications. The host has Premium and an old trial notification. Google Forms shows disconnected. Members only listed the owner. No plan, theme, user, PDF or booking was changed during navigation. No external link sent.
* Android staging builds use frontend/scripts/build_staging_android.sh settings with https://staging.ginata.co.ke and the isolated staging callback. On D use the existing debug signer, only :app:assembleDebug and one Gradle worker. Run Flutter tests separately with --concurrency=1. Running both in parallel exhausted memory. Never uninstall or clear other profiles.

* Final Android result. The isolated debug APK D:/ginata-followup-outputs/mobile-d/Ginata-Workspace-Staging.apk installed in place with the same signer, SHA-256 D57058395D687918A0D813F31E277898A65E088680D50436E0C5BB5ADAC06B4E. Premium login persisted. Checked empty-name validation, prefilled edit, property search, four readable Tamarind House cards, calendar, stay rows, amenities, rules, inventory, calendar panel and invoice status. No property save or live sync attempted. See local qa-propertyfixed-s.png and qa-invoiceafter-s.png.
* Flutter analysis clean. All 156 tests passed serially with DIRECT_BOOKING and STOREFRONT_SHARING enabled, including 320x640 at 130 percent text, 390x844 and 740x360 layout cases. Both backend trees match 93c577a3e38be9d439956a915055733574de3bc3.

### Deployed staging versions and next checks

Cloudflare Pages reported success for 74cfcc4f2858d404bc60a2496836509c0e2a71f5, build 159c38c2, after Render went live. Later documentation commits skip deployment. The review branch includes separate mail and schema work and must never be deployed wholesale as this staging build.

1. Open [the protected app](https://staging.ginata.co.ke/app/). The branch alias redirected there. The build-specific hostname returned 503 with the expected hostname restriction. The custom domain challenged anonymous requests to /, /app/, /host/test, /stay/test and /deployment.json with HTTP 401. The browser challenge credential was unavailable here. Confirm the authenticated deployment marker and compare the web property view against the phone.
2. Render readiness passed again. A staging login preflight timed out after 25 seconds once, then returned 200 with the correct origin. The production origin returned 400 on the staging service. Measure cold and warm response times before release. The local release web build passed and its compiled API endpoint was checked.
3. The phone was returned to Home, online. Repeat a create, edit and reload with a disposable property and photo. Verify generated invoice and receipt files after restart. Use separate guest and staff fixtures to exercise permissions and assignment changes. Recheck the trial history message on Premium and cross-check occupancy across date ranges before comparing totals.
4. To reproduce the client suite under frontend use flutter test --no-pub --concurrency=1 --dart-define=STOREFRONT_SHARING=true --dart-define=DIRECT_BOOKING=true followed by flutter analyze --no-pub. Keep browser credentials, test sessions, APK signing material and private links out of Git.

### Release gates

Keep production unchanged. The protected staging site is https://staging.ginata.co.ke/app/ and uses separate preview and host authentication. Retain the staging launcher, disabled outbound mail and existing Gmail setup. Stage guest_form_id only after verified restorable backup and approval. Repeat the full owner, guest and invited staff journey with real authorized inboxes, permissions, checkout automation and delivery checks. Verify Google authorization, external calendar imports, signed photo and PDF persistence, browser acceptance and iOS separately. Do not infer these outcomes from screen navigation. The older notes below describe previous revisions and open requirements.

## Mobile frontend review · 14 December 2026

Branch `codex/premium-mobile-review` starts at `a41ece7`. This update is for review only. Keep the migration, booking mail, checkout and permission rollout below separate. No production change or hosted release.

### Sample workspace

The existing disposable staging owner now has Premium with renewal off. Five homes and 21 reservations include an arrival and a departure on 14 December. The fixture includes 20 invoices, 15 receipts, 12 expenses, eight inventory items, 13 tasks, four example conversations and two extra templates. No live payments or messages were sent. No overlapping stays or incorrect paid-plus-balance sums were found in this workspace. Never repeat the seed against it. The test host was manually verified earlier. Its example.com mailbox cannot receive mail. Use a dedicated staging inbox for testing real verification, password reset and staff invitations.

The saved browser session returned 200 for properties, reservations, financial summary, payments, receipts, invoices, expenses, threads, inventory, subscription and tasks. This was before the new mobile build. The hosted daily task summary failed with HTTP 500 on populated stays. Render reported nested property, unit and guest validation failures in `today_operations`. A separate local API regression fix passed its focused check. It remains outside this frontend change and is undeployed. Recheck arrivals, departures, in-house guests, assignments and tenant isolation after the backend review.

### Mobile changes and acceptance

- Home shows the reporting period and today's scheduled stays in Classic. The smaller plan reminder opens billing and can be dismissed for the current billing period on that device. Projected revenue and verified collections may use different date bases. Removed the misleading percentage bar and kept both amounts visible.
- Homes now has one add action and a compact overview. Listing status and cover placeholders scale on narrow phones. Finance uses aligned values and compact property links. Network errors offer retry. Independent finance requests start together.
- Stay search clears the visible input. Status filtering uses the loaded list and avoids a new API request. Late responses cannot replace newer results on stays, properties or finances. Background dashboard and calendar refreshes keep existing content visible. Calendar retains pull-to-refresh.
- Fixed overflow in seven places found by mobile tests including branding presets, booking status, landscape empty states and tracker metrics. The 40 layout cases cover 20 widgets in two fixture modes, each at 320×640 with 130% text, 390×844 and 740×360. These are initial layout checks with mocked responses. They do not exercise every interaction. Separate tests cover search, reminder dismissal, plan changes, calendar holds and booking capacity.
- A Windows build produced the regular app ID despite staging defines. The Android build now selects the staging ID from the endpoint or callback as well as the Gradle flag and enforces the existing matching-origin checks. Always inspect the packaged application ID and callback before installation.

### Verification and next actions

Dart analysis of lib and test passed. The full run with DIRECT_BOOKING and STOREFRONT_SHARING enabled passed 154 tests. The 320-pixel property header needed an extra fix after removing the duplicate add button. Retain the narrow layout regression test. Flutter previews use synthetic data.

The final staging debug APK has package `com.ginata.app.ginata_app.staging`, callback `com.ginata.app.staging://login-callback`, minimum API 24 and ARMv7, ARM64 and x86-64 libraries. SHA-256 `04aae4bfe178ccda645526a3c8d111c4a7689ae4b788bb8fd1cbc8bcc81d42a7`. Verified APK v2 signature and installed on a disposable API 33 emulator. Tested cold launch, sign-in page, reset dialog and account form with keyboard. No submissions or real mail. Staging debugging only. Do not publish this APK. Windows used D for the checkout, final Flutter packages, JDK, Gradle cache, emulator, temporary files and artifacts. Using the existing D read-only Gradle dependency cache and disabling WiFiPacketStream on the emulator resolved local build and boot stalls. Gradle still reports deprecations.

Next, test the signed-in Android app with a separately provisioned synthetic login, perform physical phone and iPhone Safari checks, and profile startup and scrolling on release hardware. The saved browser session does not transfer to Android. Check the protected staging web origin before relying on the previous Pages shortcut. The remaining backend and release gates below still apply.

## Latest review · 14 December 2026 · 13:12 UTC

Both repositories are on `codex/domain-calendar-review`. [API c408a64](https://github.com/xjijou/Ginata/commit/c408a64fc297aaf3c7e617c80b7ab8001b469702) and [app 6b4df1a](https://github.com/ginataapp-debug/Ginata.application/commit/6b4df1aab37376dca56e328ca1b8fffc1bda06d2) share backend tree `7ff05006546381f586b73a3262d3e08bc7357ae3`. This entry supersedes the earlier test counts, migration guidance and debug APK hash. The review branches contain code only. Neither hosted environment has received this update.

### Fixes and local verification

- All 200 backend tests passed on the private review checkout with warnings treated as errors. No warnings or skips were reported. The five focused checks also passed with the extra owner-history assertions on SQLite and PostgreSQL.

- The approval dialog now offers an unchecked option to include the private check-in form when the matching API reports that delivery is configured. The original submission ID is bound to the confirmation job. No private URL is stored in the job or returned in the inbox. Synthetic email tests covered duplicate approvals, disabled or wrong-environment configuration, expired, submitted and revoked forms, changed recipients and cancellation. Actual Gmail delivery remains untested.
- The former platform test expected a fresh check-in form after checkout. The new privacy rule closes the guest link at checkout, consistent with the sharing button on active stays. The updated test checks that the link works during the stay and closes after checkout. The owner retains submitted information and can still review it. Verify this change with operations before release.
- Replaced deprecated UTC defaults while retaining naive UTC database values. Migrated FastAPI lifecycle and Pydantic configuration, added the modern Starlette test transport and made Python test warnings fail the run. Updated pdfx to 2.11.1. The previous Android Kotlin plugin warning disappeared. Retained the compatible Gradle settings after the built-in Kotlin trial failed with the current app_links and Flutter plugins. A future toolchain upgrade still needs coordinated testing.
- Flutter analysis was clean. The feature build passed 113 tests. Defaults passed 112 with one storefront test skipped by design. Node passed 14 tests. Chromium passed guest flow checks at 320, 390, 768 and 1280 pixels. Separate local Chromium sign-ins reached owner onboarding and the assigned cleaner workspace. The web build and generated staging gate passed. The staging debug APK passed signature, package, callback and staging URL checks. SHA-256 `62c4a66980fd9aa0fdb95f4dc14cb382537f8e1f5553bc4ad1ce8dc6ab1e47c9`. It was not distributed or installed on hardware.
- Local STARTTLS acceptance passed on both SQLite and PostgreSQL, covering invitations, cleaner-only alerts, readiness, private replies, viewer restrictions and cross-organization denial. The new PostgreSQL recovery drill restored 52 tables, a synthetic property, an expense and the mail-to-form relationship. This does not verify managed backups, uploaded files or a production restore.
- All 15 read-only routing checks passed. Staging Render still reports `cbd73a1` and Google disabled. The browser challenge returned 401. Hosted owner and staff sign-ins remain blocked without the Preview secret and synthetic credentials. Gmail settings were not changed. Brevo remains deferred.

### Exact next steps

1. QA should provision Preview and synthetic staging credentials in a secure environment. Establish baseline sign-in, verification, reset and staff invitation delivery with staging-only inboxes. Do not enable outbound jobs without checking pending recipients first.
2. After approval, the database owner should verify a restorable backup, check the migration history and apply the missing [nullable guest form reference](https://github.com/xjijou/Ginata/blob/codex/domain-calendar-review/backend/migrations/20261214_booking_form_delivery.sql) before the API. It ran twice on local PostgreSQL. Existing jobs retain a null reference. Never rerun the staging baseline or role scripts.
3. Preserve the staging launcher and limited database role. Deploy API first, confirm readiness and existing bookings, then deploy web and Android. Follow the [approval and mail contract](direct-booking.md) for explicit staging opt-in. Verify one delivery, retries, cancellation, checkout and correction with real test inboxes. Roll back by pausing booking mail and restoring compatible builds. Keep the nullable column.
4. The live acceptance checklist in section 3 and backlog in section 4 remain open. Prioritize physical devices, staff roles, independent calendar imports, payment reconciliation and recovery, then review invitations and moderation. No production release recommendation.

### Repeat the warning and recovery checks

Use Python 3.12 and an isolated environment from the repository root. Set GINATA_TEST_POSTGRES_URL to a disposable local postgresql+psycopg database named ginata_test with explicit 127.0.0.1, port and username. The restore drill requires PostgreSQL client utilities and permission to create local databases. It uses two random temporary database names.

```sh
python -m pip install './backend[test]'
python -m pytest -W error -q backend/tests
python -W error -m backend.tests.manual.staff_starttls_acceptance
python -W error -m backend.scripts.rehearse_restore
```

## Earlier session evidence · 14 December 2026 UTC

Both repositories use `codex/domain-calendar-review`. The private [API f36515f](https://github.com/xjijou/Ginata/commit/f36515f51abf137ca94497fe52718fd7203e87a2) and [app 4652d3a](https://github.com/ginataapp-debug/Ginata.application/commit/4652d3a0a2356c7dc6f77b76dbf94b19d9656487) have identical backend tree `232cfaf73b6d7550aaf1609df44e94882c5b79aa`. [ab9dcef](https://github.com/ginataapp-debug/Ginata.application/commit/ab9dcef4a45a2d6ba10a5858257aed66eb012cab) includes the API mirror, staging provider check, Android custom origin fix and guest search changes. The next commit removes an incorrect Host label observed on the staff sign-in dialog. No staging or production deployment, migration, customer update or Gmail configuration change was made.

### Hosted checks

- 15 read-only domain checks passed. Render reported staging revision `cbd73a1` and readiness HTTP 200. Cloudflare returned the expected HTTP 401 Basic challenge on the app, protected guest routes and deployment metadata. Staging web branch head was `7df56aa`. Its deployed build ID is unverified.
- No Preview password or synthetic hosted login was available. Google sign-in reported disabled. The staging service's directly configured variable names lacked the four Gmail keys. Linked groups and inbox delivery remain unverified. The staging client now checks the provider configuration without delaying password login. Google stays hidden when disabled or unreachable. Existing production sign-in defaults are unchanged.
- Read-only Supabase staging history shows the baseline, booking/calendar/storefront migration and two staging role migrations. Nine booking, calendar, collection and staff tables have RLS, 17 validated foreign keys and no direct CRUD grants to anon or authenticated. The generated unit flag exists. The booking migration committed twice on disposable local PostgreSQL. This does not establish production parity or prove a restore. No new migration is needed for this delta.

### Local evidence and limits

- Flutter passed 112 tests with both features enabled and 111 with one storefront test skipped under default flags. The analyzer reported no issues on a standalone rerun after a concurrent tool shutdown error.
- Local Chromium loaded the compiled staging bundle with HTTP requests routed to an isolated SQLite API fixture. The desktop owner and 390-pixel cleaner both signed in and fetched their own session. The owner reached onboarding with dashboard data. The cleaner reached My work today with only Garden House assigned. The confirmation showed Name for both roles. The disabled Google option was hidden. The two-home storefront fit all four tested widths. These browser checks used a temporary harness. They did not exercise hosted auth, email verification, real devices or the complete journey through the UI.

- Private backend suite passed 197 tests without skips, including the SQLite and PostgreSQL booking tests. Python reported 4,173 warnings. The new signed API scenario uses a synthetic premium organization with test verification settings. It signs in the owner and invited cleaner, publishes two homes, submits a guest request, retries approval, checks availability, reuses and submits one private form, records payment and expense, checks in and out, completes one cleaning checklist and revokes access. Pending requests contributed zero booked revenue. The approved KES 27,000 stay had KES 10,000 collected, KES 17,000 outstanding and KES 9,499.75 cash after a KES 500.25 expense.
- Existing tests cover partial calendar releases, import conflicts, competing writes, tenant access, admin grants, cancellation, suspension, audit and expense export. The new gallery test excludes private, unrelated and non-property assets. The starter review message now asks for honest feedback without claiming the host already reviewed the guest. Existing saved templates are untouched. Expiring invitations, review submission, moderation and publication consent remain open.
- Storefront filters cover location, budget, capacity and available dates. Selected dates and party size now reach the direct booking form, which still requires a fresh quote. All 14 Node tests passed. Local Chromium guest tests passed at 320, 390, 768 and 1280 pixels with simulated quote conflicts, lost responses and idempotent retries.

- Staging web compiled and the generated Worker passed `node frontend/scripts/check-staging-domain.mjs`. The Android staging script previously allowed the custom origin but Gradle rejected it. Both now accept the exact staging domain. The debug build passed the package, callback and Android signature checks. SHA-256 `e26d5369209377e9ddf3e71141dca6eacef2ddf79e2a50d19592af0f1670b5ee`. No device, release certificate or upgrade verification. No APK was published.

To reproduce the isolated builds locally from the app repository, use the staging environment below. The Pages URL is a synthetic build input. These commands do not deploy.

```sh
export STAGING_WEB_ORIGIN=https://staging.ginata.co.ke
CF_PAGES_BRANCH=codex/staging-ui CF_PAGES_URL=https://abcd1234.ginata-application.pages.dev bash frontend/scripts/build_staging.sh
node frontend/scripts/check-staging-domain.mjs
CHROMIUM=/usr/bin/chromium python frontend/scripts/guest-flow.py
bash frontend/scripts/build_staging_android.sh
```

### Next owners

1. QA and the staging owner should provide the Preview password and a verified synthetic account through the company secret manager. Keep the browser challenge and email verification enabled. Validate the deployed baseline, then record build IDs and repeat section 3 on the approved staging candidate. Never put credentials in Git or chat.
2. The release developer must obtain approval before deployment. Port the API changes first, preserving the staging launcher and roles. Verify readiness, auth, photos and booking settings. Only then port the app, verify the deployment metadata, test fresh and existing sessions and exercise the full two-owner and staff checklist. Keep main isolated.
3. QA still needs inbox verification and reset, real calendar imports, live guest links and staff alerts, manager and viewer checks, admin and payment sandbox reconciliation, device installation and upgrade, Safari, and backup restore evidence. The product work in section 4 remains open. Keep Brevo deferred.

## 1. Open the right code

| Purpose | Web and Android · ginataapp-debug/Ginata.application | API · xjijou/Ginata |
|---|---|---|
| Develop and review | [codex/domain-calendar-review](https://github.com/ginataapp-debug/Ginata.application/tree/codex/domain-calendar-review) | [codex/domain-calendar-review](https://github.com/xjijou/Ginata/tree/codex/domain-calendar-review) |
| Deploy to isolated test services | [codex/staging-ui](https://github.com/ginataapp-debug/Ginata.application/tree/codex/staging-ui) · Pages ginata-application | [codex/staging-ui](https://github.com/xjijou/Ginata/tree/codex/staging-ui) · Render ginata-staging-api |
| Live customers | main · Pages app revision 3fe0f9d | main · Render ginata-backend 1e77301 |

Compare both checkouts with `git rev-parse HEAD:backend` after each backend change. Documentation commits may be newer than the deployed build. Both main branches can deploy automatically. Start on the review pair, never on an old calendar branch. Thirteen domain and calendar merge conflicts were reconciled. Historical PRs overlap. Do not merge them in sequence.

- **Production** has the primary domain, old address redirects, individual property pages, existing staff and admin tools. [Host app](https://ginata.co.ke/app/) · [Admin](https://ginata.co.ke/admin).
- **Staging** has the redesigned calendar and More menu, partial date releases, multi-home storefronts, guest requests and updated host screens. It uses a distinct database and runtime. The combined review build also contains production domain compatibility changes. It has not been promoted as a whole.
- **Reference material** includes the [calendar scenarios](https://github.com/ginataapp-debug/Ginata.application/blob/codex/domain-calendar-review/docs/calendar-sharing.md), [booking contract](https://github.com/ginataapp-debug/Ginata.application/blob/codex/domain-calendar-review/docs/direct-booking.md), [release procedures](https://github.com/ginataapp-debug/Ginata.application/blob/codex/domain-calendar-review/docs/main-developer-release.md) and [product roadmap](https://github.com/ginataapp-debug/Ginata.application/blob/codex/domain-calendar-review/docs/ginata-product-roadmap.md). Older status notes are historical.

## 2. First session on staging

- [ ] **Owner and QA.** Open [staging](https://staging.ginata.co.ke/app/) in a private window. Use browser username `tester` and the Preview password from the owner via the company password manager. The browser prompt is separate from Ginata login. Use only synthetic accounts and test inboxes. Never copy production data, secrets, OTPs or private guest links into the handoff.
- [ ] **Backend developer.** The staging API is ready but reports Google disabled. Independent staging Gmail configuration was missing at the last Render check. Use staging-only GMAIL_CLIENT_ID, GMAIL_CLIENT_SECRET, GMAIL_REFRESH_TOKEN and GMAIL_FROM_EMAIL in Render. Keep verification required. Verify controlled delivery, resend, expiration, password reset and staff invitation. If enabling Google, configure the staging Supabase project and allow https://staging.ginata.co.ke/app/ there only. Production Google is configured, but an actual sign-in after the domain change remains unverified.
- [ ] **Release developer.** Port the reviewed changes to staging while preserving its dedicated role, origin and launcher. Deploy the staging API first and check /staging/ready. Then deploy the web staging branch. Keep Google and Gmail production settings unchanged. Never merge staging_entry.py into the production launcher. Recheck the API origin in the built app, the feature switches and the actual commit at /deployment.json after browser authentication.
- [ ] **Cloudflare owner.** No further staging DNS edits are needed. Check Preview fail-closed settings and restrict historical previews to trusted testers. The domain password does not protect the direct API. Public DNS still returned NXDOMAIN for www.ginata.co.ke. Add www under ginata-application → Custom domains, then verify it forwards /app/?mode=signup to the apex with its query intact. Submit https://ginata.co.ke/sitemap.xml in Search Console. Keep the existing root and staging records.

## 3. Acceptance checklist before a customer release

Use two unrelated owners, two homes, a manager, cleaner, viewer, guest and separate Super Admin. Record build IDs, timestamp, role, expected and observed result for each failure.

- [ ] **Sharing and booking.** Publish one signed listing and one two-home storefront. Verify photos, guest limits, dates, price, filters, WhatsApp preview and revocation. Quote and request a stay. Verify owner inbox, decline, expiry, approval and duplicate submissions. Race two approvals and a manual block for the last unit. Expect one valid reservation, correct totals and no duplicate form or turnover.
- [ ] **Calendar.** Test one night, month boundaries, 18–20 inclusive with the 21st free, full unblock, middle-night release and imported holds. Refresh web and phone. Confirm the guest page, iCal and host views agree even under filters.
- [ ] **Guest and team.** Check a private form is created or reused, can be shared and submitted, and corrections stay with the right guest. Verify staff invite, separate phone login, assigned properties only, manager assignment, My work today, task replies and revocation. Test booking edits and cancellation, checkout, due time before next arrival, overdue alerts, readiness and maintenance escalation. Record missing behavior as development work.
- [ ] **Admin and finance.** Verify tenant separation, plan limits, upgrades, cancellation, reactivation, session revocation and audit history. A disabled staff member must stay disabled. Reconcile collected and pending balances, expenses, refunds, invoices, receipts and exports. Use sandbox payment cases only. Check duplicate callbacks, failed payments and recovery after restart.
- [ ] **Mobile and web.** Test 320-pixel phones, larger phones, tablet, desktop, iPhone Safari and Android hardware. Check broken property characters, counts, all themes, chart contrast, keyboard, safe areas, text scaling, focus, profile photos, Brand Studio, guest templates versus staff messages, refresh on resume and failed-network retries. Verify a real signed listing and production Google login with approved accounts.
- [ ] **Distribution.** The latest published artifacts found were v1.0.2 ARM64 and universal APKs. They do not establish coverage of the new candidate. Validate privacy, deletion and Play Data Safety, signing continuity, install and upgrade on device, then publish approved artifacts following [Android release instructions](https://github.com/ginataapp-debug/Ginata.application/blob/codex/domain-calendar-review/docs/android-release.md).

## 4. Product backlog beyond release verification

These items still need implementation or evidence of completion. Check existing behavior first.

1. One expiring review invitation per completed stay, rating and optional comment, duplicate prevention, host history, moderation and consent before public display.
2. Host-controlled check-in delivery and cancellation, arrival, departure, balance, verified payment receipt and subscription reminders. Add delivery history, retry controls, duplicate protection and failure handling. Review queued test recipients before enabling any mail jobs.
3. Manager delegation, approvals, staffing history, escalation for overdue tasks, browser notifications and clear exception ownership.
4. Unit-specific holds and transfers with inventory locks, price and ledger checks. Validate Google Forms and iCal with isolated data.
5. Property expense attachments, recurring costs, staff reimbursements and approvals, profitability reporting and export reconciliation. Validate subscription entitlements on the server.
6. Finish device and accessibility polish, onboarding guidance, updated host and staff documentation and current marketing screenshots. The advertisement remains paused.

## 5. Verification and release order

From the web review checkout with dependencies installed, use Node 24 and the project Flutter SDK. Point GINATA_TEST_POSTGRES_URL only at disposable localhost PostgreSQL named ginata_test. Confirm the database tests run without skips.

```sh
node frontend/scripts/verify-domains.mjs
node --test frontend/scripts/*.test.mjs
python -m pytest -q backend/tests
cd frontend
flutter analyze
flutter test --dart-define=DIRECT_BOOKING=true --dart-define=STOREFRONT_SHARING=true
```

The latest read-only check passed 15 assertions for routing, HTTPS responses, crawler files, the password challenge, API readiness and origin isolation. Earlier combined tests passed 193 backend, 111 Flutter and 13 Node checks. Both web builds compiled. Python emitted deprecation warnings. Signed-in live tests and device checks are separate.

1. Resolve staging failures and document results. Obtain approval for the feature release. Verify backup restore in isolation and compare migration history. Review [the booking migration](https://github.com/xjijou/Ginata/blob/codex/domain-calendar-review/backend/migrations/20261213_booking_calendar_storefront.sql). Apply only missing approved additions. Do not rerun the staff migration or copy staging roles, baselines or test seeds.
2. Release the private Render backend first with new intake and booking mail disabled. Verify health, login, staff and existing listings. Then publish matching Pages and Worker code. Coordinate DIRECT_BOOKING_ENABLED on Render with DIRECT_BOOKING in the app and Worker. Match STOREFRONT_SHARING across all three. Enable only an approved pilot after smoke tests.
3. On regression, pause new intake, retain pending requests, roll the web and API back to compatible verified revisions, preserve reservations and audit history, then retest. Avoid destructive schema rollback.
4. At session end update this file on GitHub with the branch, commit, deployment, test results, unresolved issues, next owner and next action. Append evidence without secrets. Keep the main handoff link stable.
