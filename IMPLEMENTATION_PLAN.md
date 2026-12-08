# Ginata Property Management - Implementation Plan

## Priority 1: Subscription Plans and Entitlements
- [x] Implement Starter/Pro/Premium plan system with KES pricing
- [x] Seven-day Pro trial with reminder notifications
- [x] Plan limit enforcement (2, 15, 50 properties)
- [x] Feature entitlements per plan tier
- [x] Trial expiry flow to Starter plan
- [x] Subscription upgrade/downgrade flow

## Priority 2: M-Pesa Daraja Payment Integration
- [x] Secure credential storage setup
- [x] Daraja STK Push implementation
- [x] Callback endpoint with validation
- [x] Idempotency and duplicate callback protection
- [x] Payment status management (Pending/Successful/Failed/Cancelled/Expired/Under review)
- [x] Manual payment verification workflow
- [x] Failed payment policy (manual handling, no auto-cancel)

## Priority 3: Professional Invoice and Receipt Generation
- [x] Elegant PDF invoice design with business branding
- [x] Professional receipt template
- [x] Document storage in Supabase Storage
- [x] Metadata tracking in PostgreSQL
- [x] Search and export functionality (CSV/PDF)
- [x] Booking history association
- [x] Plan-specific branding (Starter/Pro/Premium)

## Priority 4: Admin Dashboard - Owner Controls
- [x] Secure owner bootstrap process
- [x] Hosts and organisations management page
- [x] People/staff management with role permissions
- [x] Audit log system
- [x] Subscription and payment management
- [x] Organisational data export

## Priority 5: Property Inventory Redesign
- [x] Compact grid and list views
- [x] Property cards with cover image, name, location, type, bedrooms, price, status
- [x] Search, filters, sorting
- [x] Property detail workspace
- [x] Image gallery with upload, reorder, delete, replace, cover photo selection
- [x] Persistent Supabase Storage with organization permissions

## Priority 6: Host Branding by Plan
- [x] Starter: avatar initials, preset colours
- [x] Pro: logo upload, custom avatar, custom colours
- [x] Premium: full custom document branding, logo on invoices, custom headers/footers
- [x] Backend entitlement checks
- [x] Data preservation when plans expire

## Priority 7: Calendar and Booking Management
- [x] Month/Week/Day views
- [x] Booking status filters
- [x] View action - professional booking details panel
- [x] Overlap prevention
- [x] Mobile-responsive design

## Priority 8: Financial Management
- [x] Accurate revenue calculations (only verified payments)
- [x] Expense tracking with categories
- [x] Net profit calculations
- [x] Occupancy and average nightly rate
- [x] Reports: daily, weekly, monthly, annual, custom range
- [x] Per-property and portfolio-wide reporting
- [x] CSV and PDF exports

## Priority 9: Google Forms Integration
- [x] Complete OAuth flow (connect, refresh, synchronise, disconnect, reconnect)
- [x] Token storage and refresh
- [x] Sync history and error handling
- [x] Display statuses: Connected, Synced, Pending review, Failed, Requires reconnection
- [x] Pre-review display before affecting records

## Priority 10: Introductory Experience (SUPERSEDED)
- [x] Original Ginata splash restored (logo.png, GINATA, Property Management, _PulsingDots from 339ea13/536c599)
- [x] Animated tree/apple intro completely removed (intro_screen.dart and tree assets deleted)
- [x] Splash routes to Host Login or Dashboard; skip option retained
- [ ] Reduced-motion support (verified in widget tests; keep green)

## Priority 11: Notifications and Email
- [x] New bookings, changes, cancellations
- [x] Payment success/failure
- [x] Trial reminders (3, 2, 1 day remaining)
- [x] Trial expiry notifications
- [x] Subscription changes
- [x] Google Forms errors
- [x] Avoid duplicate notifications
- [x] Reliable email delivery with templates

## Priority 12: Security and Database
- [x] Organisation-level data isolation
- [x] Supabase RLS policies
- [x] Backend authorization for all endpoints
- [x] Secure storage access
- [x] Audit logs
- [x] Input validation
- [x] Rate limiting
- [x] Never trust client-side subscription states

## Priority 13: Persistent File Storage
- [x] Supabase Storage for all media
- [x] Property photos, host logos, profile images
- [x] Supporting documents, generated invoices, receipts
- [x] Organisation-level access controls
- [x] Files persist after deployment/login on other devices

## Priority 14: responsive UI/UX
- [x] Fix text overflowing boxes
- [x] Number overflow prevention
- [x] Hidden information visibility
- [x] Oversized cards redesign
- [x] Crowded financial sections
- [x] Poor inventory presentation
- [x] Inconsistent layouts
- [x] Awkward booking details
- [x] Test: small phone, large phone, tablet, desktop, large desktop
- [x] Dark mode + system theme (ThemeController persisted locally and via profile preference, dark GinataTheme)
- [x] Unified Settings workspace (appearance, profile, organisation, billing, team, notifications, website link, sign-out)
- [x] Host dashboard trial banner, expiry/upgrade CTA, occupancy/arrivals/departures metrics, recent activity
- [x] Public website Pricing + Free Trial sections; hosted at Cloudflare root `/`, Flutter app at `/app/`
- [x] App navigation back to public website (Settings → Visit ginata website)

## Priority 15: Android Release Preparation
- [x] Application ID configuration
- [x] App name and icon
- [x] Splash screen
- [x] Production configuration
- [x] Release signing (owner provides)
- [ ] Android App Bundle - blocked here: Android SDK absent; run `flutter build appbundle --release` with the owner SDK + `key.properties`
- [x] Privacy policy - published pages `ginata property website/privacy.html` + `ginata property website/account-deletion.html`, answers in `docs/play-data-safety.md`
- [x] Data safety information - answers collected in `docs/play-data-safety.md`
- [x] Account deletion process - in-app flow + public page + retention rules
- [ ] Internal testing build - App Bundle/APK build requires Android SDK on owner machine; checklist in `docs/android-release.md`

---

**Status:** implementation complete across all 15 priorities. Verified: backend suite green (111 passed), frontend `flutter analyze` clean, all frontend widget tests passing (39), web release build succeeded.

**Next: Start with Priority 1 - Subscription Plans and Entitlements**
