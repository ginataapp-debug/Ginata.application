# Ginata development handoff

**Latest on 14 December 2026** — [Signed-in Android results, staging deployments, remaining checks and release gates](domain-calendar-status.md). Render e602f07 and Cloudflare Pages 74cfcc4 are live on staging. Android Premium checks passed for the property layout. Signed-in browser and multi-user acceptance are still open. Production remains unchanged. This supersedes earlier deployment instructions below.

**Start with the [14 December developer handoff and remaining work](domain-calendar-status.md).** It supersedes older branch and deployment instructions.

## 14 December 2026 · Staging integration

Read the [staging checkpoint](staging-handoff.md) first. The earlier database readiness blocker is resolved. Keep production unchanged. The owner bought ginata.co.ke and wants DNS work later. No domain, mail sender, production configuration or release changes were made during this checkpoint.

Use ginata-staging-api for the browser preview. The separate ginata-staging-1214 service was used for an isolated booking rehearsal and is now suspended. Both services use the same staging database. Do not treat them as independent data stores. Do not enable outbound mail or repeat seed jobs.

## Start here · staging only

[Latest status, fixes, UI previews, Cloudflare and Brevo instructions](staging-handoff.md). Both staging branches are codex/staging-ui. Resolve the Render database readiness check first. Keep production unchanged.

## Release integration · 13 December 2026 · review only

Start from codex/release-integration-1213 based on 5adcf51. Read the [release checkpoint](release-checkpoint-1213.md) and [full checklist](main-developer-release.md). Private [PR #3](https://github.com/xjijou/Ginata/pull/3) targets auto-deploying main. No promotion before approval. No production settings, database or release changes.

- The combined backend and private dd44225 had identical tree 373201caae66afb4a778115a903077c8e075136b. Public #13 added an Android rehearsal note preserved below. Public 4fc7608 and private d8f6b33 share backend tree e8eb1b84feaafc4500cd992071177d57cfa50f6e.
- Added owner inbox pages, historical decisions and provider status, branded booking mail, guest receipt privacy, server and edge storefront controls, sitemap and robots files. Live Pages served HTML at both crawler URLs.
- STOREFRONT_SHARING must match on Render, Worker and client builds. Default off. Revocation remains available during a pause. Individual links are separate.

## Start here · Combined release candidate

[Lead developer instructions, rollout and acceptance checklist](main-developer-release.md). The combined review includes the booking backend, calendar, sharing, Android form and timeout fixes. Earlier access and feature statuses below are historical. Production deployment remains unverified.

## Premium device and booking rehearsal · 13 December 2026

Frontend review [#13](https://github.com/ginataapp-debug/Ginata.application/pull/13) uses codex/android-form-network-fixes from 2e3b9b5. Private draft [#3](https://github.com/xjijou/Ginata/pull/3) is dd44225, matching the backend in f6ad23f. No production deploy, migration, customer data change or live email send was part of this rehearsal.

- Render and Supabase exposed production only. The isolated staging server ran FastAPI with startup initialization disabled and PostgreSQL 17.11 on loopback. A local-only Android 13 x86-64 build connected via adb reverse. Staging used disposable Premium owner, staff, viewer, second owner and guest fixtures. The public APK uses production HTTPS. Keep the loopback test build private.
- The owner session survived a restart and displayed one property and the accepted three-night KES 27,000 reservation. Staff saw one assigned home and a turnover locked until checkout, started a separate task, read the owner message, replied, completed the task and signed out. The viewer saw the assigned home without work controls. The database showed two task messages and done status. Viewer message access returned 403.
- Two public requests were each submitted twice. The owner accepted one and declined one, yielding one reservation. Staff and viewer received 403 on the inbox, decisions, listing settings and admin dashboard. A second owner received 404 on both decisions. The booking mail worker generated six correctly addressed messages with the right references, one attempt each, through a captured Gmail API transport. This covers deduplication and routing. Real provider delivery and hosted staging remain open.
- The emulator revealed that the paid-plan reminder promised renewal even when auto-renew was off. The review fix distinguishes expiry from renewal and shows the date instead of rounding the remaining days down. All 83 Flutter tests passed, including the reminder regression.
- Android distribution has two signing histories. Version 1.0.3 build 5 was present on secondary profiles of a test phone with a different signer from the published 1.0.2 build 4. Restoring the installed package on the active profile worked without uninstalling anything. Check version code and certificate before updates. Preserve both keys and do not publish one as an in-place upgrade for both groups.
- Private upgrade rehearsal on Android 13 reproduced both VERSION_DOWNGRADE and UPDATE_INCOMPATIBLE. Installed the phone's 1.0.3 build 5 package on emulator profiles 0 and 10 and upgraded in place to 1.0.4 build 6 with the matching older key. Both profiles remained installed and the offline cold launch reached sign-in. Signature, cleartext disabled and native libraries for ARMv7, ARM64 and x86-64 checked. This local candidate targets production HTTPS and was neither published nor installed on the phone. It cannot update the public 1.0.2 signer. SHA-256 697d9be4ea57a8f97da8e56600f50b1f4f6a751eb7a809a77bedd945da8a47c7.
- Next, rehearse with an isolated managed staging instance and approved recipient mailbox. Recheck role grants and provider failure handling before any promotion. Keep production on the previous rollback points. Run flutter test --no-pub from frontend to repeat the client suite.

## Android emulator and backend deployment review · 13 December 2026

- The published universal APK v1.0.2 build 4 matches SHA-256 0743b670e91649b0bedbb7830f5864d9882f994f0e3f441ed484fab9bdb368e6. It installed and cold-started on Android 13 API 33 x86-64 (Pixel 4 profile). Checked empty sign-in, signup switching, offline sign-in, reset email validation and a second cold start. An empty sign-in incorrectly showed email and password errors on signup's name and email fields.
- The frontend review branch codex/android-form-network-fixes starts at 2e3b9b5. Switching modes rebuilds form field state. Offline login gives a connection message. API requests and uploads now time out after 60 seconds including the wait for headers. Regression tests reproduced both stalled requests before the change. All 82 Flutter tests passed. An x86-64 test build with the same signing certificate installed over the published APK on the emulator. Repeating the sign-in validation and switching to signup showed clean fields. The reset email validation and keyboard remained reachable on the released build. The published APK and website remain at their prior releases.
- [Private deployment draft #3](https://github.com/xjijou/Ginata/pull/3) is at dd44225 on codex/deploy-booking-f6ad23f. Private main 599407e and public main 2e3b9b5 had identical backend, migration, requirements, Procfile and schema files. The draft matches the complete backend at public review f6ad23f. Its matching Pages and Flutter work stays on codex/booking-backend-review. Local backend tests passed 175 with seven PostgreSQL cases skipped, then all 14 focused cases passed on SQLite and PostgreSQL 17.11. The migration applied twice on the private baseline ORM schema. Seven new tables have RLS and deny direct client reads. The standalone supabase_schema.sql is outdated and lacks host_users. Use a deployment-compatible baseline for staging.
- Next, the backend maintainer should run python -m pytest -q backend/tests/test_booking_review.py with GINATA_TEST_POSTGRES_URL pointing to a disposable local ginata_test database. Verify the staging API role, intake and email controls, and rollback plan in the draft. The Supabase Preview check was skipped. No production deployment, data writes or migrations occurred. Physical ARM devices and signed-in flows still need device coverage against an isolated workspace. The previous release checkpoint lists the production rollback revisions.

## Booking backend and storefront review · 13 December 2026

Review branch `codex/booking-backend-review` starts at `3092bf0281569cc1c9b76fd524230b8b0b987e94`. The mirror base and public main at `2e3b9b5` share backend tree `0034bb095563b80df6aeecc5fdd572084a12a01d`. Render reported live deployment `dep-dcf7kkvf3r2c7380987g` at private commit `599407ed512c1f4bcaf0f6c29548eea2bbe769e6`. Supabase reported `20261213104701_ginata_staff_workspace_and_generated_unit`. GitHub still restricts access to the private repo, so the mirror cannot establish a byte-for-byte match with the deployed backend. This review applied no production migrations and made no production writes.

### Implemented in the review branch

- Owners can release part of a manual calendar block in one transaction. The API takes inclusive `start_date`, exclusive `end_date`, `expected_start_date`, `expected_end_date`, and the `Idempotency-Key` header. It preserves the retained iCal UID and returns the current operation's `remaining_blocks`. The app offers **Choose nights** when the server advertises support, and retries the same operation after a lost response. Channel imports remain read-only in the app.
- Manual booking create, edit, confirm and cancel, block create and removal, property edits, imported feed writes and request approval serialize on the property row in PostgreSQL. Existing manual booking overrides still require a reason. Host blocks and guest requests use strict conflict checks. Imported feed data remains authoritative, so a feed arriving after a confirmed local booking can still report an overlap for the owner to resolve.
- A signed listing can quote and accept an owner-reviewed request. Quotes last 15 minutes and requests expire after 24 hours or at the 15:00 Africa/Nairobi arrival cutoff, whichever comes first. Approval rechecks price and eligible inventory, then saves a confirmed unpaid reservation, private guest form, staff turnover and decision together. Pending requests leave inventory unchanged. Retries return the original receipt or decision. The owner's inbox has an upper bound of 100 rows per status.
- Share homes can publish selected active properties to one storefront link. The owner explicitly confirms publication. The ordered collection stores a token digest. The owner receives the link on creation and can revoke it in **Manage storefront links**. Unpublishing a member revokes its existing storefronts. Pages proxies `/host/*` without caching and uses only public listing fields and links. Previously issued individual signed listing URLs keep working.
- Booking email uses a durable outbox. Gmail HTTPS is the booking default, with optional Brevo HTTPS for booking email only. A 429 or a connection failure before sending retries the same event with backoff. A timeout after sending, a provider 5xx or a worker interrupted during delivery leaves an event for reconciliation. Do not reset `uncertain` events until provider delivery has been checked using the opaque event ID or Gmail Message-ID. Verification, password resets and staff invitations continue to use the existing mail configuration. Acceptance emails carry a reference and no form token, staff contact or access instructions.

### Verification

- `GINATA_TEST_POSTGRES_URL=<loopback ginata_test DSN> python -m pytest -q -n 3 backend/tests --disable-warnings` passed **182 tests**, including 14 review tests run across SQLite and PostgreSQL 17. Coverage includes split, trim, whole release, iCal UID stability and checkout boundaries, concurrent approval and host block races, imported holds, tenant isolation, duplicate requests and decisions, rollback after an injected inbox/outbox failure, and mocked Brevo retry and timeout behavior.
- Applied [the additive migration](../backend/migrations/20261213_booking_calendar_storefront.sql) twice to each of two disposable PostgreSQL 17 databases initialized from the original ORM baseline. One database contained a synthetic legacy unit. RLS was enabled on all seven tables, both `anon` and `authenticated` lacked direct access, and the old unit retained its capacity and generated flag.
- Ran the actual FastAPI process on the migrated PostgreSQL database with `SKIP_DATABASE_INITIALIZATION=true`. The Pages Worker exercised the signed listing, quote, duplicate request, approval, unpaid reservation, storefront and next-read revocation using local HTTP and synthetic guests. Verified the existing staff STARTTLS harness with isolated mail and no external delivery.
- The pre-existing Flutter suite passed **92 tests**. An additional **seven focused Flutter tests** passed with `DIRECT_BOOKING` and `STOREFRONT_SHARING` enabled. They cover the partial release retry, storefront publication consent, whole hold removal, and owner decision paths. Flutter analysis found nine pre-existing informational lints. All **seven Worker tests** passed, and the Flutter release web build succeeded with both frontend flags enabled and a loopback API origin.

### Staging, deployment and rollback

1. When private access is granted, fetch the private deployed SHA and current `main`. Compare `git rev-parse 599407ed512c1f4bcaf0f6c29548eea2bbe769e6:backend/app` with the mirror tree above, then compare migrations, schema and requirements separately. Port the reviewed backend changes to a branch from the private deployed-compatible baseline and open a draft deployment PR. Keep Gmail HTTPS, the signup cutoff, media storage, iCal, staff migrations and startup bypass in the private application.
2. Apply the new additive SQL to isolated PostgreSQL using the migration owner and verify the API connection role can read and write the new tables. Check existing indexes, connection headroom, backups and recovery. Do not reapply the recorded production staff migration or modify legacy unit capacities.
3. Deploy the reconciled API to isolated staging. Set `APP_URL`, `PUBLIC_LISTING_BASE_URL`, `PUBLIC_API_BASE_URL` and CORS to the staging app and API. Enable `DIRECT_BOOKING_ENABLED=true` for the API and `DIRECT_BOOKING=true` in both the Pages build and Worker runtime. Set `GINATA_API_ORIGIN` to staging in both contexts. Set `STOREFRONT_SHARING=true` in the Pages build. Publish one synthetic booking listing and two synthetic storefront members. Test restricted staff, imported calendars, two concurrent approvers and revoked links.
4. Keep `BOOKING_MAIL_ENABLED=false` during ordinary staging tests. Enable it for designated test recipients only. Leave `BOOKING_EMAIL_PROVIDER=gmail` for Gmail HTTPS or opt in to Brevo with `BOOKING_EMAIL_PROVIDER=brevo`, `BREVO_API_KEY`, and `BREVO_FROM_EMAIL` on the server. Verify the Brevo sender/domain and DKIM/DMARC first. Verify Gmail signup, reset and invites separately. No live Gmail, Brevo, externally hosted staging, physical-phone or provider credential checks were performed in this review.
5. Before public intake enable server-verified abuse controls such as Turnstile and edge limits. The current API limiter is process-local, limits by listing and the trusted server-provided client address, and does not trust client-supplied IP headers. Confirm the owner-approved public copy and media, consent, retention and erasure requirements, and Render/Pages log redaction for signed paths. Keep the public pilot off until those checks and release approval.
6. After approval, take a recovery point and deploy additive schema, then Render, then the matching Pages assets. For rollback stop new intake and disable the frontend flags before reverting Pages and, if needed, the API. Resolve pending requests through the compatible owner inbox before removing it. Preserve the new tables and decisions. If booking mail alone regresses, pause its worker, reconcile ambiguous events, and switch only booking mail back to Gmail.

## Backend access checkpoint · 13 December 2026

The backend developer reports that Render is live on xjijou/Ginata commit `599407ed512c1f4bcaf0f6c29548eea2bbe769e6` and Supabase records `20261213104701_ginata_staff_workspace_and_generated_unit`. Only production resources were visible. Do not reapply the staff migration. This was a read-only check.

The GitHub connector here lists only ginataapp-debug. The private commit cannot be read yet. For immediate local development use a separate review branch from Ginata.application commit `3092bf0` and follow [the backend checklist](calendar-sharing.md). Use disposable local databases and mock email. Keep private code, credentials and production data out of this repository. The prior handoff identifies a mirror. We verified only that the shared backend/app tree matches shared main at 2e3b9b5.

After access is restored, compare `git rev-parse 599407ed512c1f4bcaf0f6c29548eea2bbe769e6:backend/app` in the private checkout to `0034bb095563b80df6aeecc5fdd572084a12a01d`. Compare migrations, dependencies and subsequent private main changes separately. Reconcile any differences before porting the reviewed changes to a private branch. Staging, new migrations and deployment remain pending.

## Booking form audit · 13 December 2026

[PR #12](https://github.com/ginataapp-debug/Ginata.application/pull/12) · review only, based on #11. No live writes or migrations. See [calendar and sharing instructions](calendar-sharing.md).

- Follow-up fixes cover a failed properties load, a selected home or unit disappearing, invalid amounts and overnight dates, narrow-screen clipping, and required fields that could escape validation after scrolling. New booking and edit both keep the entire form mounted. Test older walk-in stays, retry and cancellation on a phone.
- ReservationUpdate in the inspected repository omits property, guest and status changes. Existing bookings now show those fields read-only in the edit dialog. Keep using separate status actions. Backend team should compare the deployed private schema before offering any additional edits. Moving a booking needs a transactional capacity check and updates to related tasks, invoices and guest forms.
- Two backend setup failures came from independent fixtures sharing login quotas. The test fixture now isolates rate-limit state between cases. The uploads directory test uses the real app import in a fresh process with a temporary path. Production settings and limits are unchanged.
- Passed locally with 168 backend tests on temporary SQLite (3,255 warnings), 92 Flutter tests, 17 focused Flutter checks with DIRECT_BOOKING enabled, six Worker tests and the mocked Chromium guest flow at 320, 390 and 1280 pixels. Nine existing Dart informational findings, no analyzer warnings or errors. Marketing, download, privacy and account deletion pages had no horizontal overflow or local browser errors at widths 320, 390, 768 and 1280. The Pages release build passed with a placeholder API and direct booking off. Flutter mounted at `/app/` in local Chromium. External requests were blocked.
- Before release verify real owner and staff sessions, simultaneous writes against staging PostgreSQL, Gmail delivery to controlled accounts and WhatsApp handoff on physical phones. This session could not read the private Render repository. Reconcile it with this branch before enabling direct booking. No evidence here of a production deployment.

## Calendar and home sharing · 13 December 2026

[Start here for screenshots, host steps, backend tasks and release checks](calendar-sharing.md). Branch `codex/calendar-sharing` builds on PR #11. Review only. Fixes inclusive block selection, conflict refresh and misleading availability after failed property reads. Adds searchable More and multi-home sharing via individual links. Partial release, one public collection URL and direct booking still need backend work. Keep Gmail HTTPS enabled. Leave direct booking disabled until staging passes.

## Direct booking pilot · 13 December 2026

**Direct booking workstream** · [Shared instructions for both Codex accounts](direct-booking.md). Based on main 2e3b9b5. The request API is pending. See the release checkpoint below for existing live features.

- Review branch `codex/direct-booking` adds WhatsApp sharing and listing preview, guest photo gallery and quotes, a request form and an owner decision inbox. The request flow is disabled by default. [Phone sample](design/stay-390.png) · [Desktop sample](design/stay-1280.png).
- Local checks passed with 83 Flutter tests, four targeted Flutter tests repeated with the pilot enabled, six Worker tests, Chromium at 320/390/1280 and a web build with a placeholder API. Nine existing Dart informational findings. The six targeted capacity and existing listing backend tests passed with 189 warnings. The original capacity failures from the older branch are covered by main. No live booking requests were made.
- Next developer in xjijou/Ginata should follow the first section of [the contract](direct-booking.md). Return paired PR and test results. The guest and owner tests use fixtures until that API exists. Next web task is to verify both PRs against isolated staging with the flags documented there. Keep production unchanged until coordinated release approval.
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
