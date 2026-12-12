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
- This change adds the `staff_property_assignments` table and nullable task fields through the existing startup migration path. Review the same change in the separate Render source repository before deploying the web frontend. Test the migration with a staging PostgreSQL database and check owner/staff routes there.
- The pilot uses East Africa Time. Turnovers become actionable at scheduled checkout for bookings without recorded check-in, or when checkout is recorded. A checked-in stay stays blocked until the host records checkout. Late checkout preserves an already-missed deadline.
- Deactivating a staff account revokes sessions and removes its property assignments. Open work is released for reassignment. Moving a worker to Viewer removes unfinished task assignments and the default-cleaner designation while preserving read-only property access.
- Checklist taps update one item at a time so changes from two sessions do not overwrite untouched items.
- Existing bookings get a turnover task when re-confirmed, rescheduled, or checked out. Retrospective bulk backfill, per-property time zones, and off-app delivery remain follow-up work.
- Invitations are email-bound and single-use. For staging, set the app base URL to the frontend origin, then confirm the invitation opens at `/app/?invite=…`.

## Reconciled branch verification

- PR #2 preserves the current Admin Console shortcut and opens desktop Settings in the lazy workspace. PR #3 includes the same navigation and the owner and staff workspaces.
- The backend suite passed 150 tests, including four staff tests using temporary SQLite organisations and separate local sign-in sessions. The tests cover role boundaries, assignment, deduplication, rescheduling, cancellations, readiness, maintenance, checkout timing, and staff access revocation and reactivation.
- Flutter passed 61 tests, including responsive navigation and the staff checklist interaction. The Cloudflare Pages package compiled locally.
- In Chromium, a desktop owner and a phone-sized staff session signed in independently against the local FastAPI backend. The owner opened Settings and Team operations. The staff account saw its assigned property, completed the turnover checklist, and the owner saw Ready after refreshing. A second staff account had no assigned tasks. Production mail and PostgreSQL were outside this local smoke test.
- Production has its own Gmail delivery and signup cutoff. Apply the PR #3 staff backend diff to that running source branch. This review leaves out the earlier duplicate email transport change.

## Verification for the maintainer

1. Create a Premium owner and two test staff members. Assign only one to a property and designate them as default cleaner.
2. Confirm a booking on that property and a second one with same-day arrival. Check the assigned staff member sees the task and cutoff and the other staff member sees neither booking's work.
3. Change checkout and cancel a different booking. Check the task retains its ID after rescheduling and leaves the queue when cancelled.
4. On a phone, confirm a checked-in stay blocks its turnover until the host records checkout and a missed arrival shows **Needs attention**. Start the turnover, complete the checklist, and confirm the owner sees **Ready**. Report a property issue and check that **Needs attention** appears until the owner resolves it.
5. Reload each theme on the marketing site and app, then check the More navigation on mobile and Settings on desktop.

## Remaining product work

1. Verify production invitation and password-reset email, then add durable staff email or push alerts with retry and delivery tracking.
2. Add delegated manager assignment and approvals, staffing history, and reminders for overdue work.
3. Build guest-facing shareable property pages and direct booking. Test availability conflicts before accepting a reservation.
4. Save one token-linked guest review per completed stay and show it in the host workspace.
5. Build expense receipts, staff reimbursements, and approval flows on top of the existing finance ledger.
