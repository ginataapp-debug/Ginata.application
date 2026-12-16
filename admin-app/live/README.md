# Ginata Admin

Use the Ginata Admin Android app or [open Admin on the web](https://ginata.co.ke/admin/). Both require an existing, verified Super Admin account.

- Select **Sign in with Google** and choose the linked admin identity. Android opens the system browser. Tap **Open Ginata Admin** on the return page. Keep the app running until this finishes. If Android closes it, restart sign-in.
- To use a password, enter your email and password. **Reset password** emails a six-digit code. Enter the code and confirm a new password of at least 10 characters. Saving signs out other sessions and leaves Google linked.
- The Google authorization code is single use. PKCE ties it to the starting client. The Android verifier stays in the app, and the web verifier uses tab storage until return. Admin sign-in requires the server to confirm the existing role. It cannot provision a new admin.

- Overview lists pending payment reviews, trials ending soon and suspended hosts. Search for a workspace with the magnifier or Ctrl+K.
- Open Hosts to check access, people, homes and recent actions. Confirm the workspace and reason before changing access. Payment decisions, settings and plan prices affect the live service.
- Reports and exports may contain private records. Keep downloads on an authorized device.
- Sessions are held in memory. Closing or navigating away clears local access and attempts server logout. A 15-minute idle timer signs out the tab. Access is checked by the backend on each protected request. No additional MFA challenge was introduced.
- The production build publishes only the explicitly listed assets in this folder. Never copy offline prototype files to the production web root.

## Regression checks

From the repository root with backend dependencies, pytest, Playwright and its Chromium installed, run `python -m pytest admin-app/tests/test_connected.py`. The test routes browser requests to an isolated SQLite API. It must never submit test actions to real customer accounts.

Use `node --test frontend/scripts/*.test.mjs` and `python frontend/scripts/test_closed_tabs.py` for browser alerts. The latter injects test events through Chromium DevTools. A blocked headless browser verifies only the handler and payload. Use a notification-capable browser and a consenting host for provider delivery. These alerts are for the host inbox, separate from the admin console.
