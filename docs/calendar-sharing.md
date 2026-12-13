# Calendar, More and home sharing

13 December 2026 · Review branch `codex/calendar-sharing` based on [PR #11](https://github.com/ginataapp-debug/Ginata.application/pull/11). No production changes. [Release record](handoff.md) · [Booking API contract](direct-booking.md)

## What to try

1. Open Calendar and choose a home. Tap one night or tap the first and last nights. Advance a month between taps if necessary. Choose **Block nights**. Review the home and the reopening date. Selecting 18 through 20 blocks three nights. A stay can start on 21. The API receives 18 as start and 21 as exclusive end.
2. Refresh and open the block. Unblock removes the **entire manual block across the home**. For an imported block, change the source calendar and sync. For a reservation, manage the stay. The current API cannot release just the middle night or hold just one unit.
3. Use Month, Week, Day or Timeline. Stay filters change which details appear. They must never make an occupied night look free. All homes summarizes activity across properties. Pick a specific home to inspect it.
4. Open **More** and search for a tool, or use the shortcuts for sharing, team tasks and messages. Open **Share homes** here or from Properties. Select one active home for its listing options. For several homes, review a single message containing a separate signed link for each. Copy it or open WhatsApp and choose the recipient yourself. Anyone with a link can open it. For a long list, copy the message or split it into batches.

## Local backend review

On the `codex/booking-backend-review` branch, **Choose nights** appears for a multi-night manual hold when the API advertises partial release. To free only the 19th from an 18–20 hold, choose the 19th as both the first and last night. The API receives `start_date=19` and `end_date=20` with the original bounds and a retry key. The 18th and 20th stay held. The whole-block Unblock action and individual listing links remain available.

With `STOREFRONT_SHARING=true`, select at least two active homes in Share homes, choose **Create one storefront link**, and confirm publication. Copy the new `/host/*` link from the preview or share it manually. Use **Manage storefront links** to revoke it. The [review handoff](handoff.md#booking-backend-and-storefront-review--13-december-2026) records migrations, local tests and the private deployment gate.

## Screen previews

These are standalone Flutter widgets with fictional data in Chromium. The surrounding navigation and modal placement can differ in the signed-in app.

| Calendar | More | Share homes |
| --- | --- | --- |
| ![Phone calendar](design/redesign-calendar.png) | ![Searchable tools](design/redesign-menu.png) | ![Active homes](design/redesign-share.png) |

![Desktop calendar with details beside the grid](design/redesign-desktop.png)

## Paste into the other Codex account

> In xjijou/Ginata, compare the actual Render commit and Supabase migration history to the 13 Dec release record. Read https://github.com/ginataapp-debug/Ginata.application/blob/codex/calendar-sharing/docs/calendar-sharing.md and the linked direct-booking.md. Preserve local work. Use review branches and isolated staging. First verify existing block, share and Gmail behavior. Implement atomic partial release, then the v1 request-to-book contract, then revocable collections as separate PRs. Keep existing signed links working and Gmail HTTPS as default. Test PostgreSQL concurrency, tenant isolation, iCal, role permissions and duplicate retries. Report schema differences, exact migrations, test evidence and rollback in docs/handoff.md. Return PR links and sample sanitized responses to the web team. No production changes or provider switches without release approval.

## Render and Supabase checklist

**Baseline.** Read-only inspection of the live Render OpenAPI schema showed property share-link and signed listing, calendar, external-blocks, POST blocks and DELETE blocks/{block_id}. It did not advertise partial release, collections or the request-to-book contract. Verify private code and DB directly before writing migrations. The prior rollout reports staff and unit migrations already applied. Leave the 18 legacy unit capacities unchanged pending owner review. Existing whole-home blocks and multi-link messages require no new DB tables.

1. **Calendar reliability.** Rehearse concurrent manual booking, blocked dates, imported feeds, booking acceptance and unblocking against the same property on PostgreSQL. Verify consistent locking order across writers. Confirm tenant and role on every mutation. Keep imported blocks read-only. Confirm local dates, adjacent checkout, identical retries, same-day turnaround, multi-unit occupancy, expired sessions and refreshed iCal exports.
2. **Proposed partial release.** Add POST `/api/v1/properties/{id}/blocks/{block_id}/release` with inclusive start_date, exclusive end_date, expected original bounds and Idempotency-Key. Lock the tenant property and manual block in one transaction. Reject stale edits with 409 and invalid subranges with 422. Remove, trim or split, returning remaining blocks and their IDs. Preserve stable iCal identity for the retained segment and assign a new UID to a split segment. Example [18,21) minus [19,20) leaves [18,19) and [20,21). Never ask a phone to delete and recreate blocks. Add a persisted deduplication record if none exists. Coordinate a later UI change after contract tests. Unit-level holds require a separate inventory design.
3. **Guest requests.** Follow [v1](direct-booking.md) exactly for signed details, quotes, requests, booking settings and the owner inbox with accept/decline. Add only missing schema for settings, quotes, requests and deduplicated events. Enforce expiration, rate limits, capacity and price checks. Pending requests do not reserve availability. Concurrent approvals for the last unit must create one stay, one guest form and one turnover workflow. Mail retries must never create a second stay.
4. **One URL for several homes.** Proposed owner-only POST `/api/v1/listing-collections` with ordered property IDs. Validate ownership, active status and explicit publication. Store a high-entropy token digest, organization, revocation and ordered membership with unique collection/property pairs. Provide an owner revoke action. GET by token returns only approved public listing fields and links. Recheck publication and ownership on each read. Return 404 for revoked links. No guest data, precise address, private photos or instructions. Web team must add a Pages Worker route and _routes.json entry for `/host/*`, no shared caching of revoked content, and a share option for this URL.
5. **Database release.** Rehearse additive migrations on isolated PostgreSQL. Index tenant/status and property/date lookups where relevant. Use foreign keys, unique retry keys and RLS with no direct anon/authenticated grants on internal tables. Verify rollback and backup availability before any production migration. Check free-plan usage, connection headroom and cold-start retries. No paid service is required just to try the current UI.

## Brevo decision

Keep Gmail HTTPS for verification, password reset and invites. No Supabase Auth change is required for these app-managed codes. The inspected backend accepts only gmail or smtp. Render Free blocks standard outbound SMTP ports 25, 465 and 587. A working Brevo account alone does not enable delivery in this code.

Optional later work for booking mail only: implement an explicit server-side routing option using POST `https://api.brevo.com/v3/smtp/email`. Verify sender/domain and DKIM/DMARC. Only after implementation configure proposed Render secrets `BREVO_API_KEY` (API key, not SMTP credentials) and `BREVO_FROM_EMAIL`. Never put keys in Pages, Flutter, logs or Git. Test successful delivery, rate limits, timeouts and deduplicated retries with controlled recipients. Avoid blind provider failover after ambiguous delivery. Switch booking mail back to Gmail on regression.

## Release and evidence

- Review #11 before this branch. If squash merged, replay only this branch's changes on the merged main. Keep DIRECT_BOOKING disabled in both build and Worker until v1 passes staging. For new APIs deploy approved additive schema, then Render, then Pages with matching GINATA_API_ORIGIN. Roll back the flag and Pages first, then Render. Preserve data.
- Local verification covered 87 Flutter tests, seven focused backend tests, six Worker tests, mocked guest flows at 320, 390 and 1280 pixels and a release web build using a placeholder API. Dart analysis reported nine pre-existing informational findings. No live mail, guest request, calendar write or physical device test.
- Before release use an owner and restricted staff account on staging. Check blocking after a second device books a night, imported holds, network failures, cross-month selection, filtered views and mobile keyboard navigation. Verify link previews, WhatsApp handoff on real devices, and registration/reset/invite delivery to controlled inboxes. Record commit IDs, environment, outcomes and any remaining failures.
