# Ginata staging handoff · 13 December 2026

**Current checkpoint** — [Ginata 1.0.0 release status and remaining acceptance checks](release-1.0.0.md). This supersedes the deployment and test status below.

**Latest on 14 December 2026** — [Signed-in Android results, staging deployments, remaining checks and release gates](domain-calendar-status.md). Render e602f07 and Cloudflare Pages 74cfcc4 are live on staging. Android Premium checks passed for the property layout. Signed-in browser and multi-user acceptance are still open. Production remains unchanged. This supersedes earlier deployment instructions below.

**14 December update.** Preview password configuration resolved in 78453f7. Anonymous requests now trigger the staging sign-in prompt. Signed-in testing remains pending.

**Start with the [14 December release and domain checklist](domain-calendar-status.md).** It supersedes older branch and deployment instructions.

## 14 December · DNS active and staging API deployed

This entry supersedes the review-only status below. Cloudflare nameservers aurora and troy now answer. The apex already serves production revision 2e3b9b5. No production settings or code changed in this rollout. DNS checks found no staging, app, admin, api or www host and no apex MX or TXT or DMARC record. Brevo still listed no domains.

- Render ginata-staging-api is live on cbd73a1 (dep-dcfsnh0473hc73doc1ig). Staging readiness returned 200. Preview login preflight returned 200. The custom origin is prepared but remains off until Pages routing is ready. Do not switch Render yet.
- The web branch includes 9758c0d with the default preview origin preserved. Cloudflare Pages reported success and /deployment.json confirmed bdb2d0c. This documentation commit skips deployment. Configure the preview password and custom domain before activating the custom origin. Do not add a standalone CNAME to production. Keep using synthetic data.
- Production issue for the release owner. OPTIONS /api/v1/auth/login with POST and content-type on ginata-backend.onrender.com returned 400 for https://ginata.co.ke and 200 for https://ginata-application.pages.dev. Use the existing Pages address for host login. Before advertising the new login, decide on one canonical app origin, explicitly allow it on the production API and OAuth redirects, build for it and retest login, reset and sharing. Do not use wildcard CORS. [Backend review candidate d687836](https://github.com/xjijou/Ginata/commit/d68783697b9b18dde914ca71a46ac202ec05dda2) adds only the HTTPS apex to production CORS. The local preflight regression test passed. This is NOT deployed and does not address Google OAuth. Verify the callback stays on the initiating origin for PKCE and update the Supabase allowlist before launch.
- Waiting on Cloudflare dashboard access for branch routing and preview secret, Brevo domain registration and independent staging Gmail credentials. No live mail sent. The Android build and signed-in end-to-end tests remain pending.

## 14 December · Custom staging domain prepared, awaiting DNS

**Review only.** No provider settings, migrations or live deployments changed in this step. Review branch `codex/staging-domain-1214` in both repositories targets **codex/staging-ui only**. [Private API change](https://github.com/xjijou/Ginata/commit/cbd73a1774ce7afe63b58c88e5b3e14f4758ac09). The app build and API each support one selected staging origin. The new domain is opt-in. Never merge the staging launcher to main.

- The owner saved Cloudflare nameservers. Google and Cloudflare resolvers still returned SERVFAIL with REFUSED from the old authorities. Recheck NS for ginata.co.ke against the two assigned names and wait for Active in Cloudflare. If unchanged after 24 hours, check registrar delegation and DNSSEC with registrar support. Do not add nameservers as ordinary zone records.
- Live preview shell was public (200 with noindex). Staging readiness returned 200. Login preflight accepted the Pages branch alias and rejected both the planned custom origin and production. Continue with synthetic records only. Supabase staging reported healthy. Brevo listed zero domains.
- Local checks passed for a release Flutter web build using the custom origin and synthetic Pages branch metadata, the generated Worker gate (node frontend/scripts/check-staging-domain.mjs), 10 Node tests, and two isolated API configuration tests (python -m unittest test_staging_origin). No real inbox, Android installation or custom-domain traffic tested.

### Coordinated cutover after DNS activation

1. Confirm Cloudflare Pages project ginata-application still builds codex/staging-ui as a preview. Set a random 32–128 character printable ASCII STAGING_PASSWORD without spaces in preview secrets only. Limit preview builds with access to secrets to trusted code. Use the Pages custom domain workflow for staging.ginata.co.ke, targeting the **codex-staging-ui.ginata-application.pages.dev** branch alias with proxied DNS. Avoid publishing a default production target during setup. If branch routing cannot be isolated, pause. Confirm TLS and branch routing before distributing the address.
2. Schedule a short staging interruption. Review and integrate private staging changes first. Set STAGING_WEB_ORIGIN to https://staging.ginata.co.ke on ginata-staging-api only, deploy manually, verify /staging/ready and login preflight for the new origin. Confirm production origins are denied. Leave the extra service suspended.
3. Integrate web changes into codex/staging-ui and set the same STAGING_WEB_ORIGIN in Pages preview settings only. Trigger a new preview build explicitly if the skip marker suppresses it. Check /app/ returns 401 anonymously and loads for tester credentials, verify authenticated /deployment.json, then exercise sign-in, listing links, guest forms and bookings. Expect the old branch alias to stop serving this build. The password gate restricts this Worker, not direct API access or historical deployment URLs. Review Cloudflare Access for older previews.
4. Roll back by restoring the original Pages preview origin in both settings and rebuilding the previous staging revisions. Remove the custom route if necessary. Retain the preview password. Leave production, DNS for the apex and production Gmail untouched.
5. Email is separate. Configure independent Gmail credentials in Render staging for verification and reset. Keep required verification enabled. After DNS activation authenticate ginata.co.ke in Brevo using its exact records and verify the sender. Brevo currently covers booking messages only. Keep booking delivery disabled until synthetic recipients and queued jobs are reviewed. Test mail only with approved test inboxes.

## 14 December · Service inventory and isolation

### Current verified revisions

The [staging app](https://codex-staging-ui.ginata-application.pages.dev/app/) now reports 59a3666 via deployment.json. Public review [#14](https://github.com/ginataapp-debug/Ginata.application/pull/14) also includes a brace-only storefront lint fix. Private staging commit 45a33ce and Render deployment dep-dcfrac7b9u1s73cn3j00 accept the exact preview alias via STAGING_WEB_ORIGIN. Browser preflight for sign-in changed from 400 to 200. Production origin remained rejected by staging. Private deployment [#3](https://github.com/xjijou/Ginata/pull/3) at ba28544 includes the runtime fixes without the staging launcher. Its backend tree matches 59a3666 and 45a33ce at 9ce7a726408d8854ea2143200657b4e20b04d383.

Chromium loaded the live sign-in page at 320, 374, 768 and 1280 CSS pixels without page errors or horizontal scrolling. The browser confirmed API readiness. Final Dart analysis found no issues.

The connected staging signup flow returned 503 for missing Gmail configuration. No partial Browser Tester host was created. The separate isolated booking rehearsal used a disposable host without testing verification. Do not turn off required verification on the shared staging service. Configure GMAIL_CLIENT_ID, GMAIL_CLIENT_SECRET, GMAIL_REFRESH_TOKEN and GMAIL_FROM_EMAIL only with staging credentials. Test actual inbox delivery before treating auth as accepted. Booking mail is explicitly disabled in the staging launcher. Review pending synthetic jobs before any opt-in. Keep production Gmail separate. Brevo needs sender-domain authentication after the owner is ready to connect ginata.co.ke.

The merged candidate passed 111 Flutter tests with both feature switches enabled. Defaults passed 110 and skipped one. The local Python suite passed 190 with disposable PostgreSQL and SQLite, with warnings. Ten Worker and marketing tests passed. The release-mode web build used only staging origins. Seventeen targeted Flutter tests passed after the storefront lint change. This does not certify actual phones, live payment handling, independent database backups, email delivery or the remaining automation and guest-review workflows in the [release checklist](release-checkpoint-1213.md).

- The active [API readiness check](https://ginata-staging-api.onrender.com/staging/ready) returned 200. Existing staging service ginata-staging-api initially used private codex/staging-ui at 69afd6a. The [Pages staging app](https://codex-staging-ui.ginata-application.pages.dev/app/) initially reported 87de760. Check /deployment.json before testing changes. Use synthetic data only. The preview shell is publicly accessible.
- A second free Render service, ginata-staging-1214, was created because the first service inventory had shown production only. After discovering both services, the extra one was suspended to conserve shared hours. It has automatic deploys off and a separate private branch codex/isolated-staging-1214. Do not merge backend/staging.py into production. The owner-confirmed Supabase session pooler is aws-0-eu-west-1.pooler.supabase.com on 5432. The isolated entry point overrides an incorrect initial host in its DATABASE_URL. Preserve the override unless that service is retired or the stored host is corrected.
- Supabase ginata-staging uses project wadausahqqivmozsgive. Staging migration history includes 20261213181507 empty baseline, 20261213181512 booking/calendar/storefront, 20261213185324 existing server role and 20261214090201 isolated API role. The two staging login roles ginata_staging_app and ginata_stage have separate policies. Neither bypasses RLS. All 52 public tables have RLS and no direct SELECT, INSERT, UPDATE or DELETE grants to anon or authenticated. Never apply the staging baseline or roles to production.
- On the isolated service at c8f9094, a guarded in-process API rehearsal against hosted Postgres created a synthetic host and home, renamed the home, rejected excessive guests, verified a three-night KES 27,000 quote and retried submission and approval. Observed one accepted request, one reservation, one guest form and one operational task. Three staging mail events had zero attempts. Anonymous access without the staging key returned 404. A fresh deploy at d53b754 (dep-dcfr4savcj2c73e6e1q0) returned 200 for database health and retained the same counts. The seed skipped on restart. The rehearsal did not test SMTP, real provider delivery, media durability or an external signed-in browser session.
- UI work started at b30a1c5, then reconciled the parallel staging changes from 87de760. More now has shortcuts, search and expandable groups. Profile & brand owns contact and document fields. The Business profile screen retains currency, owner details, tax, logo, colours, privacy and account controls. Saving preferences no longer writes stale contact fields. Use 320 and 374 pixel phones for regression checks. Completed stays remain in history without inflating occupancy.
- The separate production revision checks showed Render 599407e and Pages 2e3b9b5. Do not merge or deploy production until approved. Roll back the UI preview using the last known good staging build 87de760 if needed. Keep staging-only credentials, test organizations, queued mail and signing artifacts out of distribution.

## GitHub Pages preview rehearsal

The codex/staging-ui branch now selects the isolated Render API automatically in the GitHub-connected Pages build. Only the exact codex-staging-ui preview alias serves this build. Preview static files and signed guest routes are public unless STAGING_PASSWORD is configured. Host data still requires authentication. Dedicated staging projects continue to require the tester password. Keep main untouched. Enabled the sharing and booking UI for this preview. Added ordered selections, search, one-time link preview and filter forwarding. 107 Flutter and 10 Worker tests passed. Verify the Pages check and revision before use.

## Latest verified checkpoint

Live **staging only** — private 69afd6a, Render dep-dcfess6q1p3s73dfdij0, /staging/ready HTTP 200. Confirmed root revision and startup initialization disabled. Repeated two-owner hosted smoke below after rollout and removed both synthetic organizations. Preserve STAGING_POOLER_HOST. Both branches share backend tree 9ce7a726408d8854ea2143200657b4e20b04d383. Final private suite 190 passed with disposable PostgreSQL and SQLite. Public ccc1953 includes Android guards. 107 Flutter and 9 Node tests passed, clean Dart analysis. Earlier entries are historical.

Release remains on hold. Infrastructure owner needs to connect a Pages-scoped Cloudflare account, verify ownership of a dedicated staging project and sender domain, configure private storage, confirm hosted backups and set staging-only transactional credentials in Render. Keep Gmail separate and delivery disabled. No real mail sent. QA still needs real-device signing and upgrade checks, hosted guest intake, verification and recovery, staff invitations, finance and admin acceptance. Do not promote or enable public submissions.

Android rebuild verified SHA-256 9ec88c0447ebb71e61c879b1fc79d5fa623047bdca02520dd7ee9dea3fa83f51. Gradle rejects staging builds missing explicit isolated Dart defines. Verified that the negative test fails as intended. Debug artifacts include default literals in embedded source. Do not distribute. Rebuild against an owned Pages origin, verify traffic and run separate physical device acceptance before release. pdfx still uses the legacy Kotlin plugin.

## Pages and Android safeguards

Pages bundle now covers every path with a tester login. Configure an encrypted runtime STAGING_PASSWORD (32–128 random printable ASCII characters excluding spaces) for user tester. Without it, or on a mismatched origin, the Worker returns 503. Set STAGING_WEB_ORIGIN only after verifying project ownership. No preview aliases. Smoke-tested the generated Worker locally on /, /app/, /admin, /host, /stay and deployment metadata. All nine Node tests passed. No Pages API access or live deployment. CF-Pages-Skip commits require a separate manual staging build. The API is independently reachable, so keep intake off.

Full JDK 21, Android 36 and NDK 28.2 produced a debug APK. Verified application ID com.ginata.app.ginata_app.staging, staging login callback and debug signature. Sample Pages origin only. Keep private and rebuild before device testing. Confirmed published 1.0.2+4 hash and certificate, corrected Android signing instructions. Second signing history still needs original APK/device.

## Runtime and recovery checks

Separated calendar polling from Google Forms errors. CALENDAR_POLL_SECONDS=900 enables independent polling, 0 disables it. When omitted, the interval follows 15 Google cycles with a first check within a minute. Both remain paused on staging. Added PostgreSQL connection checks on checkout, hid query strings and private guest/document links from application access logs, and disabled document caching. Upstream provider logs require separate review.

A disposable PostgreSQL custom-format dump restored into a separate empty database with all 52 tables and the synthetic organization intact. This does not establish a hosted backup schedule. Render staging lacks durable Supabase Storage credentials so file persistence across deploys remains unverified. No real uploads or email. Keep the previous deployment dep-dcfeoimq1p3s73df0gtg as the recovery target with its pooler override.

## Hosted database verification · 13 December

**Resolved the 503.** Render deployment dep-dcfeoimq1p3s73df0gtg runs fda7c0d with STAGING_POOLER_HOST=aws-0-eu-west-1.pooler.supabase.com. Preserve the dedicated direct URL secret. The staging entry rewrites only the endpoint and role suffix at startup. GET /staging/ready returned HTTP 200 ready true. Private 7c08341 matches the verified fallback. This supersedes earlier connection instructions.

Two synthetic verified owners signed in through the hosted API. Property and cross-month block creation returned 201. Cross-tenant release returned 404. Middle-night release and identical retry returned the same two ranges. Reservation creation returned 201 and overlap returned 409. Removed both disposable organizations and confirmed zero fixture accounts. Registration and real mail remain untested. Staging had 52/52 public tables with RLS, zero direct anon/authenticated table reads, 93 foreign keys and no unvalidated constraints. No migration was needed.

107 Flutter tests passed with both flags enabled. All nine booking tests passed on both disposable PostgreSQL and SQLite, including competing approvals and a block. The full SQLite run passed 178 tests. Keep hosted guest intake and delivery off. Prioritize existing workflows before new features.

## Continuation from a4d3f0d

- Backend trees identical. Private fda7c0d restricts OAuth callbacks and mail, uses a TLS session pooler, and checks the runtime role. Direct IPv6 failed. Regional index 1 rejected the staging tenant on dep-dcfemu7f3r2c738kpl50. Verification continues.
- Staging web build passed with a sample origin. Removed the public APK download from staging, corrected preview redirects and added branch and production reference checks. Eight Worker tests passed. Pages access and the actual origin are pending.
- Brevo sender 1 is active with Gmail, zero domains. No staging transactional credentials found. Mail forced off in private staging. SQLite 178 passed with 9 PostgreSQL cases skipped.
- Full JDK 21 installed locally. Run bash frontend/scripts/build_staging_android.sh with STAGING_WEB_ORIGIN and ANDROID_HOME for debug package and callback checks. Do not distribute builds using a sample origin.

**Do not change production.** Work only on `codex/staging-ui` in both repositories. Do not merge to main or send real mail. [Full backlog](main-developer-release.md) · [Earlier checkpoint](release-checkpoint-1213.md).

## Start here

- Web and Flutter branch in ginataapp-debug/Ginata.application builds on 0128217. The private xjijou/Ginata review head 7d6d1ba and that public baseline had identical backend tree 10dba2585a9abd32684dacf9a50d84b4e5c3c8f3. [Private staging entry](https://github.com/xjijou/Ginata/blob/codex/staging-ui/staging_entry.py) at bfde678 is deployed separately. Leave private production main 599407e and public main 2e3b9b5 alone.
- [Render staging](https://dashboard.render.com/web/srv-dcfegsgm7kps73e4hong) is a new Free Python web service in Frankfurt, automatic deploys off. [Root](https://ginata-staging-api.onrender.com/) served bfde678. [Database readiness](https://ginata-staging-api.onrender.com/staging/ready) returned **503**. The root alone does not prove database access. No hosted end-to-end pass yet.
- Reused [ginata-staging](https://supabase.com/dashboard/project/wadausahqqivmozsgive) in eu-west-1. Its parent organization has production in the name. Verify the project ID before each action. Baseline and booking migrations already recorded. 52 application tables, RLS on all, no direct reads for anon/authenticated, all seven booking tables present. Added a staging-only non-owner server login ginata_staging_app and role-specific policies for existing application tables. Verified its SELECT grants. No production credentials copied. Staging secrets are held in Render. Never paste keys, passwords or connection strings into chat or GitHub.

## First fix the 503

1. Inspect staging Render runtime logs for a connection category without exposing secrets. The first attempt used the direct TLS endpoint. Check IPv6 reachability, credentials and privileges separately. Direct endpoints may require IPv6. Avoid inferring the cause from status alone.
2. If needed, get the exact session pooler hostname from **ginata-staging → Connect → Session pooler**. Use port 5432, username ginata_staging_app.wadausahqqivmozsgive, database postgres and sslmode=require. Rotate only the dedicated staging role password securely if needed. Replace only DATABASE_URL on ginata-staging-api and redeploy the private staging branch. Keep SKIP_DATABASE_INITIALIZATION=true. Never use the production pool or run the demo seeder.
3. Require GET /staging/ready to return 200 and ready true. It reads booking_requests without returning records. Test authenticated writes using disposable synthetic fixtures and check tenant isolation. Intake, storefronts, booking mail and Google polling started off. No live Gmail or Brevo credentials were set. Ensure a running mail worker can only reach controlled recipients before enabling.
4. Rehearse owner, staff, viewer and second owner with private guest forms, property sharing, overlapping requests, calendar release, turnover, payments, admin and logout. Still pending are live provider tests, automated private form delivery, reminder cancellation, reviews, unit holds and cross-property transfer safeguards. Follow the full backlog.

## Cloudflare and Brevo

- Reconnect Cloudflare in ChatGPT Settings → Apps if available. Separately, Cloudflare Dashboard → Workers & Pages → create a separate Pages project via GitHub. Authorize Cloudflare Pages for ginataapp-debug/Ginata.application through GitHub Installed Apps if missing. Use a dedicated project such as ginata-staging and branch codex/staging-ui, repo root, build command `bash frontend/scripts/build_staging.sh`, output `frontend/build/cloudflare-pages`. Never repoint the live project. Use the actual new staging Pages origin as STAGING_WEB_ORIGIN at build and on staging Render. Require HTTPS, no trailing slash and a project name containing staging. Protect staging access. The sample domain has not been provisioned.
- Set GINATA_API_ORIGIN=https://ginata-staging-api.onrender.com in build and Worker runtime. Start DIRECT_BOOKING and STOREFRONT_SHARING false in both. Align Render DIRECT_BOOKING_ENABLED and STOREFRONT_SHARING only after readiness and isolated test data. Verify browser requests never reach production. Rebuild when flags change.
- Brevo reported a free plan with 300 credits, an active Gmail sender and no domains. Authenticate a domain you control using Brevo's DNS instructions including DKIM/DMARC. Verify a sender, create a dedicated transactional API key and save BREVO_API_KEY and BREVO_FROM_EMAIL only in staging Render. Keep BOOKING_EMAIL_PROVIDER=brevo and BOOKING_MAIL_ENABLED=false until the queue and test addresses are verified. EMAIL_PROVIDER=gmail remains separate for account codes. No SMTP keys. Do not replay uncertain mail.

## UI and verification

Removed the duplicate Organisation & Branding menu. Use More → Host Profile & Brand Studio → Edit business identity or Settings → Business profile. The new Details, Identity and Account tabs preserve editing controls. Added a live preview, adaptive fields, theme adjustments, contrast-aware initials, adaptive navigation, explicit UTF-8 JSON decoding and normalized bedroom and bathroom counts. The original phone screenshot and installed build were unavailable, so confirm the reported corrupted text on the affected phone.

Local results on this workstream include 187 backend tests on SQLite and PostgreSQL, 107 Flutter tests with flags on, 106 with one skipped by default, eight Worker tests and clean Dart analysis. Mock guest flow passed at 320, 390, 768 and 1280. The local staging web build loaded /app/ and four marketing pages without browser errors. Retest after any later Android changes. No production deployment or real device acceptance.

**Android build pending.** Offline Gradle assembleDebug stopped because the installed Java 21 runtime lacks JAVA_COMPILER. Use a full JDK 21 with javac. Build with ORG_GRADLE_PROJECT_ginataStaging=true, API_URL=https://ginata-staging-api.onrender.com/api/v1, GINATA_WEB_ORIGIN set to the separate staging site and GINATA_ANDROID_CALLBACK=com.ginata.app.staging://login-callback as Dart defines. Verify the .staging package suffix and callback registration before installing. No APK published.

### Preview samples

Local Flutter screens with fictional data. Captured during the redesign before final colour tuning.

| Business | Identity | Calendar |
|---|---|---|
| ![Business](design/fresh-business-390.png) | ![Identity](design/fresh-identity-390.png) | ![Calendar](design/fresh-calendar-320.png) |

[Desktop calendar](design/fresh-calendar-1280.png) · [Desktop identity](design/fresh-identity-1280.png) · [Mobile More](design/fresh-menu-390.png)
