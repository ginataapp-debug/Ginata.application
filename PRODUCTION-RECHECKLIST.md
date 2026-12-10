# Ginata Production Redesign - Theme Extraction & Comprehensive Checklist

## 1. Exact theme colors extracted from the marketing website

Source: `ginata property website/index.html`, `ginata property website/styles.css`.

### CSS custom properties (`styles.css` `:root`)

| Token | Hex | Meaning |
| --- | --- | --- |
| `--green` | `#173e35` | Primary brand green (also the `theme-color` meta) |
| `--green-mid` | `#3f6658` | Secondary green |
| `--sage` | `#e9eee4` | Light sage surfaces |
| `--sage-dark` | `#5a745e` | Deep sage (success accents) |
| `--cream` | `#fbf9f4` | Page background |
| `--paper` | `#fffefa` | Card surface |
| `--ink` | `#253b33` | Primary text |
| `--muted` | `#6e756c` | Secondary text |
| `--line` | `#dfe3d8` | Borders (`styles.css` had a typo: `#dfE3d8`) |
| `--peach` | `#f4e7da` | Warm accent |
| `--gold` | `#ad8652` | Gold accents |

Fonts: `--serif: "DM Serif Display", Georgia, serif`; `--sans: "DM Sans", Arial, sans-serif`.

Legacy values found in the Flutter web splash (`frontend/web/index.html`): gradient `#fbf8f1 -> #f3f6f1`, splash text `#466557`, brand label `#003329`, meta `#003329`. These were aligned to the canonical website values.

## 2. Comprehensive checklist

### A. Splash screen & transitions

- [x] Fix logo.png display (added explicit width/height to the fallback logo in `frontend/web/index.html` and the built copy).
- [x] Remove the intermediate in-app splash page (logo + three pulsing dots) from the launch flow (`frontend/lib/main.dart` no longer shows `SplashScreen`; the web splash transitions directly to the login/loader).
- [x] Clean up artificial delays in `frontend/lib/screens/splash_screen.dart` (no more `Future.delayed` sequencing).
- [x] Apply the marketing website color scheme to the splash (theme-color `#173e35`, background `#fbf9f4`, gradient `#fbf9f4 -> #f1f3eb`, splash text `#253b33`, brand label `#173e35`).

### B. Property section enhancements

- [x] Interactive, clickable property cards (portfolio dashboard redesign).
- [x] Gallery management system (image upload via `ApiService.uploadImage` -> `/uploads/image`; cover update via `updateProperty({'image_url': ...})`).
- [x] Inventory tracking per property (`PropertyInventoryDialog`, `fetchPropertyInventory`).
- [x] Financial summary per property (KPI tiles in the property workspace: collected, pending balance, net operating profit).
- [x] Expenses tracking per property (`PropertyExpensesDialog`).
- [ ] Custom messages per property (message threads support `property_id`; a thread UI is still needed).

### C. Messages system

- [x] `sender_type` parameter (host/guest/agent/system) on messages (`Message.sender_type`, API `send_message`).
- [x] `sender_name` parameter on messages (`Message.sender_name`).
- [ ] Integrate messages with the booking system (threads can link `reservation_id`; UI to open a thread from a reservation is still needed).
- [ ] Connect messages to guest profiles (thread participant name; UI still needed).
- [ ] Link messages to house/property context (threads can link `property_id`; UI still needed).

### D. Theme & visual design

- [x] Apply the marketing website color scheme to the Flutter app (`GinataColors` in `frontend/lib/theme/ginata_theme.dart` now mirrors the website tokens).
- [x] Match the splash screen gradient to the website values.
- [x] Use a consistent primary color (`#173e35` via `GinataColors.primary`).
- [x] Unified visual identity across the marketing website, the Flutter app, and the in-app preview.

### E. Auth setup

- [ ] Super Admin placeholder password (bootstrap requires `GINATA_SUPER_ADMIN_EMAIL` env + bootstrap key; no placeholder is configured).
- [x] Auth system (Google OAuth, email/password sign-in, session validation).
- [x] Admin panel access route (`#/admin` handled in `frontend/lib/main.dart`; `AdminLoginScreen` / `AdminDashboardScreen`).

### F. Builds and deployment

- [x] Final Flutter web release build (`D:\flutter\bin\flutter.bat build web --no-wasm-dry-run --base-href /app/ --dart-define=API_URL=https://ginata-backend.onrender.com/api/v1`).
- [ ] Final Android release build (keystore file missing at `C:\Users\gkuni\.ginata-signing\gammaata-upload.jks`; debug APK produced at `frontend/build/app/outputs/flutter-apk/app-debug.apk`)
- [ ] Deploy to Cloudflare Pages (redeploy trigger needed).
- [x] Verify all image assets paths (splash logo/tree/wordmark preloads; confirmed in `frontend/web/index.html` and the build output).
