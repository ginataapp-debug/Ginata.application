# Ginata team operations and appearance

## Implemented on the review branch

- [x] Owners open **More → Team operations** on mobile or **Settings → Team operations** on desktop. From there they can invite a teammate, assign properties, choose a default cleaner, assign individual tasks, and resolve maintenance.
- [x] Invite links open the browser app directly. Staff join with the invited email and then sign in with their own account. When mail delivery is unavailable, the invitation screen provides a link the owner can copy.
- [x] **My work today** shows assigned properties, due and upcoming work, and completed work. Staff start tasks, save each turnover checklist item, mark the turnover ready, and report issues. Reported issues create maintenance tasks for the owner to review and assign.
- [x] Confirming a booking creates one turnover task linked to that reservation and due on checkout day. If a default cleaner is assigned, the task appears in their workspace. A same-day next arrival sets the time to finish by and makes unfinished work overdue once that time passes. Rescheduling updates pending work, cancellation removes it from the staff queue, and recording checkout reuses the same task.
- [x] Hosts see readiness and overdue work in Team operations. Staff receive a notice when a new assignment appears while their workspace is open. The workspace refreshes on resume and every minute while visible.
- [x] The marketing website and in-app Settings show visual options for Current Ginata, Sage Glass, and Boutique Stays. More puts Settings and Team operations first.

## Access and rollout

- Team management uses the existing Premium entitlement. The owner controls invitations and assignments. Staff, manager, and accountant roles use the assigned-work workspace. Viewer accounts are read-only. More detailed manager delegation and finance roles require a permissions design before rollout.
- The staff API scopes each workspace to the signed-in account, organisation, and property membership. Staff access to owner-wide reservations, guests, finances, or subscription routes is blocked. Public token links and personal account endpoints retain their existing access rules.
- This change adds the `staff_property_assignments` table and `staff_task_alerts` tables and nullable task fields through the existing startup migration path. Review the same change in the separate Render source repository before deploying the web frontend. Test the migration with a staging PostgreSQL database and check owner/staff routes there.
- The pilot uses East Africa Time. Turnovers become actionable at scheduled checkout for bookings without recorded check-in, or when checkout is recorded. A checked-in stay stays blocked until the host records checkout. Late checkout preserves an already-missed deadline.
- Deactivating a staff account revokes sessions and removes its property assignments. Open work is released for reassignment. Moving a worker to Viewer removes unfinished task assignments and the default-cleaner designation while preserving read-only property access.
- Checklist taps update one item at a time so changes from two sessions do not overwrite untouched items.
- Owners can choose **Create upcoming turnover tasks** to fill missing tasks for up to 100 confirmed or checked-in stays with checkout in the next 90 days. It can be repeated until there are no missing tasks. Historical bulk import and per-property time zones remain follow-up work.
- New automatic and manual assignments queue a generic email to the assigned worker. The Render worker checks eligibility before sending and retries failed sends after 2, 4, and 8 minutes. The owner sees queued, sent, or failed. Sent means the transport accepted the message. Delivery can pause while Render is asleep. A crash after the provider accepts a message and before the result is committed may send it again.
- Invitations are email-bound and single-use. For staging, set the app base URL to the frontend origin, then confirm the invitation opens at `/app/?invite=…`.

## Reconciled branch verification

- PR #2 preserves the current Admin Console shortcut and opens desktop Settings in the lazy workspace. PR #3 includes the same navigation and the owner and staff workspaces.
- The backend suite passed 151 tests, including five staff tests using temporary SQLite organisations and separate local sign-in sessions. The tests cover role boundaries, assignment, deduplication, rescheduling, cancellations, readiness, maintenance, checkout timing, and staff access revocation and reactivation.
- Flutter passed 62 tests, including responsive navigation and the staff checklist interaction. The Cloudflare Pages package compiled locally.
- In Chromium, a desktop owner and a phone-sized staff session signed in independently against the local FastAPI backend. The owner opened Settings and Team operations and filled in missing turnover work. A second backfill found zero tasks to create. The staff account saw its assigned property, completed the turnover checklist, and the owner saw Ready after refreshing. A second staff account had no assigned tasks. The staff email tests used a mocked transport to verify retries, cancellation and reassignment. Production mail and PostgreSQL were outside these local checks.
- Production has its own Gmail delivery and signup cutoff. Apply the PR #3 staff backend diff to that running source branch. This review leaves out the earlier duplicate email transport change.

## Verification for the maintainer

The latest rollout handoff identifies `codex/staff-release-reconciled` on the release owner's machine as the candidate, including private task conversations and `backend/migrations/20261213_staff_task_messages.sql`. Use that branch for staging. The local test below was run on PR #3, so run it again on the candidate before relying on its result.

In a disposable backend test environment with OpenSSL on PATH, install `aiosmtpd==1.4.6` and run `python -m backend.tests.manual.staff_starttls_acceptance` from the repository root. Copy the script from this branch if needed. It creates a temporary database and trusted localhost SMTP listener. The check passed for invitation delivery and acceptance, delivery only to the assigned cleaner, assignment isolation, and checkout through Ready. This uses temporary SQLite and a local mail sink. Staging still needs PostgreSQL migration, task conversation access checks, and Gmail API delivery to an authorized test inbox. Keep SMTP fixture settings local.

After staging passes, apply the additive staff migration to the intended database, deploy Render with the existing Gmail and iCal settings, and verify its revision and staff routes before publishing the matching Cloudflare build. Run the staff pilot in a disposable Premium workspace.

1. Create a Premium owner and two test staff members. Assign only one to a property and designate them as default cleaner.
2. Confirm a booking on that property and a second one with same-day arrival. Check the assigned staff member sees the task and cutoff and the other staff member sees neither booking's work.
3. Change checkout and cancel a different booking. Check the task retains its ID after rescheduling and leaves the queue when cancelled.
4. On a phone, confirm a checked-in stay blocks its turnover until the host records checkout and a missed arrival shows **Needs attention**. Start the turnover, complete the checklist, and confirm the owner sees **Ready**. Report a property issue and check that **Needs attention** appears until the owner resolves it.
5. On staging, backfill a booking that predates staff automation. Run the action twice and confirm the second run creates zero tasks. Check the default cleaner receives one alert, another worker receives none, and cancelled assignments skip delivery. Verify a Gmail password-reset and a signup verification code independently with a controlled mailbox.
6. Reload each theme on the marketing site and app, then check the More navigation on mobile and Settings on desktop.

## Remaining product work

1. Verify production invitation, verification, reset, and staff assignment email. Browser push and owner-triggered retry after delivery exhausts its attempts remain follow-up work.
2. Add delegated manager assignment and approvals, staffing history, and reminders for overdue work.
3. Add direct booking to the guest-facing property pages already live on the released web baseline. Test availability conflicts before accepting a reservation.
4. Save one token-linked guest review per completed stay and show it in the host workspace.
5. Build expense receipts, staff reimbursements, and approval flows on top of the existing finance ledger.
