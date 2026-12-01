# Ginata Property Management: Product Overview, Gaps, and Upgrade Priorities

**Last consolidated:** 15 November 2026
**Product:** Flutter host app and FastAPI backend
**Currency currently supported:** KES
**Evidence note:** This overview reflects the checked-in application source and the pre-launch audit dated 12 November 2026. Production items marked “unverified” were not confirmed against live customer data or deployment settings. Feature presence in source does not by itself mean the feature is enabled or production-ready.

## Executive summary

Ginata is a property-host operations app for managing a rental portfolio, reservations, guest check-ins, day-to-day tasks, finances, and guest documents. It has a responsive Flutter interface, a FastAPI API, organization-scoped records, authentication, subscription entitlements, and integrations for calendar feeds and Google Forms.

The application has broad working functionality, but it is not yet a complete channel manager or payment platform. In particular, live guest messaging and payment collection are not integrated, email delivery for documents is simulated, and several production deployment settings still need verification. The 12 November audit found the backend healthy and the local release UI and automated test suites passing, but did not sign off a complete live end-to-end release.

## What the app can do

### Host account and access

- Sign up and sign in with email and password.
- Confirm an account with an emailed one-time code when verification is enabled.
- Request a password reset, change a password, validate an existing session, and sign out.
- Use optional Google sign-in when the identity-provider configuration is enabled.
- Edit the host profile and organization contact details.
- Scope application data and API operations to the authenticated host's organization.
- View a subscription plan, trial/expiry state, property usage, and feature entitlements.

**Important:** Email verification and recovery depend on working production SMTP configuration. Google sign-in existed in code but was reported disabled by the live auth configuration during the 12 November audit.

### Properties and portfolio

- Create, view, edit, search, and delete properties.
- Store property name, address, city/country, nightly rate, cleaning fee, currency, tax rate, description, amenities, capacity, bedroom/bathroom counts, and gallery/cover image information.
- Create or maintain units associated with a property.
- Upload supported image files (JPEG, PNG, WebP, or GIF; up to 5 MB) or use image URLs.
- Store images in Supabase Storage when configured, with a local-server storage fallback.
- Track per-property inventory items and their quantities, categories, condition, location, replacement cost, and notes; inventory items can be created, updated, and deleted through the API.
- Apply plan-based property limits: Free is limited to one property, Starter to three, and Pro has no configured limit. Trial and founding plans inherit Pro entitlements.

### Calendar connections and availability

- View a unified reservation calendar and per-property calendar data.
- Create an iCalendar export feed for a property's bookings/availability to subscribe to from another calendar platform.
- Import Airbnb, Booking.com, and Google Calendar iCalendar feeds as external blocks.
- Sync feeds manually and run due calendar syncs from the backend worker.
- Detect date conflicts when creating reservations; the booking flow supports reviewing a conflict and an authorized override.

**iCalendar limits:** The importer accepts HTTPS feeds from approved provider domains, caps feed size and event count, and handles ordinary events, but recurring iCalendar entries (RRULE/RDATE) are not supported. A sync failure can leave that feed's previous blocks in place; inspect sync status/errors rather than assuming every feed refreshed. This is calendar-block exchange, not a direct OTA reservations or rate-management API.

### Reservations and stays

- Create, view, search, edit, confirm, and cancel reservations.
- Record guest contact information, property, check-in/check-out, guest count, rates, fees, payment totals, and booking source.
- Calculate totals from reservation pricing and track amounts paid and balance due.
- Check for overlapping stays and view reservations on the calendar.
- Track agent/broker referrals and calculate commission and host net amount where configured.
- Record check-in and check-out lifecycle events.
- Generate a guest registration link for a reservation.
- Review a reservation's financial timeline and create an invoice.
- Automatically create a cleaning task at check-out if one does not already exist for that reservation.

### Guest records and guest check-in

- Keep guest profiles and find guests by name, email, or phone.
- View guest reservation history, upcoming/previous stay information, and spending totals; edit guest details and notes.
- Create a tokenized check-in form link for a reservation, view its submission, review it, and revoke its token.
- The built-in public guest page currently collects guest name, email, phone, estimated arrival time, and special requests.
- Use honeypot-based bot detection, submission rate limiting, form-link expiry, and review states.
- Connect an eligible Google account and link a Google Form to receive and sync responses.
- Poll Google Forms in the backend and support Google push notifications when configured.
- Inspect imported Google responses and assign a response to a reservation.

**Guest-form limits:** Google OAuth credentials and Google Forms access must be configured for live use. The built-in public form is not a full identity-verification workflow: passport/ID capture, signature capture, and automated notification of each submission are not complete end-to-end product workflows.

### Daily operations and notifications

- See today's arrivals, departures, in-house stays, and due/open tasks in the dashboard and Stay Tracker.
- Filter the tracker to today's activity, the next seven days, or outstanding balances.
- Create, edit, filter, assign, and delete operational tasks. Supported kinds include cleaning, maintenance, inspection, restock, and other; tasks can have a due date, priority, assignee, and status.
- Mark reservations checked in or checked out.
- View in-app notifications, unread counts, and mark one or all as read.

**Operations limit:** Tasks can be managed manually and checkout creates a cleaning task, but there is no complete workforce/cleaner scheduling, automatic back-to-back turnover planning, or external push-notification service.

### Finance, payments, and reporting

- Record property expenses with date, category, amount, vendor, payment method, receipt/reference, and notes; edit, filter, and delete expenses.
- View a financial summary including gross booking revenue, collected revenue, balances due, agent commissions, expenses, and calculated operating profit.
- Filter finance data by property and category.
- Export the expense ledger as CSV when the plan permits it.
- Record manual payments, allocate payments, track balances, and create receipts.
- Record payment methods such as M-Pesa, bank transfer, cash, or card as bookkeeping information.

**Payment limit:** Payment records are manual bookkeeping. There is no integrated M-Pesa, card, bank, or payment-gateway collection/verification; a payment method entry does not prove that funds were received. Host confirmation is manual.

### Invoices, receipts, and document archive

- Create and edit reservation invoices; issue invoices and create credit notes.
- Generate invoices as PDF, DOCX, or CSV and receipts as PDF.
- Maintain invoice numbering, line items, payment/balance data, and document versions.
- Customize document layouts, typography, colors, header, footer, tax notes, and payment instructions.
- Preview a document design and apply it to regenerate archived PDFs.
- Browse and download generated documents from the archive.
- Create secure document links with expiration and revocation.
- Record document delivery attempts and audit events.

**Delivery limit:** The email branch currently simulates a successful send after basic address validation; it does not connect to SMTP or a transactional email provider. The WhatsApp branch records a sent state/direct-link workflow but does not call the WhatsApp Business API. A “sent” attempt must not be treated as proof the guest received a document.

### Guest communications

- Maintain reusable, active/inactive message templates.
- Create, edit, personalize, copy, and use template variables for common guest messages.
- Prepare messages for channels such as WhatsApp, Airbnb, Booking.com, SMS, and direct communication.

**Messaging limit:** The current Messages area is a template and copy/paste workflow, not a live multi-channel inbox. Message thread storage/API exists, but there is no verified end-to-end provider delivery/receive integration for WhatsApp, SMS, Airbnb, or Booking.com.

### Dashboard, navigation, and design

- View portfolio and stay summaries, financial highlights, today's schedule, and quick navigation to common actions.
- Navigate among Home, Estates, Calendar, Stays, and the More menu for Finance, Messages, Guest Check-ins, Invoice Studio, Host Profile/Brand Studio, Stay Tracker, Notifications, and Sign Out.
- Use the Ginata forest-green and warm-cream visual system, branded splash/login screens, and responsive Flutter layouts.
- Run as a Flutter web app and Android app. The audit installed the Android APK on a phone and viewed the live dashboard; iOS and other desktop platform releases were not verified.

## Current architecture and tested behavior

- Flutter client communicates with a FastAPI REST API.
- SQLAlchemy persistence supports SQLite for local use and PostgreSQL/Supabase configuration for deployment.
- Backend routes enforce authentication and organization ownership for host data.
- Subscription entitlements gate property counts, Google Forms, iCal sync, and finance export.
- Images can use Supabase Storage; generated documents are stored by the backend and tracked in the database.
- Audit events are recorded for selected business operations.
- Background processes poll Google Forms and run due iCalendar synchronizations. These workers run in each backend process; multiple replicas require a distributed lock or equivalent coordination.
- The 12 November 2026 pre-launch audit reported: Flutter tests 14 passed; Flutter analysis clean; backend auth/platform/Google suites 42 passed; isolated integration suite 18 passed. These are the audit's results, not a new test run for this document.

## Missing, partial, or not production-verified

| Area | What is missing or uncertain |
|---|---|
| Production web launch | The 12 November audit found the documented Vercel URL returned 404, the checked Ginata domains did not resolve, and a preflight from the documented web origin failed. Confirm the actual host, DNS, deployment, and CORS before announcing web availability. |
| Complete production sign-off | Live backend health/routes were reachable, but authenticated workflows and deployed commit identity were not fully verified. No production database write or full live end-to-end test was performed. |
| Email services | SMTP delivery, verification, and password recovery must be configured and tested with a controlled mailbox. Document email delivery is presently simulated in application code. |
| Google sign-in | The live auth config returned disabled during the audit. Enable and test the provider/redirects if Google sign-in is a launch requirement. |
| Google Forms | Real Google credentials, form permissions, live response flow, and push/poll behavior still need verification. |
| Storage and database operations | Confirm live Supabase migrations/schema, database role, RLS/grants, private bucket and service-role configuration, backup, and restore procedure. Source code alone does not establish production settings. |
| Messaging | No provider-backed inbound/outbound WhatsApp or SMS; no Airbnb/Booking.com messaging API integration. |
| Payments | No actual payment checkout, M-Pesa API, card processing, bank reconciliation, automated webhook reconciliation, or independently verified payment receipt. |
| Team accounts | No team invitation flow, role-based staff permissions, or cleaner/manager workforce portal. Organization scoping is not equivalent to a team/RBAC product. |
| Reporting and insights | No date-range P&L, monthly financial charts/reports, occupancy, ADR, RevPAR, forecast, or agent performance analytics. |
| Property operations | No complete turnover assignment/scheduling pipeline, cleaner notifications, maintenance lifecycle, or recurring task automation. |
| Calendar capabilities | No recurring iCalendar events; no direct OTA reservation/rate API, drag-to-reschedule workflow, or full week/day scheduling system. Validate manual sync and conflict rules against real feeds. |
| Guest identity and feedback | No complete passport/ID image capture and verification, digital signature/agreement workflow, post-stay review collection, or feedback analytics. |
| Pricing | No seasonal/weekend pricing rules, minimum-stay rules, dynamic pricing, or automatic discounts. |
| Notifications | In-app notifications exist, but push/email/SMS alert delivery and production event coverage are not verified. |
| Subscription commerce | Plan limits and manual administrative subscription updates exist. There is no self-service checkout, recurring billing, or automated payment lifecycle. |
| Platform release support | Android APK was smoke-checked only at dashboard level. Authenticated mobile workflows, iOS distribution, public web host, stores, and desktop builds need separate release validation. |
| Data governance and resilience | Confirm retention/export/deletion processes, backup/restore drills, monitoring/alerting, and production incident procedures. The audit did not verify these operations. |

## Recommended upgrades, in order

### P0 - Finish launch verification

1. Publish the Flutter web build at the confirmed HTTPS origin, configure exact CORS origins, and verify DNS, TLS, and browser preflight.
2. Confirm the deployed backend commit and environment settings; check production Supabase schema/migrations, RLS/grants, storage bucket access, and backups.
3. Configure and test SMTP verification/recovery using a dedicated test account; decide whether Google sign-in is required and enable it only after provider/redirect validation.
4. Run authenticated web and Android smoke tests for account recovery, properties, booking conflict/check-in/out, guests/forms, expenses/payments, documents, notifications, and logout. Avoid real customer writes during smoke testing.
5. Keep one backend replica while in-process polling is used, or add a shared lock/worker service before scaling.

### P1 - Make integrations truthful and operational

1. Replace simulated invoice email with a real provider, delivery status/webhook handling, retries, and clear UI success/failure states.
2. Integrate WhatsApp Business and/or a Kenya-appropriate SMS provider for explicit outbound/inbound messaging; keep Airbnb/Booking.com manual unless an authorized API becomes available.
3. Integrate real payment providers (for example M-Pesa) with signed webhooks, idempotency, reconciliation, and clear separation between recorded and verified payments.
4. Add durable background jobs, retry queues, observability, and cross-replica coordination for calendar and Google Forms sync.
5. Move generated files and uploads to production-grade private/object storage with lifecycle, access, and backup policies; test restore.

### P2 - Complete host and operations workflows

1. Add role-based team access and invitations for owners, managers, and operations staff.
2. Add staff/cleaner assignments, turnover schedules, task reminders, and notification delivery.
3. Improve guest check-in with configurable form fields, secure ID/image handling, agreement/signature capture, and submission alerts.
4. Expand calendar operations (week/day views, editable blocked dates, easier rescheduling) and clarify sync errors per provider.
5. Add financial period filters, monthly P&L exports, and per-property income/expense visualizations.

### P3 - Grow the product

1. Add occupancy, ADR, RevPAR, revenue/expense trends, forecasts, and agent performance reporting.
2. Add configurable seasonal/weekend rates, minimum stays, and pricing rules.
3. Add post-stay reviews and guest feedback.
4. Finish iOS/store release and broader real-device accessibility, responsiveness, and offline/recovery checks.
5. Add self-service subscription checkout/billing only after plan definitions, pricing, and support operations are finalized.

## Operational references

The detailed pre-launch evidence and outstanding production checks are recorded in [PRE_LAUNCH_AUDIT.md](./PRE_LAUNCH_AUDIT.md). Deployment instructions are in [LAUNCH_GUIDE.md](./LAUNCH_GUIDE.md), and Supabase setup details are in [SUPABASE_PRODUCTION_SETUP.md](./SUPABASE_PRODUCTION_SETUP.md). This file is the consolidated product overview; those files remain implementation and verification references.
