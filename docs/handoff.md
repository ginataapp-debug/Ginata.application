# Ginata development handoff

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
