# Ginata development handoff

**Updated 13 December 2026.** Start on `ginataapp-debug/Ginata.application` → `main`. Read this checkpoint, then use the [roadmap](ginata-product-roadmap.md) for feature requirements and release checks.

## Latest checkpoint · 13 December 2026

- **Private storage passed live.** `ginata-backend` activated the owner-supplied `SUPABASE_SERVICE_ROLE_KEY` at deploy `dep-dcesq8mtlv9c73bjfkag`. A fresh gallery image (314,664 bytes), invoice PDF (1,357,858 bytes) and receipt PDF (1,356,973 bytes) each opened. A read-only Supabase query confirmed all three objects in the private `ginata-media` bucket. Render then replaced the instance at `dep-dcesrbdg1s2s738kclsg` on the same commit. The same app URLs opened and all three SHA-256 hashes matched. Anonymous document downloads and the anonymous Supabase object URL were rejected. Files lost from pre-Supabase instances still need re-export or re-upload.
- **Backend redesign is live.** [Render deploy `dep-dcestevb9u1s73c2e7q0`](https://dashboard.render.com/web/srv-dboeat0u01pc73f127i0/deploys/dep-dcestevb9u1s73c2e7q0) serves [`df3b521`](https://github.com/xjijou/Ginata/commit/df3b521052905dbf887a2ca6e8ae8de61c32ee6f). In the authorized test workspace, both PDFs embedded the uploaded logo, both previews worked, each could export two visibly distinct layouts and editable Word, the saved style reloaded, and invoice and receipt edits preserved the financial amounts. Personal photos uploaded, reloaded and were removed. The public guest listing used the main gallery photo, without exposing the private calendar token or street address. The existing plan rules for business logo upload still apply.
- **Web release is live.** [`de4c007`](https://github.com/ginataapp-debug/Ginata.application/commit/de4c0073886f967fa7d74845c3a0aa604f67864b) adds branded export choices, a darker desktop sign-in panel, grouped mobile workspace tools, the quick start guide, and automatic data loads when switching or resuming the main workspace tabs. Tabs now start loading when first opened. All 61 Flutter tests passed and the release build completed. The production browser reached the signed-in dashboard, opened Settings and advanced through the quick start guide. In the same signed-in session at phone width, More opened Workspace tools and the guide. The [production revision marker](https://ginata-application.pages.dev/deployment.json) matches the web source commit.
- **Super Admin.** The deployed [admin shortcut](https://ginata-application.pages.dev/admin) redirects to the Google admin entry. The designated owner account is active, set to `super_admin`, and bound to a Supabase identity. The live test host got HTTP 403 from the admin session endpoint. The responsive console and Manage Hosts verification already cover the interface. The owner must complete a Google sign-in to verify the real Manage Hosts list in production.
- **Staff staged for review.** The [backend draft](https://github.com/xjijou/Ginata/pull/2) and [Flutter draft](https://github.com/ginataapp-debug/Ginata.application/pull/8) contain a staff task workspace, owner scheduling and assignments, opt-in checkout turnover automation, and task conversations for the assigned staff member and owner. The staff backend suite passed 27 tests and the Flutter branch passed 62 tests. Task coverage includes unrelated staff and different workspaces, reassignment, status updates, message access, repeated checkout scheduling, rescheduling and cancellations. The SQL migration applied twice in local PostgreSQL via PGlite, with the default disabled, RLS enabled and no direct client table grants. Before rollout, verify the migration on a disposable Supabase project and review permissions across the wider host API. Then test a real staff invitation and task handoff, including the staff-only screens and conversation. The staff branch is independent of the production document release.
- **Other open acceptance.** Finish live Google Forms consent and a real response import, host-owned Airbnb and Booking.com iCal imports, signed Android APK and download integration, and the remaining [product roadmap](ginata-product-roadmap.md).

## 13 December 2026 production acceptance and handoff

Start from the repository that owns the affected live surface. Cloudflare Pages is serving [web revision b923d34](https://github.com/ginataapp-debug/Ginata.application/commit/b923d342a276968d670b4684af99866f238e697a) from `ginataapp-debug/Ginata.application` `main`. Render's `ginata-backend` uses `xjijou/Ginata` `main` at [7911d0e](https://github.com/xjijou/Ginata/commit/7911d0ebb3158b3c2d7eeced3f4f019c1e0ce7a6). The shared review branch contains this handoff and earlier in-progress product work. Use the corresponding live baseline when preparing a release.

### Verified in production

- The owner used the public signup page, received the Gmail code, verified the email and opened the dashboard. An unverified host created before the 12 December cutoff of 19:59 EAT could still sign in and use its old session. The earlier password-reset test completed with the new password accepted.
- [Ginata Admin](https://ginata-application.pages.dev/admin) redirects to the live Google entry. Against the published web build with a simulated API, the desktop shortcut checked the server session before opening, a denied session fetched no protected admin data, and a standard host saw no shortcut. The **Manage hosts** shortcut opened the searchable user list. The owner's Google sign-in and opening the real admin lists are still needed for full production acceptance.
- The test workspace has two demo properties, three gallery photos, four stays spanning draft, confirmed, checked-in and checked-out, three invoices, three receipts and two expenses. A submitted Ginata guest form is waiting for review with an in-app notification. Finance showed KES 65,000 gross, KES 6,000 collected, KES 27,300 pending and KES 5,800 in expenses during the recheck. Find the test records by their `Test ·` property names or `GINATA-TEST-` references.
- The seeded active stay appeared in a valid live iCal feed. The feed returned 404 without its token. The importer also parsed a public Google Calendar feed locally. Real Airbnb and Booking.com feed import still needs a host-controlled feed.
- The latest admin changes passed 59 Flutter tests. The portable backend suite passed 149 tests at [b5d8b14](https://github.com/xjijou/Ginata/commit/b5d8b1476ca5752744d7f4dafeb1a459f70b7c89). That test-only fix is available on `codex/portable-backend-tests`.

### Storage incident before the rollout

Before private storage was enabled, Render kept uploads and exports on its instance disk. Earlier demo photos and PDFs returned 404 after an instance change. The sample site pictures temporarily replaced the demo gallery images. The latest checkpoint above records the rollout and the completed restart test. Re-export missing documents from their original records and re-upload missing property photos from their originals.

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

## Follow-up review checkpoint

The shared review branch is `codex/ginata-handoff-fixes`, based on web release `4042584` and the Render repository's backend revision `ed26438`. The existing local `main` has independent commits. Keep it available while reviewing the shared source.

### Changes ready for review

- Desktop Settings and the phone More menu expose Appearance. Home, Estates, Calendar, Stays, Finances and Stay Tracker reload their data on tab activation and when the app resumes. Creating a booking via the app shell updates the current view. The web build checks the deployed revision and shows an update action for open tabs.
- The dashboard uses lightly layered, glass-style cards with hover and press feedback that respects reduced motion. Trial and renewal notices can be dismissed for the current period on the device. The dashboard uses high-contrast forest green for revenue and notification-style trial and renewal reminders. Subscription entries in the notifications panel open Subscription. The paid reminder appears once per billing period when the end date is within one week.
- Property sharing offers the main photo and public-facing listing details. It keeps private calendar feed URLs out of the share. Property mutation routes check the existing properties permission for staff.
- A4 invoice, payment receipt, subscription receipt, and finance PDFs use consistent layout, proportional logos, and clearer financial headings. The Android download button activates when the GitHub release contains the APK.
- The Android release requires the existing signing key for a signed package. Its release manifest disables app backup and cleartext traffic.
- The marketing site uses screenshots from the Flutter dashboard with fictional data. The website and Flutter web share Appearance on the same browser origin.

### Production evidence and rollout checks

Supabase and Render were inspected read-only. Ginata had zero platform-admin accounts, and Render had no SMTP configuration. The recovery endpoint returned HTTP 503. Successful Supabase PKCE exchanges verified part of Google sign-in. Render also recorded Google sign-in 409s. Confirm whether those involved a pending account link, a different previously linked identity, or a concurrent signup before changing account bindings. The admin sign-in form now uses the email entered by the administrator and clears an unverified admin session when server confirmation fails.

Google Forms has separate Render configuration. Its required configuration keys were present and production had one connected Google credential, zero linked form sync records, and zero imported Google responses. The Forms screen now handles browser popup restrictions and can retry a failed guest check-in load. Test linking and importing a controlled Google Form before release.

The database had RLS enabled on all 42 public tables. The browser roles had no direct table CRUD grants. Render connects using a database role with RLS bypass privileges, so API tenant and role checks protect these requests. Property permissions are enforced for mutations in this branch. Per-property staff assignment and permission checks in other workflows remain to be implemented.

Before production release, provision the intended admin and verified SMTP sender with separate authorization. Verify OTP and password reset delivery on staging and confirm web and Android Google sign-in. Obtain an Android fresh-install and upgrade check on a real device. Promote the backend before the web or Android clients. Production startup includes database initialization, so deployment was kept outside the read-only audit. The [product roadmap](ginata-product-roadmap.md) still tracks the direct booking pilot, staff operations, expense approvals, reviews, and guest payment work.

### Account linking and compact notice follow-up

Settings now starts Google account linking for a signed-in host. The callback uses its original host session and the link API, preserves the current Ginata session, and rejects a changed session. The backend serializes changes to that host and confirms the primary email only when the verified Google address matches it. Super Admin tests exercise ordinary-host denial and both configured identity checks. Local tests also exercise code-based verification and password recovery with mocked email. A configured SMTP sender and an authorized admin identity remain prerequisites for live checks.

The Pro reminder now uses two short lines with a close button. The shared glass treatment appears in the dashboard, stays, finances, Settings, and guest check-in surfaces. Hover and press motion respects the device's reduced-motion preference. The broader roadmap and live release checklist start with the [account access and recovery checklist](ginata-product-roadmap.md#account-access-and-recovery-checklist).

### Build and tests

- Flutter web and release APK builds passed. Flutter passed all 58 tests. Desktop and phone browser checks exercised Settings and Appearance. The browser test also verified fresh dashboard data on navigation, reminder dismissal, release detection, responsive marketing previews, and direct APK URL resolution with fixture data.
- The full backend suite passed 147 tests at the earlier follow-up checkpoint. Subsequent targeted tests passed for property mutation permissions, same-email Google linking, and Super Admin permission, identity and provisioning checks.
- The APK is version 1.0.3, build 5. The release APK signature and HTTPS-only manifest were checked. Install, upgrade and performance on a physical Android device remain open.
- Both GitHub repositories should point to this review branch. The local checkout uses the same branch and preserves its independent original main. The production web revision remains `4042584`. The production databases, Auth settings, users, and RLS were read only, and the review builds have not been deployed.

### Continue from a fresh chat

1. Start on the shared review branch in either GitHub repository or in the local Ginata checkout. Compare the branch revision to the implementation and release artifacts before changing files.
2. Read the account access and recovery checklist in the roadmap. Keep production read-only until the owner authorizes the admin and SMTP changes. The read-only findings above identify the missing production prerequisites.
3. Exercise the password reset and verification paths and the two Google flows in staging with test identities. Record exact pass counts, APK version and signature, and evidence for each live check after authorization.
4. Sync the same reviewed commit to both GitHub repositories. Advance the backend release before promoting the web and Android clients. Keep the roadmap and this handoff current with test results and the first unfinished task.

## Production follow-up

- [x] Provision the authorised Google-linked owner as the sole Super Admin. Verified the database role and audit record. Expired the account's prior Ginata sessions so the owner signs in again with Google.
- [ ] Owner signs in to the host app with Google, then opens the Super Admin console in the same browser. Verify Users & Staff and Organisations load. Use a test organisation for any suspend and reactivate acceptance check.
- [x] Enable production Gmail API delivery for verification and password reset. Both flows were verified live.
- [x] Require email verification for new signups with a fixed cutoff. Verify signup and confirm older hosts still have access.
- [ ] Verify the animated tree startup on a physical Android device. The mobile PDF, Estates, metrics, More tools redesign and new-host setup tour are tracked in the roadmap.

### Direct admin access and transactional email

- Admins start at [the Ginata admin page](https://ginata-application.pages.dev/admin) and choose **Continue with Google** on that page. Ginata keeps the admin destination through the canonical Google callback. The backend accepts an admin exchange only for an existing, active, verified Super Admin with the linked Google identity.
- The active provider is Gmail API over HTTPS. See the [backend runbook](https://github.com/xjijou/Ginata/blob/main/docs/ginata-gmail-render.md) for credential rotation and delivery checks.
