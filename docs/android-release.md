# Android Release Runbook

Ginata ships as a **consumption-only** Android app: hosts use it to run properties,
bookings, guests, documents and finances. Subscription purchase, upgrades, plan
changes and M-Pesa checkout happen only on the Ginata website. The Android UI must
never show an M-Pesa or card checkout button.

| Item | Value |
| --- | --- |
| App name | Ginata |
| Application ID | `ke.co.ginata.app` |
| Version | `pubspec.yaml` → `version: 1.0.0+6` (name+build) |
| Min SDK / target SDK | Flutter defaults (`flutter.minSdkVersion` / `flutter.targetSdkVersion`) |
| Signing | `android/key.properties` + owner upload keystore |
| API base URL | Build-time `--dart-define=API_URL=https://ginata-backend.onrender.com/api/v1` (default) |
| Privacy policy URL | `https://ginata.co.ke/privacy.html` |
| Account deletion URL | `https://ginata.co.ke/account-deletion.html` |
| Support email | `ginata.app@gmail.com` |

### Fresh distribution line for 1.0.0

The new app installs separately from earlier Ginata packages. Existing users should verify online data and sign into the new app before removing anything. Keep both historic signers separate. The current package uses build 6 and the release certificate SHA-256 fingerprint 1a69f57a9249c8812ea52aceba22ccc0a510cb091d357f00f02e6288ea19101e. Keep the new keystore and a recoverable password backup together under owner control outside Git. A Windows DPAPI file alone cannot recover a key on a different machine.

Before publishing, test Google return handling with both packages installed. Both currently claim com.ginata.app://login-callback. Verify the new app is selected. Check direct bookings and storefront flags against the deployed schema. The 1.0.0 candidate has both off. Treat all old version links below as release history.

## 1. Prerequisites

1. Flutter 3.44+ / Dart 3.12+ (`D:\flutter\bin\flutter.bat --version`).
2. Android SDK with build-tools, JDK 17 (bundled with current Android Studio).
3. Owner's upload keystore (`ginata-upload.jks`) and its passwords, shared securely
   and **never committed**.
4. `frontend/android/key.properties` present locally (gitignored). Copy
   `key.properties.example` and fill it in:

   ```properties
   storePassword=...
   keyPassword=...
   keyAlias=ginata-upload
   storeFile=C:/Users/<owner>/.ginata-signing/ginata-upload.jks
   ```

5. If the owner has no keystore yet, create one once and back it up safely:

   ```powershell
   keytool -genkeypair -v -keystore "$env:USERPROFILE\.ginata-signing\ginata-upload.jks" `
     -alias ginata-upload -keyalg RSA -keysize 2048 -validity 10000
   ```

   Losing this key means losing the ability to update the Play listing.

## 2. Pre-build checks

From `frontend/`:

```powershell
D:\flutter\bin\flutter.bat pub get
D:\flutter\bin\flutter.bat analyze
D:\flutter\bin\flutter.bat test
```

Backend (from repo root, optional but recommended before a store build):

```powershell
.\.venv\Scripts\python.exe -m pytest backend/tests -q --timeout=180
```

Confirm:

- [ ] `android/app/build.gradle.kts` uses `ke.co.ginata.app` for the new release and keeps the staging suffix on the legacy staging ID.
- [ ] `AndroidManifest.xml` label is `Ginata`.
- [ ] Launcher icon and splash use the Ginata brand mark (`res/mipmap-*`, `res/drawable-nodpi/brand_mark.png`, `res/drawable/launch_background.xml`).
- [ ] `version:` in `pubspec.yaml` is bumped (`versionName`/`versionCode`).
- [ ] Android subscription screen hides checkout, plan-change and auto-renew actions (checked by `kIsWeb` gates in `subscription_screen.dart`).
- [ ] API base URL points at production; no localhost fallback is reachable in release.

## 3. Build the App Bundle (Play Store)

```powershell
cd frontend
D:\flutter\bin\flutter.bat build appbundle --release
```

Output: `frontend/build/app/outputs/bundle/release/app-release.aab`

### Verify signing

```powershell
jarsigner -verify frontend\build\app\outputs\bundle\release\app-release.aab
keytool -printcert -jarfile frontend\build\app\outputs\bundle\release\app-release.aab
```

Require a verified signature and compare the SHA-256 fingerprint with the Play upload certificate.
The current Gradle configuration leaves release builds unsigned when key.properties is missing.
For direct APK upgrades, compare the APK signer with the existing installation separately.
Published universal 1.0.2+4 has certificate SHA-256
`3975441fc82cf9ee03bf0229f356daeecd1044051d129cc396a63d0deccb783b`.
The reported 1.0.3+5 signer still requires the original APK or test device.

## 4. Build an APK for internal testing

```powershell
cd frontend
D:\flutter\bin\flutter.bat build apk --release
```

Output: `frontend/build/app/outputs/flutter-apk/app-release.apk`

Install on a test device:

```powershell
adb install -r frontend\build\app\outputs\flutter-apk\app-release.apk
```

## 5. Internal testing checklist

Create the release in Play Console → **Testing → Internal testing**, upload the AAB,
add testers (owner + at least one staff account), and verify on a real Android device:

### Account and access
- [ ] Fresh install opens the intro only for logged-out first-run users; Skip works.
- [ ] Google Sign-In completes and returns to the app via `com.ginata.app://login-callback`.
- [ ] Email/password sign-in, invite-link sign-up (`?invite=...`) and logout work.
- [ ] Invited staff see only permitted tabs; owner sees Team & Permissions.
- [ ] Logout-all signs out other sessions.

### Property and gallery
- [ ] Create/edit a property with type, status, rate, amenities and iCal feeds.
- [ ] Upload gallery photos, reorder, set cover, delete a photo.
- [ ] Photos persist after logout, reinstall and sign-in on another device.
- [ ] Search, status/type filters and sorting work.
- [ ] Starter property limit shows a clear upgrade message server-side.

### Bookings, guests and calendar
- [ ] Month, Week, Day and 14-day timeline views switch and navigate correctly.
- [ ] Booking overlap is rejected; cancellation updates the calendar.
- [ ] Guest check-in form link opens and submits; documents upload and preview.
- [ ] Booking detail panel fits small phones without clipped text.

### Money
- [ ] Financial reports show verified revenue only, expenses, profit, occupancy and ADR.
- [ ] CSV/PDF exports save or share correctly.
- [ ] Subscription status, trial countdown, usage and payment history render.
- [ ] **No M-Pesa/checkout button is visible anywhere on Android.**
- [ ] "Manage subscription" shows website guidance only.

### Notifications and reliability
- [ ] New booking/reservation notification appears in-app.
- [ ] Trial reminder emails arrive (3/2/1 days) for a test organisation.
- [ ] Airplane-mode errors are readable and retryable.
- [ ] App resumes cleanly after process death; session survives.
- [ ] Small phone (≤360 dp), large phone, tablet and Android 14/15 render correctly.

## 6. Play Console setup

1. **App content**
   - Privacy policy: `https://ginata.co.ke/privacy.html`
   - Account deletion: `https://ginata.co.ke/account-deletion.html`
   - Data safety: complete using `docs/play-data-safety.md`.
   - Ads: No. App access: provide demo host credentials for review.
   - Content rating questionnaire; target audience 18+ (business tool).
   - Financial features: app does **not** provide banking, loans or crypto; it records
     host finances. Subscriptions are sold outside the app.
2. **Store listing**
   - Short/full description, screenshots (phone + 7"/10" tablet), feature graphic,
     app icon 512×512.
   - Category: Business. Tags: property management, hospitality.
3. **Pricing**: Free download. No in-app purchases declared. Subscription purchase
   happens on the web, so do not add Play billing products.
4. **Testing tracks**: Internal → Closed → Production. Promote the same verified AAB.
5. **Review notes** (important):
   > Ginata is a consumption-only companion for existing subscribers. Accounts are
   > created and subscriptions purchased on https://ginata-application.pages.dev.
   > The Android app only consumes the subscription state and manages properties.
   > It contains no checkout, no Play billing and no external payment links.
   > Demo credentials: <provide test owner email/password>.
6. **Rollout**: staged 10% → 50% → 100%; watch Android vitals and support email.

### Google Play Billing readiness

Google Play Billing is **not implemented** in this release. The Android app is
consumption-only: it can display server-provided plans and subscription status,
but it has no Play Billing SDK, product IDs, purchase/restore flow, purchase-token
verification, or Play Real-time Developer Notifications. Android does not expose
M-Pesa checkout or plan-change controls.

Before offering subscriptions for purchase inside Android, the owner must:

1. Decide and confirm the Play distribution/payment model and create subscription
   products/base plans in Play Console.
2. Add the Play Billing client and purchase/restore UI with pending, cancelled,
   acknowledged, and refunded states.
3. Implement server-side purchase-token verification and bind each verified
   purchase to the correct Ginata organisation before granting entitlements.
4. Configure and verify Play Real-time Developer Notifications for renewals,
   cancellations, grace periods, and refunds.
5. Test with Play license testers on an internal track, then complete Play review.

Until those steps are complete, do not claim that Play Billing works or enable
in-app subscription purchases. The current web/M-Pesa subscription flow remains
separate.

## 7. Post-release

- Tag the release in git and record the version code.
- Keep the keystore and `key.properties` backed up offline.
- Rotate Daraja/Google/Supabase secrets only through the backend environment, never in
  the app or repository.
- Monitor `/api/v1/health`, backend logs, and Play pre-launch reports.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `key.properties not found` warning | Copy `key.properties.example` and fill it in; rebuild. |
| Play rejects bundle "debug certificate" | Release built without a valid `key.properties`/keystore. |
| Google Sign-In returns to browser | Check the `com.ginata.app` intent filter and backend `APP_URL`/redirect allow-list. |
| `API_URL` points at localhost | Rebuild with `--dart-define=API_URL=https://ginata-backend.onrender.com/api/v1`. |
| Version already used | Bump the `+build` number in `pubspec.yaml`. |
