# Ginata Property Management — Production Completion & Launch Plan

> **For agentic workers:** Follow Superpowers TDD (`test-driven-development`), `systematic-debugging`, and `verification-before-completion` for every task.

**Goal:** Repair, complete, secure, and prepare Ginata Property Management (FastAPI + Supabase PostgreSQL/Auth/Storage + Flutter Web & Android) for commercial production launch.

**Architecture:** Preserve existing Supabase PKCE Google Sign-In + backend-issued opaque `HostSession` token architecture, SQLAlchemy models + additive migrations, and Flutter multi-platform UI. Add DB-backed configurable subscription plans, 7-day Pro trial with automated reminders & non-destructive expiry, Safaricom M-Pesa Daraja STK Push + idempotent callback/manual verification, Super Admin owner dashboard (`/admin`) with audit logging & extensible admin roles, staff permissions, multi-image property galleries, financial/occupancy reports, and consumption-only Android Play build.

**Tech Stack:** Python 3.15 / FastAPI / SQLAlchemy / ReportLab / httpx, Flutter 3.44.6 / Dart, Supabase PostgreSQL & Storage (`ginata-media`), Render, Cloudflare Pages.

## Global Constraints
- Preserve working Google OAuth PKCE + Ginata `HostSession` architecture.
- Preserve existing DB data via additive, idempotent migrations (`backend/app/core/migrations.py` + `supabase_schema.sql`).
- Never hardcode subscription prices/limits in frontend; drive from `subscription_plans` DB table editable by Super Admin.
- Initial pricing defaults: Starter (Free, 2 active properties), Pro (KSh 999/mo, KSh 9,990/yr, 15 active properties), Premium (KSh 2,499/mo, KSh 24,990/yr, 50 active properties).
- 7-day Pro trial per organization, no card required, reminders at 3d/2d/1d + expiry, non-destructive downgrade to Starter preserving all records.
- Android app (`!kIsWeb`) is strictly consumption-only for subscriptions (no M-Pesa checkout buttons/links inside Play-distributed app).
- Never expose secrets or commit `.env` or `Tools/`.

## Tasks
1. **Repo & Critical Repairs (Phase 2):**
   - Fix `.gitignore` (`Tools/` at root, remove stray entry in `frontend/.gitignore`, remove leftover `api_service.dart.original` if identical/obsolete).
   - Repair `backend/app/services/subscription_service.py` + `models.py` + `migrations.py` + `supabase_schema.sql` so existing 106 backend tests pass and DB schema supports `SubscriptionPlanConfig`, `SubscriptionPayment`, `PaymentCallbackLog`, `ManualPaymentVerification`, `StaffInvite`, `SystemSetting`, `Organization` fields (`owner_name`, `description`, `payment_details`, `document_preferences`, `is_active`, `suspended_at`, `suspended_reason`, `trial_used`), `Property` fields (`property_type`, `status`), `HostUser` fields (`role`, `permissions`, `is_super_admin`, `admin_role`, `mfa_secret`, `mfa_enabled`), `Expense` (`attachment_url`).
2. **Core Product Completion (Phase 3):**
   - Organization profile CRUD + branding/logo gating by plan.
   - Property CRUD with `property_type` (apartment, studio, villa, house, cottage, other), `status` (active/archived), multi-image gallery upload/delete/reorder/cover photo selection, and active-property-only entitlement enforcement.
   - Bookings/Calendar/Guests enhancements (pending status, overlap prevention, check-in/out, guest history).
   - Finances & Reports (real collected vs booked revenue, expense receipt attachment, monthly/annual/property occupancy & ADR reports, plan-gated Starter/Pro vs Premium branded invoices/receipts preserving historical docs).
   - Staff accounts & granular permissions (Premium entitlement) + email/in-app notification service.
3. **Commercial Subscriptions, 7-Day Pro Trial & M-Pesa Daraja (Phase 4):**
   - Seed & manage DB-backed `SubscriptionPlanConfig` (Starter/Pro/Premium).
   - Implement 7-day Pro trial lifecycle, one-trial-per-org guard, 3d/2d/1d/expiry notifications, and excess-property selection on downgrade.
   - Implement real Safaricom Daraja OAuth token caching, proper Base64 STK Push password (`BusinessShortCode + Passkey + Timestamp`), `CustomerPayBillOnline`/`CustomerBuyGoodsOnline` config, server-side plan/billing validation, `SubscriptionPayment` + `PaymentCallbackLog` idempotent callback handling, manual M-Pesa receipt submission & Super Admin verification workflow.
4. **Super Admin Dashboard & Security (Phase 5):**
   - Secure one-time owner bootstrap (`POST /api/v1/admin/bootstrap` using `GINATA_SUPER_ADMIN_EMAIL` + authenticated/verified identity binding + `ADMIN_API_KEY` + optional TOTP MFA).
   - Full `/api/v1/admin/*` endpoints: Overview metrics, Organizations (search/filter/suspend/reactivate/details), Users & Staff (with future role model `super_admin`/`support_admin`/`finance_admin`/`operations_admin`), Properties, Subscriptions, Trials (extend/revoke), Payments (filter/investigate/manual verify), Revenue (verified vs projected, CSV export, date filters), Plans & Pricing CRUD, Reports, Audit History, System Settings.
5. **Frontend Flutter Web & Android UI/UX Polish (Phase 6):**
   - Interactive Intro experience (tree branch assembly, Ginata logo, subtle zoom, 3 choices: Log In, Sign Up, About Ginata with apple hover/tap animation, skip, reduced-motion, remembered completion, never obstructing returning users).
   - Subscription & Billing screen (Web M-Pesa STK Push checkout + status polling + manual receipt reference submission + trial banner + excess-property selector; Android consumption-only plan view).
   - Super Admin `/admin` dashboard UI covering all 12 navigation sections cleanly on desktop/tablet/mobile.
   - Staff & Permissions screen, Financial Reports tab, Property multi-image gallery & status/type controls, Organization details & logo upload.
   - Google Forms UI status clarity & Android Play release preparation (`build.gradle.kts`, icons, splash, privacy/data-safety/Play Console checklist).
6. **QA, Security Verification, Builds & Git Delivery (Phases 7–8):**
   - Comprehensive pytest suite (auth, tenant isolation, subscriptions, trials, Daraja callbacks/idempotency/forgery rejection, Super Admin RBAC, staff permissions, finances, Google Forms).
   - Flutter analyze + expanded widget/service tests + `flutter build web --release` + `flutter build apk --release` / `appbundle` verification.
   - `.env.example` audit + clean git commits & push to `https://github.com/xjijou/Ginata.git`.
