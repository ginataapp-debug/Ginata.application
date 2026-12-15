# Ginata developer handoff · 14 December 2026

**Latest checkpoint** · [15 December production audit and owner actions](production-audit.md). Backend 8ddd589 supersedes the earlier candidate below. No production deployment.

**Previous checkpoint · 15 December 2026** — [Ginata 1.0.0 release status and remaining acceptance checks](release-1.0.0.md). This supersedes the deployment and test status below. Backend candidate dc2d7e3 and the matching web draft include Share all active homes, the guarded guest request flow and staff invitation fixes. Live production remains unchanged.

**Start with a signed-in staging test.** The earlier missing-password error is resolved. The browser challenge works. Nobody has verified the full current flow from a staging host login through guest booking, staff turnover and checkout. Keep changes on the review branches until that passes. Production release approval so far covered domain fixes only.

## 1. Open the right code

| Purpose | Web and Android · ginataapp-debug/Ginata.application | API · xjijou/Ginata |
|---|---|---|
| Develop and review | [codex/domain-calendar-review](https://github.com/ginataapp-debug/Ginata.application/tree/codex/domain-calendar-review) | [codex/domain-calendar-review](https://github.com/xjijou/Ginata/tree/codex/domain-calendar-review) |
| Deploy to isolated test services | [codex/staging-ui](https://github.com/ginataapp-debug/Ginata.application/tree/codex/staging-ui) · Pages ginata-application | [codex/staging-ui](https://github.com/xjijou/Ginata/tree/codex/staging-ui) · Render ginata-staging-api |
| Live customers | main · Pages app revision 3fe0f9d | main · Render ginata-backend 1e77301 |

The review backend trees matched at 81855647639a14486c002de14faa813f72699e87. Compare both checkouts with `git rev-parse HEAD:backend` after each backend change. Documentation commits may be newer than the deployed build. Both main branches can deploy automatically. Start on the review pair, never on an old calendar branch. Thirteen domain and calendar merge conflicts were reconciled. Historical PRs overlap. Do not merge them in sequence.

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
