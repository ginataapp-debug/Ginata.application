# Ginata development handoff

**Updated 12 December 2026.** Start on `ginataapp-debug/Ginata.application` → `main`. Read this checkpoint, then use the [roadmap](ginata-product-roadmap.md) for feature requirements and release checks.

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
- **Design evidence.** [Staff phone and host readiness mockup](design/staff-workspace.png) uses fictional data. It illustrates task acceptance, checklists, issue reporting, and a host readiness view. The team operations branch implements the first version of this flow.

## Verification and release boundaries

- Scoped Flutter analysis passed. All 56 Flutter tests passed, including appearance persistence, the avatar editor, and multipart upload and removal with a mocked API.
- The Pages package built locally. Chrome loaded the packaged website and Flutter web app on the same origin and rendered both new palettes. The marketing selector, persistence after refresh, cross-tab update, and staff prototype were browser-tested.
- Signed-in photo upload and removal still need a live test with an authorized account. Android device smoke testing and a signed APK are pending. The web release does not publish an Android build.
- The prior backend test run had 140 passes and six failures caused by a hard-coded Windows path. In a temporary Linux-adapted copy, all 16 tests in the affected module passed. The team operations branch makes those tests portable.
- Cloudflare Pages serves the site and web app from this repo. The API is on Render and uses Supabase. Treat the Render deployment repository and database as separate ownership boundaries. Confirm the backend branch with its maintainer before proposing any release. The uploaded backend snapshot at `ed26438` matched this repo's backend and schema at the previous checkpoint. The live backend branch has not been compared.

## 12 December refresh and Settings follow-up

- PR #2 has been reconciled with live web commit `b923d34`. Desktop Settings opens as a workspace tab, and the Admin Console shortcut from main remains available to verified Super Admins. Tabs load on demand and supported open tabs refresh on resume and once a minute while visible.
- The web splash releases as soon as Flutter paints. The web build detects a newer revision and lets the host choose when to load it.
- For email, follow the production checkpoint above. The reset API now accepts requests, and the existing Gmail provider and signup cutoff belong to the Render source repo. [Gmail delivery review](https://github.com/ginataapp-debug/Ginata.application/pull/4).

## PR #2 and #3 rollout handoff

- Start with the [team operations plan and test checklist](ginata-staff-implementation-plan.md). The new staff workspace, assignments, turnover checklist, and property readiness are reviewed in [PR #3](https://github.com/ginataapp-debug/Ginata.application/pull/3), which includes the reconciled [PR #2](https://github.com/ginataapp-debug/Ginata.application/pull/2).
- Review and merge PR #2 first. Retarget PR #3 to main when the base is merged, then confirm the review diff still contains only the intended changes.
- Port the `backend/` changes from PR #3 to the branch that Render deploys in `xjijou/Ginata`. Use its current backend as the starting point so production Gmail delivery, the signup verification cutoff, and iCal changes are preserved. The staff review excludes the older standalone email transport patch.
- On staging PostgreSQL, validate the startup migration for `staff_property_assignments`, `staff_task_alerts`, and the nullable `operational_tasks.staff_id` and `checklist` fields. Verify that the backend publishes `/api/v1/team/operations` and `/api/v1/team/my-work`. Run the acceptance sequence with a Premium owner and two staff accounts including staff invitation delivery, property isolation, turnover completion, and revocation.
- Release the backend before the matching web build. PR #2 can ship separately. After PR #3 ships, match the Cloudflare revision marker to the reviewed commit and repeat a small owner and staff smoke test with authorized accounts. Record both deployed SHAs and the staging and production results here.
- Outstanding capabilities include browser push, delegated manager assignment, guest reviews, and public direct booking.

## Latest release check and staff hardening

- Cloudflare's public revision marker returned `b923d342`. [Admin PR #5](https://github.com/ginataapp-debug/Ginata.application/pull/5) was a draft, and the Render OpenAPI schema had neither the new admin billing endpoint nor the new staff workspace endpoint. The Admin Console redesign and its billing actions remain review changes.
- The live reset endpoint returned HTTP 200 for a non-deliverable test address. That proves the request passed the configuration check, while actual signup and reset delivery need a controlled inbox test. The live Gmail setup stays with the Render source repository.
- The staff release now respects checkout time and same-day arrival cutoffs in East Africa Time. Checked-in stays require recorded checkout before the cleaner can start. Staff deactivation or downgrade releases unfinished work, and checklist changes update one item at a time. See the [staff acceptance checklist](ginata-staff-implementation-plan.md).
- Review PR #2 then #3, port the staff API onto the current Render backend, run staging PostgreSQL and real invitation acceptance, and deploy Render before Cloudflare. For the separate admin release, follow the [PR #5 rollout checklist](https://github.com/ginataapp-debug/Ginata.application/blob/codex/ginata-admin-console/docs/ginata-admin-console-handoff.md).

## Staff email and upcoming booking tasks

- Apply the PR #3 staff changes to the active backend in `xjijou/Ginata`. Keep its Gmail implementation, sender credentials, signup verification cutoff, and iCal behavior. The staff worker calls the existing transactional `send_email` function and does not select or configure a mail provider. The new outbox table is created by the existing startup schema path.
- On staging PostgreSQL, test the new `POST /api/v1/team/turnovers/backfill` action and confirm repeated requests create no duplicates. Test one automatic and one manual assignment. Confirm only the assigned worker receives an email and the owner can see delivery status. Check failed-send retries and cancellation suppression.
- Verify Gmail signup verification, password reset, and staff invite delivery in the same authorized test inbox run. Deploy the Render backend first, confirm the worker is active and the new routes are visible, and release the matching Cloudflare site afterward. See the [staff checklist](ginata-staff-implementation-plan.md) for test cases and known delivery limits.
- The separate [Admin Console PR #5](https://github.com/ginataapp-debug/Ginata.application/pull/5) fixes suspension and reactivation without changing individual staff access. When porting it, apply only the session-issuance guard in `auth.py` alongside the admin route change. Keep the existing verification and Gmail code in the active backend.

## Open work in priority order

| Priority | Work | First check or completion criterion |
|---|---|---|
| Release acceptance | Live themes and avatar, then Android | Verify the exact Pages revision, test signed-in appearance switching and avatar upload/removal, and test a real Android device. Check whether removing a photo should also delete its stored file and reclaim quota. |
| Access and auth | Staff workspace rollout and account recovery | Review the owner-only API boundary and scoped staff routes with the Render maintainer. Verify invitation and reset delivery with staging accounts. |
| Booking | Photo-first public listing and request-to-book | Keep iCal links separate from guest links. A request appears in Stays. Approval rechecks availability atomically, and overlapping confirmations for one unit cannot both succeed. |
| Staff operations | Staging acceptance, manager delegation and external alerts | Test the workflows in the saved plan. Add delivery tracking and permissioned manager assignment. |
| Guest follow-up | Saved reviews and private guest pages | After checkout, a guest can submit one review through a private link. The host can see it on the correct property. |
| Finance and documents | Expenses, receipts, reimbursement, reports, and delivery | Add expense receipt and approval flow on top of the ledger. Preserve PDF logo proportions and use consistent financial totals in apps and exports. Verify production email delivery and show accurate status. |
| Distribution and product | Signed APK, pricing, and marketing accuracy | Publish a signed Android release, test upgrade installation, connect the download button, and verify the plans shown on the website against actual entitlements. Keep the marketing preview aligned with the app. |
| Operational reliability | Portable tests, calendar sync, storage, and billing | Run the portable checks in CI, show stale calendar feeds, test durable storage and restoration, and verify M-Pesa callbacks and reconciliation before offering guest payments. |

Keep proposed plan upgrades in the [roadmap](ginata-product-roadmap.md) until the capabilities and entitlements are tested. Suggested split is direct booking and day-to-day hosting for Pro and staff automation, approvals, and owner reporting for Premium.

## How to pick up the work

1. Open the [GitHub handoff issue](https://github.com/ginataapp-debug/Ginata.application/issues?q=is%3Aissue+%22Ginata+web+release+handoff%22) and follow the linked changes and latest checkpoint.
2. For the next fix, make a branch from the appropriate repository and open a draft PR. Record the deployed revision, what changed, exact test results, what is still blocked, and the first action for the next person.
3. Keep frontend and backend PRs paired when a change spans both. Confirm the deployment order with the service owner. For independent work, use separate branches and link them in the handoff issue.

> Continue Ginata from the branch and checkpoint in the handoff issue. Read the roadmap, reproduce the first unresolved item, check the current branch and deployed revision, then update the handoff with what passed and the next step.
