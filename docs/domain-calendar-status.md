# Ginata domain and calendar release checklist · 14 December 2026

Use this checklist before the historical handoffs. The calendar-sharing directory is a snapshot. Its calendar commit db30829 is in staging. Its only unmatched commit b1974b2 records an older access problem. GitHub access to both repositories now works.

## Where work lives

| Environment | Website | API | State |
|---|---|---|---|
| Production | [ginata.co.ke/app/](https://ginata.co.ke/app/) · main 3fe0f9d | xjijou/Ginata main 1e77301 | Production login domain, legacy redirects, staff workspace, admin and signed individual listings. No new booking migration this session. |
| Staging | [staging.ginata.co.ke/app/](https://staging.ginata.co.ke/app/) · codex/staging-ui | ginata-staging-api cbd73a1 | Separate database, test data only. Production origin rejected. |
| Review | [Public 5af5d8c](https://github.com/ginataapp-debug/Ginata.application/tree/5af5d8c) | [Private 414f415](https://github.com/xjijou/Ginata/tree/414f415) | Both use codex/domain-calendar-review. Backend trees matched at 81855647639a14486c002de14faa813f72699e87. No production rollout of combined features. |

The combined branch reconciles 13 conflicting files. It preserves the production domain, Google callback, slash and query handling, staging guard, storefront routes and guest request switches. Review this pair together. Older PRs overlap. Never deploy staging_entry.py to production.

## Domain actions

- Cloudflare nameservers are active. The production root, app, admin entry, sitemap and crawler instructions respond. The Pages alias redirects app traffic. Public DNS returned NXDOMAIN for www. In Workers & Pages → ginata-application → Custom domains, add www.ginata.co.ke. Once active, test https://www.ginata.co.ke/app/?mode=signup for a redirect to https://ginata.co.ke/app/?mode=signup. Keep the existing apex and staging records. For a site-wide redirect including arbitrary files use a hostname-only Cloudflare Redirect Rule preserving path and query.
- Submit https://ginata.co.ke/sitemap.xml to Search Console. Check that HTTPS is enforced and test an old property URL with dates. No separate app, API or admin hostname is required.
- Staging uses the Preview secret STAGING_PASSWORD and browser username tester. Use a separate Ginata test login inside. Keep the browser password out of GitHub and chat. Review access to older preview URLs and restrict preview secrets to trusted branches. The browser password does not protect the direct API.
- Render staging origin is https://staging.ginata.co.ke. Test browser preflight against /api/v1/auth/login with POST. Expect 200 for this origin and 400 for production. Keep the deployment on the existing staging service. Production and staging must never share credentials.

## Acceptance before promotion

1. Use a controlled production account to test Google sign-in, logout, and a signed listing including a date query. URL generation and preflight alone do not establish a full login. Keep https://ginata.co.ke/app/ in the production Supabase redirect list.
2. Staging reported Google login disabled and the staging Gmail keys were absent. Use independent test credentials in Render staging only. Configure the staging Supabase project with its own redirect URL if enabling Google. Keep verification required. Test actual signup, reset, invitation, resend, expired code, revocation and inbox delivery.
3. On staging, use two owners, a manager, a cleaner and a viewer. Exercise manual blocking over a month boundary, partial release, imported holds, and concurrent approval. Confirm no overlap, cross-team access or duplicate reservation. Check a single listing and a revocable multi-home storefront, booking request, guest form, turnover, maintenance and readiness. Test administrator suspension, reactivation, disabled members and billing audit with disposable accounts. Never charge a live customer.
4. Recheck all themes and text scaling, phone keyboards, Android hardware and iPhone Safari. Test receipts, exports, payment reconciliation, iCal, photo durability and restore procedures. Review privacy disclosures and Play Data Safety against the actual build before signing an APK.
5. Remaining product work includes unit-level holds, transfers, guest review collection and moderation, expense attachments and reimbursements, delegated approvals, overdue reminders, delivery recovery and automatic guest communications. Treat roadmap proposals as separate work from live regressions.
6. Before releasing the booking changes, confirm a restorable backup, compare migration history and review backend/migrations/20261213_booking_calendar_storefront.sql. Do not apply staging roles, test seeds or baseline scripts to production. After approval, deploy the private backend first with intake off. Verify login, staff and availability. Release matching web code and Worker, then enable only approved features. Pause intake first if rollback is needed. Preserve reservations and the audit trail.

## Test record

The deployed staging source passed 190 backend tests on disposable SQLite and PostgreSQL, 111 Flutter tests with both switches enabled and 10 website tests. The reconciled review branch passed 193 backend tests, 111 Flutter tests, 12 website tests, Flutter analysis and both web builds. The generated staging Worker gate passed simulated requests with and without a secret. Python reported deprecation warnings. These tests did not use production records, charge customers, log into real accounts or certify hardware. Keep the release on hold until the signed-in acceptance steps above are complete.

## Preview password resolved · 14 December

Cloudflare Pages deployment 78453f7 succeeded after the owner saved the Preview secret. The staging root, /app/, /deployment.json and sample guest routes returned 401 without credentials. The browser challenge is Ginata staging. The old preview alias redirects to https://staging.ginata.co.ke/app/ for /app/. Production /app/ returned 200. No password was collected or tested. Open the staging URL with username tester and the saved Preview password, then use a separate test account inside Ginata. The previous 503 diagnosis is historical.

## Earlier staging diagnosis · 14 December

Pages 0d1e632 and Render dep-dcftk0mgekts73ebmk70 are deployed. The former preview alias now redirects to the custom domain. Live GET /app/ and /deployment.json return 503 with a missing Preview password setting. The Worker recognizes the hostname. It did not receive a nonempty string in STAGING_PASSWORD. The owner sees an encrypted secret in the dashboard, but the text does not identify which environment. Keep DNS unchanged.

1. In Workers & Pages → ginata-application → Settings, switch the environment selector to Preview. Confirm the encrypted STAGING_PASSWORD lives there. If it is missing add a fresh 40-character random alphanumeric value from a password manager. If present, re-save in Preview. Keep credentials outside tickets and chat.
2. Under Runtime use Fail closed for Preview if separately configurable. If the switch applies to both environments, assess the production availability impact first or use a separate staging project. Use Cloudflare Access for the staging custom domain and older previews as appropriate. Never assume a preview toggle covers a custom domain.
3. Redeploy codex/staging-ui after saving. Do not retry production. Verify GET /app/ on staging returns HTTP 401 plus WWW-Authenticate. The owner can then log in as tester using the saved value. Confirm the app renders with a synthetic staging account. A 503 is not a successful challenge. Do not turn off the guard.
4. Public review head 21efc03 incorporates the diagnostic and passed 13 Node checks, including the new fail-closed test. The backend still matches private 414f415.
