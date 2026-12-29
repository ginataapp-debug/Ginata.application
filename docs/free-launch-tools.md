# Ginata launch tools on a zero budget

## Search Console

1. Sign into https://search.google.com/search-console/ with the Ginata owner account. Check the property selector first. If ginata.co.ke already shows as verified, skip to step 4.
2. Choose Add property, then Domain. Enter ginata.co.ke without https or a slash. Select Continue.
3. If Google offers Cloudflare, sign into the correct domain account and approve only the ownership verification record. Otherwise choose TXT and copy the google-site-verification=… line. Add that exact TXT at @ on ginata.co.ke. Leave all existing mail records untouched. Click Verify. Leave the TXT in place after success. The old repository HTML file is unconfirmed and should stay unpublished.
4. Under Sitemaps submit https://ginata.co.ke/sitemap.xml. Inspect the homepage and /download. Avoid submitting private, signed or guest-specific URLs.

## Brevo

The Ginata account has draft workflow 1. Manually enrol only hosts who opted into setup emails after reviewing and activating it. Template 1 introduces Homes. After two days template 2 covers checking Calendar and avoiding duplicate entries. There is no automatic host import. Confirm unsubscribe behaviour, sender and reply address with a controlled test before activation. If changing the source templates, check the workflow copies independently. Do not use guest addresses for marketing. Keep marketing paused when account mail needs the quota.

Staging account mail uses a different path. Save a dedicated Brevo API key in Render as BREVO_API_KEY for ginata-staging-api only. Deploy staging, then use a disposable inbox to check verification, reset, Premium invitations and revocation. A successful HTTP response alone cannot establish delivery. Do not share passwords or codes.

## Prepared integrations

No new subscription or external telemetry is required for the baseline checks.

- GA4 stays disabled with an empty id in the public metrics script. Before enabling, create a Google Analytics web stream for https://ginata.co.ke, disable enhanced measurement and advertising features, review privacy copy, then insert its G- identifier. Confirm no requests before opt-in or on private routes. Check page_view, signup_click and apk_download_click in Realtime. Clicks are not completed signups, installs or paying hosts.
- Sentry is optional backend monitoring. Review and port the patch to the backend's actual deployment branch before enablement. Use the single-user Developer plan without billing, install backend/requirements-monitoring.txt alongside normal requirements and save GINATA_SENTRY_DSN on staging. Set GINATA_ENABLE_SENTRY=true only after review. The two generic fault labels deliberately omit stack traces, messages, user data and request fields. No performance tracing or replay. Unset the enable flag and restart to stop reporting.
- Cloudflare Web Analytics already loads on public marketing pages. Do not add a second beacon. A script check cannot confirm visits appear in the dashboard.

## Repeatable checks

Run from the repository root with the test dependencies installed.

    python scripts/check_public_launch.py
    python scripts/check_public_launch.py --apk
    python scripts/test_site_metadata.py
    node scripts/test_metrics.cjs
    python -m pytest -q backend/tests/test_error_monitor.py backend/tests/test_auth.py backend/tests/test_email_delivery.py backend/tests/test_staff_workspace.py

The APK check uses a pinned release digest. Update it and the version assertions during a release. The SDK test skips if the optional dependency is absent. Avoid recording sensitive request data in any monitoring product.
