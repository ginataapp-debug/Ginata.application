# Ginata full release brief for the lead developer

13 December 2026 · Review candidate · [Shared handoff](handoff.md) · [Android runbook](android-release.md)

## Start here

Own this release across both repositories. Implement missing behavior, resolve integration issues, prove the workflows on isolated infrastructure, then ship approved changes in stages. Preserve customer records, existing URLs, Gmail authentication and older app compatibility. Record evidence after each stage. Treat older handoff sections as history where this brief supersedes them.

| Source | What to use |
|---|---|
| [Web and Flutter](https://github.com/ginataapp-debug/Ginata.application) | Start from `codex/full-release-handoff`. Compare with latest main, last checked at `2e3b9b5`. This candidate includes the booking review `f6ad23f` and Android fixes `03c0d3fd`. Review the diff before merging. |
| [Backend deployment PR #3](https://github.com/xjijou/Ginata/pull/3) | The other developer reports `dd44225` matches the backend at `f6ad23f`. Verify the actual head, private main and live Render revision. Last reported production baseline was `599407ed512c1f4bcaf0f6c29548eea2bbe769e6`. Render follows the private repository. |
| [Public #11](https://github.com/ginataapp-debug/Ginata.application/pull/11), [#12](https://github.com/ginataapp-debug/Ginata.application/pull/12), [#13](https://github.com/ginataapp-debug/Ginata.application/pull/13) | #12 stacks on #11. The booking review already includes both through `3092bf0`. #12 later added a documentation checkpoint. #13 was independent. Do not merge these twice. Check for newer commits and review older open PRs by missing changes only. Public #3 is unrelated to private #3. |

The combined API client retains the 60-second timeout across response headers and body, uploads, and the Idempotency-Key header for safe calendar retries. Preserve both when reconciling later commits. Keep both teams' notes in docs/handoff.md.

## 1. Establish safe environments

- [ ] Confirm authorized access to both GitHub repos, Render, Supabase, Cloudflare Pages and Workers, DNS, Brevo, Gmail OAuth configuration and Android signing. Record deployment IDs, commit hashes, migration history, Pages project and build settings. Keep secret values out of commits, logs and chat.
- [ ] Compare backend/app, backend/migrations, schema, requirements and Procfile across the private draft and public candidate. Port only reviewed changes to the appropriate repo. Check auto-deploy triggers before merging. Preserve unrelated work.
- [ ] Only production resources were previously visible. Use disposable PostgreSQL, isolated API and Pages staging with synthetic data, separate secrets and controlled recipient addresses. Never connect a public preview to production for write tests. A local emulator rehearsal does not establish live provider delivery.
- [ ] Confirm backup and restore procedure and test recovery before production SQL. Check connection pool limits, free tier quotas, cold starts, mail worker availability and media persistence after restart. Flag costs before enabling paid infrastructure.

## 2. Database and Render

- [ ] Verify recorded migration `20261213104701_ginata_staff_workspace_and_generated_unit`. Do not repeat it or overwrite 18 legacy capacities. Use the deployed-compatible baseline. The standalone supabase_schema.sql lacks host_users according to the private rehearsal.
- [ ] Review [20261213_booking_calendar_storefront.sql](../backend/migrations/20261213_booking_calendar_storefront.sql) against the private copy. Apply only missing changes to staging. Rehearse twice, verify foreign keys, indexes and uniqueness, and test reads and writes through the real API role. Confirm RLS and no direct anon/authenticated grants on calendar_block_releases, listing_settings, booking_quotes, booking_requests, booking_mail_events, listing_collections and listing_collection_members.
- [ ] Use explicit migrations. Verify startup initialization does not reseed production. Check APP_URL, PUBLIC_API_BASE_URL, PUBLIC_LISTING_BASE_URL, CORS and OAuth redirects for each environment. Keep rate limits active. Verify Idempotency-Key in browser preflight and Worker forwarding.
- [ ] Confirm feature controls below in deployed code. Default new intake and delivery off until migrations and tests pass. Test stopping intake while still deciding outstanding requests. Storefront creation needs its own server-side publication controls. Hiding a button alone does not revoke a URL.

| Scope | Configuration |
|---|---|
| Render account email | Keep `EMAIL_PROVIDER=gmail` and existing working Gmail OAuth settings. Leave Supabase Auth settings alone. |
| Render guest requests | `DIRECT_BOOKING_ENABLED=false` initially. Set true in isolated staging and later for approved pilot intake. Require owner opt-in per property. |
| Render booking mail | Start with `BOOKING_MAIL_ENABLED=false`. Select `BOOKING_EMAIL_PROVIDER=gmail` or `brevo`. Enable the worker only after reviewing pending events and testing recipients. |
| Render Brevo | Server only `BREVO_API_KEY` and verified `BREVO_FROM_EMAIL`. Use the transactional HTTPS API. The implemented selection key is BOOKING_EMAIL_PROVIDER. Ignore older proposed TRANSACTIONAL_EMAIL_PROVIDER and BREVO_FROM_NAME variables. |
| Pages build and Worker runtime | Set `GINATA_API_ORIGIN` to the correct HTTPS origin without /api/v1. Align `DIRECT_BOOKING` in both build and runtime. Set `STOREFRONT_SHARING` on Render, in the Pages build and in the Worker runtime. It defaults off. Owners can still revoke links while paused. Rebuild after changing compile-time flags. |
| Android | Compile API_URL with /api/v1 and matching DIRECT_BOOKING and STOREFRONT_SHARING flags. Keep test builds private. |

## 3. Prove the complete booking journey

Use [the API contract](direct-booking.md), [host scenarios](calendar-sharing.md) and actual review code together. Some older sections call implemented review features pending. Verify each against the selected release.

- [ ] **Sharing.** Test one active listing, selected WhatsApp links, copy, and a single branded collection at /host/{token}. Verify host confirmation, order, independent property publication, link revocation and inactive homes. Explain that revoking a collection leaves previously issued individual links usable. Check social previews, galleries, rates, availability, guest limits, amenities and rules. Finish missing brand and date/guest filtering controls. Never expose precise addresses, private media, calendars, access instructions or guest information publicly.
- [ ] **Booking.** Test guest quote, owner inbox, accept, decline, expiry, duplicate retries, price changes and last-unit races. Quotes last 15 minutes. Requests expire after 24 hours or the 15:00 Nairobi arrival cutoff, whichever comes first. Pending requests leave inventory available. Acceptance creates exactly one confirmed unpaid reservation, private form, turnover and decision. Verify calendar, stays and finance agree after refresh. Add pagination if the 100-row inbox cap hides actionable requests.
- [ ] **Calendar.** Verify one night, cross-month and 18–20 reopening on 21. Test whole release, trimming and releasing the middle night, stale bounds, lost response retries, adjacent stays, multi-unit capacity, iCal UID stability and imported holds. Imported holds stay read-only. Race two approvals and a manual block on PostgreSQL. Check filtered views, offline recovery, stale responses and property switching. Escalate external feed overlaps to the owner. Treat unit-specific holds as separate work if unsupported.
- [ ] **Forms.** Verify manual confirmation and approved requests each create or reuse a private form. Test WhatsApp and copy, status, submission, review, resend, expiry, revocation and cancellation. Keep Google Forms optional. Current booking acceptance email carries a reference only. Implement separate opt-in private check-in delivery with a scoped expiring link, no tracking redirects or public caching, no duplicate sends, and cancel reminders after submission. Never include door codes or form tokens in public pages, analytics or logs.
- [ ] **Staff.** Test owner invitations, acceptance in the same phone browser, assigned properties only, manager assignment, My work today, booking alerts, checkout unlock, checklist, ready status, maintenance escalation, overdue notices, task replies and removal. Changing or cancelling a stay must update tasks once. Verify viewer, cleaner and second owner restrictions at the API as well as the UI.
- [ ] **After checkout.** Finish one review invitation per completed stay with expiring access, rating, optional comment, saved host view, duplicate protection and moderation before any public display. Separate marketing consent from service messages.

## 4. Email, delivery and automation

- [ ] Verify Brevo transactional access, sender domain, DKIM/DMARC and actual account quota. Keep Gmail for verification, reset and invites. Test all three with controlled inboxes before and after enabling booking mail. Verify received codes work, expire and reject reuse.
- [ ] Test host request, guest acknowledgement and accepted/declined notifications. Confirm recipient, reference, language, branding, delivery and duplicates. Reconcile outbox IDs with the provider. Preserve retry backoff for rate limits and pre-send connection failures. Investigate ambiguous timeouts, interruptions and 5xx events before resending. Never blindly fail over to another provider.
- [ ] Finish host-configurable templates, verified reply-to, automation settings and delivery history. Add authenticated, deduplicated delivery/bounce webhooks and suppress invalid recipients. Distinguish queued, provider accepted, delivered and failed. Schedule reminders durably across Render sleep/restarts. Check backlog age and daily quota. Do not rely on an in-process timer for guaranteed delivery.
- [ ] Add separately switchable confirmation, check-in, payment receipt, outstanding balance, staff assignment, checkout, review and subscription reminders. Trigger receipts only from verified payments. Keep account codes independent. Enable each workflow only after testing opt-outs, cancellations and duplicate suppression.

## 5. Remaining app checks and fixes

- [ ] Preserve account tab validation, offline guidance, upload and API timeouts, renewal versus expiry dates, property and guest form retries, guest count validation, dates, discounts, commission and currency formatting. Keep unsupported guest, property and status edits read-only until backed by authorized API changes. Avoid silently moving a stay to another property.
- [ ] Verify dashboard refresh and resume, fast repeat loads, settings on desktop, all themes, chart contrast, floating navigation, More search, profile/avatar, Brand Studio, guest templates versus staff messages, quick start, property text and accessibility. Test 320, 390, 768 and 1280 widths, keyboard, large text and reduced motion. Check for incorrect characters in beds and baths.
- [ ] Test expenses per property, partial payments, collected versus outstanding totals, invoices, receipts, PDF and editable exports. Verify Super Admin permissions, subscription upgrade, cancellation, expiry, reactivation and audit reasons with isolated accounts. Confirm real plan entitlements before changing pricing or gates. Android remains consumption-only for subscriptions.
- [ ] Verify the marketing site, privacy and account deletion pages, canonical URLs, robots, sitemap, app redirects and signed APK link. Keep private forms and unlisted links out of search indexes. Validate approved public content, retention and erasure. Add server-verified anti-abuse checks and edge rate limits before opening anonymous submissions. Protect the origin as well as Pages.

## 6. Reproduce and release

Combined local check on 13 December 2026 passed 98 Flutter tests with both flags enabled, 97 with defaults and one storefront test skipped, seven Worker tests and a mocked Chromium guest flow at 320, 390 and 1280. Dart analysis found 11 informational items. Backend and emulator results in the [handoff](handoff.md) are earlier team reports. The private draft, production credentials, physical phones and live mail were not independently verified in this combined check.

Run from the candidate root with dependencies installed. Use a disposable local ginata_test PostgreSQL database for GINATA_TEST_POSTGRES_URL. Check all environment values before tests. Never point tests at production.

```sh
python -m pytest -q backend/tests
python -m pytest -q backend/tests/test_booking_review.py
node --test frontend/scripts/*.test.mjs
CHROMIUM=/usr/bin/chromium python frontend/scripts/guest-flow.py
cd frontend
flutter pub get
dart analyze lib test
flutter test
flutter test --dart-define=DIRECT_BOOKING=true --dart-define=STOREFRONT_SHARING=true
cd ..
bash frontend/scripts/build_cloudflare.sh
```

- [ ] Verify PostgreSQL cases ran without skips. Test the actual private API and candidate frontend together across owner, manager, staff, viewer, second organization and guest. Record sanitized evidence for successful and rejected actions. Validate mail delivery with controlled recipients, including provider error handling.
- [ ] After release approval take a recovery point, apply verified additive Supabase SQL once, deploy private Render with new intake off, smoke-test existing auth, staff, listings and blocks, then deploy matching Cloudflare assets and Worker. Verify /app/, /admin, /stay/*, /stay-media/* and /host/* on the intended domain and check deployment.json against the approved SHA. Enable only opted-in pilot homes, then expand after checking errors, bookings, delivery and latency.
- [ ] Android has two reported signing histories. Compare certificates and version codes for published 1.0.2+4 and reported 1.0.3+5. Preserve both keys. Choose a higher build number and a compatible signed upgrade path for each audience. Do not uninstall users' apps or distribute the loopback test APK. Test clean install and upgrade on physical ARM Android, plus iPhone Safari and desktop browsers. Publish only verified release artifacts with version, SHA-256 and download link.
- [ ] If an incident occurs, disable new intake first. Keep the owner inbox available for outstanding requests. Pause booking mail and reconcile uncertain events. Restore the previous compatible Pages build, then Render if necessary. Retain additive data and never replay accepted bookings. For a mail-only failure revert only BOOKING_EMAIL_PROVIDER after reconciliation.
- [ ] Update both handoffs with exact commit IDs, migration and deployment IDs, environment, enabled flags without secrets, evidence, known gaps, rollback targets and the next responsible person. Return live URLs, signed build details and a pass/fail/blocked matrix. Distinguish local, staged and live results. If access is missing, identify the exact permission needed and complete independent work.
