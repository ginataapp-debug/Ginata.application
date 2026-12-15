# Ginata production rollout · 15 December 2026

This checkpoint supersedes the pre-deployment blockers in production-audit.md, release-1.0.0.md and domain-calendar-status.md. Work only on D. Read the live revisions before continuing.

## Recovery and database

- At 10:43 UTC the production public application tables were exported in one encrypted snapshot. Local recovery files are in D:/Ginata-Recovery/2026-12-15. Keep the files private and do not commit them. Follow README.txt and Verify.ps1 on the same Windows account. A portable recovery key still needs separate secure custody. Auth users, storage binaries, nonpublic schemas and platform settings are outside this backup.
- Local PostgreSQL 17 restored and matched the snapshot SHA-256 and every row in 45 tables with 650 rows, 136 constraints and 45 indexes. Migration rehearsal preserved the data and verified 52 RLS tables. The local verification transaction rolled back. The production migration ginata_booking_calendar_storefront succeeded. All seven additional tables have RLS and neither anon nor authenticated has direct SELECT. Do not replay it.
- Render ginata-backend deployed 8ddd589 from xjijou/Ginata main. DIRECT_BOOKING_ENABLED and STOREFRONT_SHARING were enabled by merging variables. Confirmed booking settings and public details on the three test homes only. Existing production users and Gmail settings were preserved. Booking notification delivery remains off. Review queued recipients before enabling mail. The test photo and both PDFs returned 200 with matching SHA-256 after deployment.

## Guest flow

Cloudflare confirmed 3864de8. The app has selectable property cards, individual Guest view and Share, and a single link for selected or all active homes. Only the three active homes of the approved test workspace were opted into requests. Other owners opt in individually. The generated storefront URL is private to the link holder. Manage links from Share homes in the test account. Do not put the URL in repository logs. No WhatsApp message was sent.

The Android 14 phone received the signed universal build D:/ginata-followup-outputs/mobile-d/Ginata-1.0.0-sharing-universal.apk with the existing certificate and profile 0 session. Version 1.0.0+6, SHA-256 7921C1AD5090378F2477F4086E7CA14955DE1270A0526E29428E5787F60A378C. This is a local candidate, not a replacement for the public GitHub release. Increment the version code before public distribution.

Verified three cards and individual sharing controls, publishing the portfolio and opening the actual guest link through Chrome on the connected phone. All three main photos loaded. The date filter, two guests and selected property carried into a live two-night quote with HTTP 200. Automatic approval review blocked the phone command to submit a test booking. No live booking request, approval, reservation or payment was created by this test. Complete a supervised guest request, check the owner inbox and decision, then verify mail separately. Do not assume delivery from HTTP status.

Tests before the visual follow-up included 207 backend, 159 Flutter, 14 Node, clean analysis, and matching production photo and PDF readbacks. The pre-existing unrelated generated desktop files remain unstaged.

## Guest website redesign and production checks

Render confirmed live 305e7f8 on ginata-backend. Cloudflare reported b8101b9 from ginata.co.ke/deployment.json. The host can select homes, share every active home or share a single listing. On the public storefront, the filter bar and photo cards replace the longer descriptions. The listing prioritizes rate, dates and guests, followed by a cost breakdown, the request form, house rules and details. Date and guest choices carry over from the portfolio.

- The visual follow-up passed 32 backend and browser checks. Guest page simulations passed at 320, 390, 768 and 1280 px, including retry states. Production browser verification covered 320, 360, 390, 768, 1024 and 1280 px. All three images loaded. Acacia Garden Villa showed KES 32,800 for two nights with cleaning. Seven guests exceeded its six-person limit and changing guests cleared the old quote. No booking or payment was submitted.
- A first load timed out before the storefront heading appeared. The next load worked. Revision 504e579 gives the storefront GET a 55-second timeout and returns an uncached retry page on temporary failure. The filtered URL is retained. This mitigates an intermittent failure without guaranteeing a warm Render instance. All 15 Node tests passed.
- Capture paths relative to D:/ginata-followup-outputs/mobile-d are guest-desktop.png, guest-portfolio.png and guest-property.png. The Android test used the original live booking page before the final visual change. USB debugging later showed no device. Recheck the final visuals on hardware once reconnected. Earlier automatic approval review also blocked a combined verification and handoff command, so documentation and browser verification were handled separately.

## Guest controls and privacy

The new guest picker applies to single homes and portfolio links. The one, two and three night shortcuts use the selected arrival date or start tomorrow when it is blank. Guest count remains editable and the buttons stop at the allowed bounds. Changing a selection invalidates an existing quote. The visitor sees availability and price before the name, email and phone fields are revealed. These details are sent on request submission. Identity documents, additional guests and arrival logistics belong in the later check-in flow.

All 16 JavaScript tests passed. Local Chromium tested picker behavior at 320, 390, 768 and 1280 px and the portfolio layout at eight widths. A physical Chrome tab showed that a legacy date query without the storefront marker fell back to an availability-only page. Release 77cb40c routes all opted-in listing GETs to the request flow. Unavailable or opted-out properties retain the existing fallback. No dates or contact details are forwarded to the listing details API. The submitted quote always checks availability on the server.
