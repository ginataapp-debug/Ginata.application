# Ginata direct bookings · shared implementation contract v1

## Review amendment · 14 December 2026

The current review pair uses `codex/domain-calendar-review`. Treat the older branch directions below as history. The default approval request remains `{}`. A pending owner inbox row may now include `can_email_check_in_form`. Only when true, display an unchecked option to include the private check-in form in the guest confirmation. Check the recipient with the host before approval. Send `{"include_check_in_form":true}` to the accept route only when selected. Decline still accepts only an empty object.

The initial successful decision binds the original submission ID to the unique confirmation job. Retrying an approval cannot add a form or change the recipient. A missing, replaced, expired, revoked or submitted form yields a reference-only confirmation. A cancelled stay, a stay no longer confirmed or a changed guest email suppresses the delayed confirmation. After checkout the guest page and submission route return HTTP 410. Historical submissions remain available for owner review. The owner inbox never supplies the token. Provider acceptance does not establish inbox delivery.

Apply `backend/migrations/20261214_booking_form_delivery.sql` after the booking and guest form tables exist, before deploying the matching server. Keep booking mail disabled while reviewing queued recipients. For an approved staging mail test, set both `BOOKING_FORM_ORIGIN` and `PUBLIC_API_BASE_URL` to `https://ginata-staging-api.onrender.com` with `ENVIRONMENT=staging`. Verify isolated Gmail credentials and a controlled recipient before enabling booking mail. The feature also requires the configured provider's credentials. No setting change is required for password login or reset. Remove the form origin to stop including links. Pause booking mail to stop delivery, retaining the queue and nullable column for rollback.

13 December 2026 · Review work only · [Web branch](https://github.com/ginataapp-debug/Ginata.application/tree/codex/direct-booking) · [Render source](https://github.com/xjijou/Ginata)

## Paste into the backend Codex account

> In xjijou/Ginata, fetch main, preserve local work and create a review branch codex/direct-booking-api from the latest deployed-compatible main. Read https://github.com/ginataapp-debug/Ginata.application/blob/codex/direct-booking/docs/direct-booking.md and docs/handoff.md on that branch. Implement the backend and additive Supabase migration for contract v1 below. First verify current signed listings, capacity fixes, staff permissions, Gmail HTTPS and the signup cutoff. Keep existing links working. Test against disposable SQLite and isolated PostgreSQL, especially simultaneous approvals, idempotency and cross-tenant denial. Return a draft PR, commit, schema changes, API examples with synthetic data, test evidence and rollback plan. Record deviations in the handoff and coordinate them with the frontend before release. Do not deploy, modify production data or settings, send live messages or paste credentials. If the web repo is unavailable try the raw Markdown link below.

[Raw Markdown for the second account](https://raw.githubusercontent.com/ginataapp-debug/Ginata.application/codex/direct-booking/docs/direct-booking.md)

## Ownership and baseline

- Web account works in ginataapp-debug/Ginata.application from main 2e3b9b5. Own Flutter sharing and Stays, guest HTML, Pages Worker, fixtures and browser tests. Keep the backend mirror untouched until the paired API change is reviewed.
- API account owns xjijou/Ginata, FastAPI, Supabase, mail and reservations. Compare its HEAD with the last reported mirror 599407e. Compare actual Render and Pages revisions before staging. Check out both PR heads for integration, never copy a stale backend over the private one.
- Current main already supports signed GET /properties/{id}/share-link, /stay/{id}/{signature}, live date checking, existing Render HTML links, staff and the generated-unit capacity fix. Previous branch's two failing capacity cases predate main. Recheck legacy units individually. Preserve unknown provenance. Do not assume every Main Residence is generated.
- Pilot uses existing plans, one app, no new domain or paid services. Guest requests require owner approval. A pending request does not block inventory, create a reservation or collect money. No new guest login. No instant booking, automated WhatsApp or M-Pesa in v1.

## Backend deliverables in sequence

1. Add a reversible, rerunnable migration under backend/migrations and matching models. Keep existing property signatures and links. Add per-property opt-in for booking requests (default off), separate from active listing status. Add quote and request records scoped to organisation and property, opaque random IDs, dates, positive guest count, currency, itemised decimal amounts, expiry, created/decision timestamps, actor and reservation FK, plus contact details on requests only. Index pending by organisation and time. Enforce one request per quote and one reservation per accepted request, with unique idempotency key per listing. Record decisions in the audit log without contact data. Enable RLS and revoke direct anon/authenticated access. Verify twice on empty and prior-schema PostgreSQL with DB initialisation bypass in mind. No destructive backfill.
2. Add the endpoints below. Reuse current signature check and active property lookup on every public call, including retries. Validate the signed property, organisation, quote, guests, dates, limits and pricing on the server. Never trust IDs or totals provided by a guest. Keep the old HTML endpoint intact. Keep all responses with contact data private and no-store. Never log signed paths, tokens or contact bodies. Rate limit by listing and trusted client IP. Bound payload size. For a public rollout add server-verified Turnstile or equivalent abuse control before enabling anonymous volume. Document consent, retention and deletion with the owner.
3. On acceptance, lock the request and property in a consistent order with existing booking writes. Inside one transaction recheck availability, active status, capacity, price and expiry. Reuse Ginata's booking service with override disabled, verified tenant, eligible unit, direct source and zero paid. Refactor any inner commit to flush if necessary. Include manual holds, other reservations and imported blocks. Use half-open nights and allow checkout followed by same-day arrival. Create exactly one confirmed stay and one private guest form, sync turnover once under current plan rules. Mark accepted with reservation ID before committing. Decline never creates a stay. Return 409 if stale, expired, unavailable or already decided differently. Never silently reprice.
4. Queue deduplicated host notifications and guest acknowledgement/decision emails after durable writes via the existing Gmail HTTPS flow. Retry failed delivery independently. No duplicate bookings on mail failure. Do not send staff or check-in details before confirmation. Preserve invite, reset and verification delivery.

## Wire contract

JSON under /api/v1. Public base P = /properties/{id}/listing/{signature}. The Worker maps /stay/{id}/{signature}/quote and /requests to P/quote and P/requests. No client cookies or host headers. Dates are YYYY-MM-DD in the property's local calendar (Africa/Nairobi for pilot). Amounts are decimal strings in major currency units. All examples are fictional.

- GET P/details returns this public allowlist for opted-in properties. Return 404 if invalid, inactive or not opted in. Never include the exact address, host email, private media tokens, iCal, other reservations, internal notes, access instructions or guest data. Photos must be public HTTPS or Pages /stay-media/ URLs. Only include host-approved copy.
```json
{"name":"Garden Villa","location":"Kilimani, Nairobi","host_name":"Garden Estates","description":"A quiet courtyard home.","photos":["https://example.com/villa.webp"],"amenities":["Wi-Fi","Parking"],"house_rules":"Quiet after 10 pm.","cancellation_policy":"Contact your host.","max_guests":4,"bedrooms":2,"bathrooms":1,"currency":"KES","nightly_rate":"8500.00","cleaning_fee":"1500.00","today":"2026-12-13"}
```
- POST P/quote accepts {"check_in":"2027-01-12","check_out":"2027-01-15","guests":2}. Reject past dates, invalid counts, over 365 nights or unavailable dates. Pick a valid unit using booking_capacity and check_booking_conflicts. Quote expires in 15 minutes. Recheck on submission. Freeze the submitted price for review, with a request expiry of 24 hours or arrival cutoff, whichever is sooner. Response 200
```json
{"quote_id":"opaque","currency":"KES","nights":3,"room_total":"25500.00","cleaning_fee":"1500.00","tax":"0.00","total":"27000.00","expires_at":"2027-01-01T12:15:00Z"}
```
- POST P/requests accepts {"quote_id":"opaque","name":"Sample Guest","email":"guest@example.com","phone":"+254700000000","idempotency_key":"client-generated-uuid"}. Validate and bound fields. Return 201 {"reference":"GR-123456","status":"pending"}. Same key and request returns original receipt, even after a lost response. Reject mismatched reuse. Reference alone grants no access. 404 unavailable listing, 409 stale/conflict, 422 invalid fields, 429 throttled. No raw errors to guests.
- Owner-only authenticated GET /properties/{id}/booking-settings returns {"enabled":false}. PATCH same path accepts and returns {"enabled":true} or false. Verify owner, active property and publishable public details before enabling. Disabling must immediately reject new quotes/submissions. Keep the old enquiry page for active listings.
- Owner-only authenticated GET /booking-requests?status=pending returns a JSON array, newest first. Each row has id, reference, property_name, name, email, phone, check_in, check_out, guests, total, currency, status, expires_at. Scope every lookup to owner organisation. Exclude expired records. Deny staff and other tenants.
- Owner-only POST /booking-requests/{id}/accept or /decline with {} returns {"status":"accepted","reservation_id":"..."} or {"status":"declined"}. Repeat same decision returns same result. Never allow a different decision on a final request.

## Integration and release

1. Backend developer runs python -m pytest -q backend/tests and python -m backend.tests.manual.staff_starttls_acceptance with disposable data. Include tests for tampered signatures, disabled listings, date bounds, capacity after edits, custom and legacy units, totals, cancelled or unavailable inventory, retry after timeout, cross-tenant/staff access, two owners acting on the same stay, concurrent approval of overlapping requests, exactly one form and task, and no email on rollback. Use independent PostgreSQL connections for race tests.
2. Web developer tests small phones, desktop, keyboard and slow/failed network. Verify no booking action on a legacy server, no cached quote/PII, no guest PII in URLs, copy/open/WhatsApp, duplicate taps and owner conflict recovery. Run node --test frontend/scripts/*.test.mjs and from frontend run flutter test and dart analyze lib test. Compare the real staging JSON to the examples before enabling.
3. Release owner records previous SHA, backup and rollback owner. Use isolated staging first. Apply additive migration, deploy paired Render code first. Preserve APP_URL, PUBLIC_LISTING_BASE_URL, PUBLIC_API_BASE_URL, Gmail credentials, signup cutoff, iCal and existing storage. Verify health, both old link types, Gmail verification/reset and staff isolation. Configure the web build and Worker for the same staging API. Deploy matching Pages preview and enable only one disposable property. Test guest request → pending inbox → approval → Stays/calendar → private form → assigned staff. Repeat decline, simultaneous approvals, paused listing, slow Render and failed mail. Verify manual blocks change availability immediately.
4. After explicit production authorization repeat in that order. Monitor error rates, quote/request conversions without PII, API latency, free-tier bandwidth and mail delivery. On failure turn off requests, retain existing requests for reconciliation, revert Pages then compatible API if necessary. Leave additive data intact. Record checks, revisions, unresolved items and next command in docs/handoff.md in both repos.
5. Later phases after pilot signoff include revocable short aliases, QR and posters, host storefront and Brand Studio controls, review links after checkout, conversion reporting and separately verified deposits. Keep the signed URL working throughout.

## Web implementation checkpoint · 13 December 2026

[Sample phone listing](design/stay-390.png) · [Sample desktop listing](design/stay-1280.png). These are renders with synthetic data. No requests were sent to production.

### What the web developer has prepared

- Properties → Share listing now offers preview, WhatsApp and a copyable link using the existing share URL. WhatsApp opens a prepared message for the host to send. No WhatsApp API credential is required.
- With the pilot enabled, Share listing loads the property setting. The owner can opt in or switch back to enquiries. Stays → Booking requests shows pending items. Accept and decline require confirmation. The inbox reloads after each decision, and returning to Stays refreshes reservations. There is no background notification service added in this branch.
- The Pages Worker renders opted-in listings with the existing signed path and public details. The guest page checks dates, shows itemised pricing, submits the contact form and distinguishes a request from a confirmed stay. Edits invalidate the quote. An uncertain response offers a retry with the same key while that page is open. The API must also deduplicate by quote and handle lost responses. A new page load does not retain guest information.
- Existing enquiry HTML, legacy date query URLs and signed media routes still work. A 404 from details falls back to the original listing lookup. Opted-in HTML and all writes bypass caches for the pilot. The new page depends on a live details response. Measure Render cold starts before enabling broadly. A tracked social URL should still use the booking view. No PII in query parameters.

### Flags and setup for the paired preview

1. Keep DIRECT_BOOKING unset or false in production. Build script frontend/scripts/build_cloudflare.sh reads DIRECT_BOOKING and GINATA_API_ORIGIN for Flutter. The Pages Worker reads both as runtime environment variables too. Set them in **both** preview contexts with identical values. Use the staging API origin including https, without a trailing slash or /api/v1. The default origin is production. Never enable the flag on a staging preview without overriding the origin. These two values are public configuration, never credentials.
2. In the isolated staging API set APP_URL and PUBLIC_LISTING_BASE_URL to the preview origin. Point PUBLIC_API_BASE_URL at staging Render. Confirm CORS for the preview, and that the owner share endpoint returns the signed Pages path. Keep all secrets on the API side. Disable real delivery or use approved test recipients. Rebuild and redeploy the preview with DIRECT_BOOKING=true only after the paired API is ready.
3. Use the same origin to serve the page and receive POSTs. Worker routes are already limited to /stay/* and /stay-media/*. The Worker sends JSON without forwarding auth or cookies. It does not relay visitor IPs. Rate-limit on the edge and at the API by listing. If trusted client attribution is needed, design authenticated forwarding with the API maintainer. Never trust client-supplied IP headers. Public launch still requires abuse controls, a privacy and retention review and real device checks.
4. Verify the owner consents to publishing each field, especially gallery, rules and business name. Never auto-publish private notes. Pending QA includes Gmail links, WhatsApp preview on a device, existing properties, media permissions, guest errors, simultaneous approvals and browser reload after an ambiguous submit.
5. Rollback for preview testing uses DIRECT_BOOKING=false at runtime and a matching rebuild. Disable intake on the backend too. Preserve pending requests and provide the owner a way to resolve them before removing inbox access.

### Local checks without a live request API

Use Node 22+, Python Playwright with Chromium and Flutter 3.44.6. From the repo root run

```sh
node --test frontend/scripts/*.test.mjs
python -m pip install playwright
python -m playwright install chromium
python frontend/scripts/guest-flow.py
cd frontend
flutter pub get
flutter test
flutter test --dart-define=DIRECT_BOOKING=true test/direct_booking_test.dart
dart analyze lib test
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --base-href=/app/ --dart-define=DIRECT_BOOKING=true --dart-define=API_URL=https://staging.example/api/v1
```

The final command checks compilation against a placeholder. Do not publish it. The browser test also accepts CHROMIUM for an existing executable and CAPTURES for an existing screenshot directory. It intercepts requests locally and tests conflicts, photo navigation, changed dates or counts, dropped responses, same-key retry and pending status.
