# Google Play Data Safety Answers

Use this as the source of truth when completing **Play Console → App content → Data
safety** for Ginata. Re-check it whenever a new SDK, integration or data field ships.
The Android app is consumption-only: no Play billing and no in-app checkout.

## Overview answers

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all collected data encrypted in transit? | **Yes** (HTTPS for API, storage and downloads) |
| Do you provide a way for users to request that their data be deleted? | **Yes** — in-app owner deletion plus the public account-deletion page; see `docs/android-release.md`. |
| Do you have a privacy policy? | **Yes** — `https://ginata-application.pages.dev/privacy.html` |
| Is data collected for advertising or marketing? | **No** |
| Do you sell data? | **No** |
| Do you use data for tracking across other apps/sites? | **No** |
| Is any data collected by third-party SDKs for advertising? | **No** advertising SDKs. |

## Data types

Mark each as **Collected** (sent off device to Ginata) and, where a service provider
processes it on our behalf, **Shared** with that provider for app functionality.
Purposes: *App functionality*, *Account management*, *Analytics* only where stated.
All are **required** for the feature that uses them, except optional guest documents
and optional profile photo.

| Category | Data type | Collected | Shared | Purpose | Optional? | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| Personal info | Name | Yes | Yes (hosting/email provider) | Account, documents, invoices | No | Host/owner and staff names; guest names are host-entered records. |
| Personal info | Email address | Yes | Yes (email provider) | Sign-in, notifications, receipts | No | |
| Personal info | Phone number | Yes | Yes (Safaricom Daraja) | Account contact, M-Pesa payments, guest contact | No | M-Pesa number is submitted only on the website. |
| Personal info | Address | Yes | Yes (hosting) | Organisation/property records, invoices | No | Business/property address entered by the host. |
| Personal info | User IDs | Yes | Yes (hosting) | Authentication, organisation scoping | No | Internal host/organisation IDs and Google subject ID. |
| Financial info | Payment info | Yes | Yes (Safaricom Daraja) | Subscription payments | No | M-Pesa receipt/transaction references and amounts; no card numbers or PINs. |
| Financial info | Purchase history | Yes | Yes (hosting) | Subscription status and receipts | No | Plan, billing period and payment status. |
| Messages | Emails or messages | Yes | Yes (email/SMS providers) | Guest messaging, templates, notifications | No | Message content composed in the app. |
| Photos and videos | Photos | Yes | Yes (Supabase Storage) | Property gallery, logos, avatars | No (property photos); Yes (profile photo) | Host-uploaded images. |
| Files and docs | Files or documents | Yes | Yes (Supabase Storage) | Guest IDs, invoices, receipts, templates | Yes for guest IDs | Only files the host chooses to upload. |
| App activity | Other user-generated content | Yes | Yes (hosting) | Properties, bookings, notes, check-in answers | No | |
| App activity | Other actions | Yes | No | Audit log, security | No | Admin/plan changes and security events. |
| App info and performance | Crash logs | No | No | — | — | No crash SDK in this release. |
| App info and performance | Diagnostics | No | No | — | — | No analytics SDK in this release. |
| Device or other IDs | Device or other IDs | No | No | — | — | No advertising ID or device fingerprinting. |
| Location | Approximate/precise location | No | No | — | — | Property addresses are typed, not device GPS. |
| Contacts | Contacts | No | No | — | — | Invites use typed email addresses. |
| Calendar | Calendar events | No | No | — | — | iCal feeds are URLs typed by the host; no device calendar access. |
| Health and fitness | Any | No | No | — | — | |
| Web browsing | Any | No | No | — | — | |
| In-app search history | Any | No | No | — | — | |
| Audio / music / voice | Any | No | No | — | — | |

## Security practices

- Data encrypted in transit: **Yes**.
- Data deletion mechanism: **Yes** — in-app owner deletion and a public request page.
- Independent security review: **No** (do not claim unless one is completed).
- Families policy: app is a business tool, not directed at children.

## Third parties to list in the policy (not necessarily "shared" in Play terms)

| Provider | Data | Purpose |
| --- | --- | --- |
| Supabase | Account, organisation, property, booking, media, documents | Database and file storage |
| Safaricom M-Pesa (Daraja) | Phone number, amount, receipt/transaction references | Payment processing and verification |
| Google | Google account identifier, name, email, avatar; Forms responses when connected | Sign-in and optional Google Forms |
| Transactional email provider | Name, email, booking/payment/trial notices | Email delivery |
| Cloud hosting provider | API requests, logs | Hosting and security |

## Data deletion details for the form

- Users can delete in-app: **More → Organisation & Branding → Delete account**.
- Public URL: `https://ginata-application.pages.dev/account-deletion.html`.
- Deletion removes the organisation, properties, bookings, guests, media, team access
  and sign-in identities; financial records may be retained where legally required.
- Live systems purged within 30 days; backups within 90 days.

## Keep in sync

- [ ] `ginata property website/privacy.html` (data categories, Google limited use, retention).
- [ ] `ginata property website/account-deletion.html` (steps, timelines).
- [ ] `docs/android-release.md` (store listing and review notes).
- [ ] Backend admin export/deletion endpoints if retention rules change.
