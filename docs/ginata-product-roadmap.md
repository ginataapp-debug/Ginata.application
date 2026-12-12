# Ginata product roadmap

## Product direction

Ginata should let a host publish a property, receive a direct booking, coordinate the stay with staff, and see what the property earned after expenses. The guest uses a branded mobile-friendly website. The host runs the booking and the property from the existing Ginata app.

The current app already has property photos, units, reservations, calendar conflict checks, guest check-in links, tasks, staff invitations, an expense ledger, reports, and branded documents. Extend those workflows so a direct booking, its cleaning task, its expenses, and its receipt all appear under the same property and reservation.

## 1. Professional property sharing and direct bookings

### What the host shares

Add **Publish booking page** and **Share property** to the property workspace. Before publishing, the host previews the page and chooses the cover photo, gallery order, public description, approximate location, house rules, amenities, guest capacity, pricing, and cancellation terms. The page has a short address such as `/stay/karen-garden-loft`. Preserve that address when the host renames the property, and let the host pause or unpublish the page.

The shared link includes a cover-photo preview and a short description for WhatsApp and other apps that support link previews. On mobile, Ginata can also offer to share the actual cover image with a caption. On web, provide **Copy booking link** and **Share to WhatsApp**. The page remains complete if a messaging app omits the preview.

> **Karen Garden Loft**
>
> Nairobi, Kenya · Sleeps 2 · From KES 15,000 per night
>
> View photos, check your dates, and request a stay directly with the host.

The page displays the nightly price, cleaning fee, applicable taxes, and full total before submission. It shows availability without revealing other stays, guest names, private calendar URLs, internal notes, or door codes. The host can release exact directions in the confirmed guest's check-in guide.

### How the booking reaches the app

1. **Guest checks dates.** The page uses Ginata's availability data for that property or unit, including confirmed bookings, host blocks, and imported calendar blocks. Show check-in and check-out times in the property's time zone.
2. **Guest requests a stay.** They enter dates, party size, name, email, and phone. Show the price breakdown, capture acceptance of the displayed terms, and send a reference and status link. A Ginata account is optional for the guest.
3. **Host sees it in Ginata.** Create a pending request in the existing Stays workspace with a **Direct website** source. Add a bell notification, guest details, the quoted total, and **Approve** or **Decline** actions. Show pending requests distinctly in the calendar.
4. **Host confirms.** A pending request leaves the dates open. On approval, recheck availability and commit the booking atomically with a safeguard against overlapping approvals. If the dates were taken, keep the request unconfirmed and let the host offer alternatives. Expire stale requests and tell guests clearly when approval is still pending.
5. **Guest and staff get the next steps.** Send the guest a confirmation, reference, check-in link, and payment instructions where applicable. The confirmed reservation blocks the dates, starts the staff workflow below, and becomes available to the existing invoice, check-in, and checkout workflows.

**Release checks.** Retrying a form creates one request. Two simultaneous approvals cannot confirm the same unit for overlapping dates. Checkout and a same-day arrival can coexist. Confirmed cancellations release availability. Disabled pages stop taking requests. Test the actual WhatsApp preview, mobile booking flow, and app notification. Imported iCal availability can lag, so show sync freshness to hosts and surface stale feeds during review.

### Add after request-to-book works

- **Instant booking and deposits.** Let hosts enable instant booking per property. Hold dates briefly during checkout, verify payment with the provider, and confirm once. Define how late payments, expired holds, duplicate callbacks, failed payments, and refunds are handled. Track guest deposits and balances separately from Ginata subscription payments.
- **Guest self-service.** Add a private booking page for status, dates, receipts, check-in forms, directions, and cancellation requests.
- **More ways to sell.** Add a branded host page with all published listings, a QR code for business cards, referral links for agents, and support for weekend rates, seasonal prices, minimum stays, promo codes, and add-ons such as airport pickup.

## 2. Staff accounts and daily work

Staff use Ginata in their phone browser with their own login. Reuse the invitation system so an owner can choose a role, assign one or more properties, and send a sign-in link. After sign-in, staff land on **My work today** and can see only their assigned properties and tasks assigned or offered directly to them. Owners and managers with explicit task-management permission can assign and coordinate work within their scope. Enforce the same restrictions in the API, including when someone opens a task link directly.

| Role | What they can do |
|---|---|
| **Owner** | Publish properties, manage staff and access, approve spending, review portfolio finances, and change business settings. |
| **Property manager** | Handle bookings and guest communications for assigned properties, coordinate turnover, and approve expenses within a limit the owner sets. |
| **Front desk** | See arrivals and departures, check guests in or out, and send approved guest instructions. |
| **Housekeeping** | See assigned units and turnover times, run a checklist, upload completion photos, report damage or low stock, and mark the unit ready. |
| **Maintenance** | See assigned work orders, log the fix and time spent, and submit receipts. |
| **Finance** | Review expenses and guest payments, reconcile totals, and export permitted reports. |

### Booking automation and task completion

1. **Set responsibility per property.** An owner or manager chooses who handles arrivals, housekeeping, and exceptions. Set defaults by role and property, with an optional backup. Route tasks without an eligible assignee to the manager for assignment.
2. **Create tasks when a booking is confirmed.** Apply the property's enabled task templates, such as preparing the unit before arrival, coordinating check-in, and cleaning after checkout. Link each task to the reservation and unit and calculate deadlines in the property's time zone. Alert only the people responsible through the Ginata bell and send an email with a sign-in link so they can see the alert even when the browser is closed.
3. **Let people take and finish work.** Owners and authorized managers can assign tasks to themselves or staff. Staff can accept tasks offered to them, start work, check off steps, attach completion photos, and mark their assigned tasks **Done**. If an offer goes to more than one eligible person, only one can claim it. Show the assignee, status, and completion time to the host.
4. **Track turnover and maintenance.** At checkout, release the scheduled turnover task for work and ensure its deadline is before the next arrival. Reuse that task if the checkout event is retried. Completing the turnover marks the unit **Ready** if there are no blocking issues. A reported issue can create a linked maintenance task and mark the unit **Needs attention** if it affects the next stay. Flag overdue work for the host or manager.
5. **Handle booking changes.** Moving or cancelling a booking updates or cancels its outstanding tasks and alerts affected staff. Preserve completed work in the history. Deduplicate tasks and alerts when booking events or delivery attempts are retried.

**Release checks.** Test phone-browser sign-in, invitation expiry, removal, and reassignment. A staff member cannot see another person's task or an unassigned property, including through a direct link. Confirming a booking creates one set of tasks and alerts the right people. Test task claiming, completion, rescheduling, cancellations, and blocked turnover. Guest contact details and revenue require separate permission. Expense submitters cannot approve their own reimbursements. Log changes to access, assignments, task completion, bookings, approvals, and reimbursements.

## 3. Property expenses and profitability

Put **Add expense** on each property, on relevant tasks, and in Finance. Prefill the property and let the user attach the expense to a unit, reservation, or task. Reuse the existing ledger fields for date, amount, category, vendor, payment method, reference, attachment, and notes. Keep KES for the first release so portfolio totals stay comparable.

| Category | Examples |
|---|---|
| **Cleaning and laundry** | Turnover fees, linen washing, deep cleaning |
| **Supplies and inventory** | Toiletries, welcome items, linen, kitchen replacements |
| **Utilities and connectivity** | Electricity, water, gas, internet |
| **Maintenance and repairs** | Plumbing, appliance servicing, emergency callouts |
| **Staff and contractors** | Wages, reimbursements, one-off labour |
| **Management and channel fees** | Agent commission, platform fees, payment charges |
| **Property overhead** | Rent, service charges, insurance and permits |
| **Furniture and equipment** | Beds, furniture and appliances, with a separate capital-purchase tag for reporting |

1. **Capture.** Owners can record routine costs directly. Staff can submit an expense with a receipt photo or PDF, an optional M‑Pesa reference, and whether the business or the employee paid.
2. **Review.** The manager or owner approves, rejects with a reason, or requests a correction. Flag possible duplicates using the property, amount, date, and reference. Store receipts privately and check permission at download.
3. **Reimburse and reconcile.** Track reimbursement separately from approval and record its payment date and reference. A reimbursement settles the original cost. It should never create a second expense. Preserve an audit trail for edits and reversals.
4. **Report.** Show booked revenue, verified collections, balances due, approved operating expenses, and reimbursements owed as distinct figures. Offer per-property and portfolio reports, monthly category comparisons, and PDF/CSV exports. Count commissions once whether they come from the reservation calculation or the expense ledger.

**Example.** A cleaner buys KES 1,200 of supplies for Karen Garden Loft and attaches the receipt to the turnover task. The manager approves it. Finance records the M‑Pesa reimbursement. The property report shows KES 1,200 of supplies expense and no reimbursement balance remaining.

**Add later.** Recurring rent and internet entries with review before posting, shared-cost allocation across properties, monthly budgets and overspend alerts, receipt scanning with user confirmation, vendor history, and accountant exports. Define the allocation rule and how edits affect prior periods before rolling out shared costs.

## 4. Guest reviews after checkout

1. **Invite the guest after the stay.** When Ginata records checkout for a completed reservation, queue one review invitation to the booking contact. Use a private, expiring link tied to that reservation. The guest can open it on their phone without a Ginata account. Cancelled bookings and no-shows are ineligible.
2. **Save the review.** Ask for a 1–5 star rating and an optional comment. Save it against the reservation and property with the submission date. Allow one review per reservation and show a confirmation after submission. Retries must neither create duplicates nor send repeat invitations.
3. **Show it to the host.** Add **Reviews** to the property workspace with recent entries, average rating, and a link to the related stay. Alert the host when a review arrives. Keep reviews private to the host and authorized managers in the first release. If public testimonials are added later, ask the guest for permission before publishing their review.

**Release checks.** A checked-out guest can submit a review, and the host can find it on the correct property after signing out and back in. An expired link or ineligible booking cannot submit a review. The review page never exposes other reservations or guest contact details.

## 5. Product polish and new improvements

| Improvement | What to build |
|---|---|
| **Professional documents** | Unify invoices, receipts, subscription receipts, and finance PDFs. Preserve logo proportions, use consistent A4 spacing and page breaks, and show deposits, paid amounts, and balances clearly. |
| **A calmer green design** | Share the forest-green and sage palette across the app and guest pages. Use restrained translucent elements on navigation and keep forms and finance tables high-contrast. Build the marketing preview from real app screens populated with fictional data. |
| **Useful notifications** | Put booking requests, staff assignments, upcoming turns, approval requests, reviews, and trial or renewal reminders in the bell. Link each one to the action and avoid repeat alerts for the same event. Use email for booking assignments and changes. Consider browser push later. |
| **A real Android download** | Publish a signed, versioned APK and connect the marketing Download button directly to it. Test a fresh install and an update. |
| **Calendar and pricing** | Show per-source sync health and last successful sync. Add owner blocks, day/week views, gap-filling offers, and occupancy and average daily rate trends. |
| **Guest experience** | Add a pre-arrival checklist, a branded house guide, support contact, and optional upsells. |
| **Owner insights** | Add a weekly digest for occupancy, confirmed bookings, collections, costs, and issues needing attention. Add property comparisons and direct booking conversion once enough data exists. |

## Appearance and profile upgrade

Current Ginata, Sage Glass, and Boutique Stays are available in the Flutter app under **Settings → Appearance**. The website appearance picker changes the marketing site and its interactive workspace preview. The marketing site and web app share the preference on the same browser and origin. Android saves its choice on the device. Keep appearance choices available on every plan.

- **Current Ginata** keeps the familiar workspace arrangement.
- **Sage Glass** uses pale green surfaces and puts today's schedule ahead of the revenue panel.
- **Boutique Stays** uses warm cream, serif headings, and a hero card for a property with a cover photo.

Keep backgrounds static by default. If motion is added later, animate only a small isolated layer with opacity or transforms, respect reduced motion, and test scrolling and battery use on lower-end Android hardware and mobile browsers. Keep document, form, and dashboard text over stable surfaces.

The dashboard and Settings profile circles open the existing profile photo upload flow. Use the owner's or staff member's initials as a fallback. Verify upload against the existing avatar API on a test account before release. The staff phone-browser preview uses sample bookings to demonstrate task acceptance, completion, and issue reporting. Real assignment access and booking automation still depend on the staff phase.

## Subscription ideas and host upgrades

- [ ] Verify that Starter, Pro, and Premium display the backend's current prices and permissions. Test monthly and annual choices on web and their visibility in the Android app.
- [ ] Verify upgrades and paid-tier changes with sandbox M-Pesa and manual receipt review. Test the scheduled downgrade to Starter, renewal cancellation, failed and pending payments, and the account's access after each change.
- [ ] Verify that closing a trial or renewal notice keeps it dismissed for the current period on that browser or device. Confirm that a future billing period can create a new reminder and that closing a notice leaves the subscription itself in place.


The priorities below are proposals for future entitlements. The current plan rules and prices stay in the backend.

| Tier | What a host would upgrade for |
|---|---|
| **Pro** | Run day-to-day hosting with branded direct-booking pages, a deposit and balance timeline, saved guest instructions, review requests, and monthly reports by property. |
| **Premium** | Run a team and portfolio with property-scoped staff roles, automatic booking and turnover tasks, expense approvals and reimbursements, owner statements, scheduled cross-property reports, and custom booking domains. |

Start with a **Today** view for arrivals, payments to follow up, turnover readiness, and items requiring approval. Add saved guest guides and check-in instructions next. Then add recurring expenses, monthly owner statements, and calendar sync alerts. Prioritize account recovery, staff access tests, avoiding duplicate booking approvals, and consistent financial labels and document layout before expanding automated billing.

## Account access and recovery checklist

See the [latest production acceptance and handoff](handoff.md#13-december-2026-production-acceptance-and-handoff) for verified releases, the durable storage blocker, and next steps.

- [ ] Restore the approved Super Admin identity and confirm the server rejects host and staff accounts at the admin endpoint. Verify with controlled accounts after the production write is authorized.
- [x] Configure Gmail API delivery. Verify a live signup and password reset while preserving access for accounts created before the rollout cutoff. Resend, expired codes and session revocation are covered by automated tests.
- [ ] Verify Google sign-in on the canonical website and Android. Test linking from a signed-in password account, preserving the existing account, declining consent, collisions with a different account, and safe recovery before unlinking.
- [ ] Verify Google Forms separately. Connect Google, link a test form, import a response, confirm it matches the intended stay, and test retry and disconnect.
- [ ] Verify smaller dismissible Pro notices and shared glass card interactions at phone and desktop widths with reduced motion enabled.

## Release sequence

| Phase | Deliverable | Ready when |
|---|---|---|
| **1. Foundations** | Verify account recovery and admin access in controlled environments. Enforce staff permissions. Make the backend tests runnable on Linux and set up repeatable release checks. | Permission tests cover access by role and property. Backup and restore, auth configuration, and access checks are documented and tested before production use. |
| **2. Direct booking pilot** | Publish a photo-first listing, guest booking request, host approval, calendar entry, and confirmation. Pilot with a small group or a test property. | A guest can open the WhatsApp link and request a stay. The host can approve in Ginata and the calendar shows the confirmed stay exactly once. |
| **3. Staff, expenses, and reviews** | Deliver individual staff sign-in on phone browsers, **My work today**, booking-driven tasks and alerts, receipt capture, expense approval and reimbursements, and saved post-checkout reviews. | A confirmed booking alerts the assigned staff. A cleaner can accept and complete an assigned task and submit a receipt. The owner can trace the cost to the receipt and payment. A checked-out guest can submit a review and the host can view it on the property. |
| **4. Release polish** | Ship professional PDFs, the green design, notification reminders, the accurate marketing preview, and a signed APK. | Guest and host journeys work at phone and desktop widths. PDFs print cleanly and the APK installs and updates on a real phone. |
| **5. Payments and growth** | Pilot guest deposits and instant booking. Add self-service, promotions, guest guides, and analytics in that order as usage warrants. | Payment reconciliation and refund tests pass. Availability and payment states remain consistent during expiry, cancellation, and retries. |

During the pilot, measure listing visits that become requests, requests that become confirmed stays, approval time, overlapping confirmations, on-time turnovers, and expenses awaiting approval. Use the pilot to decide whether improving host response time or adding instant booking will help more.

### Repository starting points

- Property sharing and publishing entry point in [the property workspace](../frontend/lib/screens/property_workspace_screen.dart).
- Availability and confirmation logic in [the reservation service](../backend/app/services/reservation_service.py) and [the reservations API](../backend/app/api/v1/reservations.py).
- Roles and access in [staff management](../backend/app/api/v1/organization.py) and [API permission dependencies](../backend/app/api/deps.py).
- Expenses and reporting in [the Finance API](../backend/app/api/v1/finances.py) and [the Finance screen](../frontend/lib/screens/finances_screen.dart).

## Host usability and onboarding follow-up

- [ ] Make the mobile PDF viewer preserve invoice page proportions. Fit the page to the viewport, allow zooming and scrolling, and verify invoices and receipts on Android and mobile web.
- [ ] Redesign Estates on phone widths. Rework cards, photo sizing, action placement and text wrapping. Verify create, edit and share on narrow screens with large text.
- [ ] Redesign the Net Profit, Occupancy, and Pending Balance metrics. Align icons and text and keep amounts readable at narrow widths and large font sizes.
- [ ] Redesign More tools and sections. Prioritise Organisation & Branding and simplify the route to workspace details, logos, colours and invoice previews.
- [ ] Add a short, skippable setup tour for new hosts. Collect the host name and business name, offer a logo upload and preview, save progress, and allow setup to resume later.
