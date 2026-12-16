# Ginata Admin

Open [Admin](https://ginata.co.ke/admin/) with an existing Super Admin account. On mobile, use the browser's Add to Home Screen option. The host app is available at [Ginata](https://ginata.co.ke/app/). Other sign-in options opens the existing Flutter console. No shared browser login is assumed.

- Overview lists pending payment reviews, trials ending soon and suspended hosts. Search for a workspace with the magnifier or Ctrl+K.
- Open Hosts to check access, people, homes and recent actions. Confirm the workspace and reason before changing access. Payment decisions, settings and plan prices affect the live service.
- Reports and exports may contain private records. Keep downloads on an authorized device.
- Sessions are held in memory. Closing or navigating away clears local access and attempts server logout. A 15-minute idle timer signs out the tab. Access is checked by the backend on each protected request. No additional MFA challenge was introduced.
- The production build publishes only the explicitly listed assets in this folder. Never copy offline prototype files to the production web root.

## Regression checks

From the repository root with backend dependencies, pytest, Playwright and its Chromium installed, run `python -m pytest admin-app/tests/test_connected.py`. The test routes browser requests to an isolated SQLite API. It must never submit test actions to real customer accounts.

Use `node --test frontend/scripts/*.test.mjs` and `python frontend/scripts/test_closed_tabs.py` for browser alerts. The latter injects test events through Chromium DevTools. A blocked headless browser verifies only the handler and payload. Use a notification-capable browser and a consenting host for provider delivery. These alerts are for the host inbox, separate from the admin console.
