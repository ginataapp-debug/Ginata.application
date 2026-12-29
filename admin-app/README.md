# Ginata Admin

A separate responsive web app draft for Ginata platform administrators. Build date 15 December 2026. All hosts, prices, ledger entries and changes are fictional. The dashboard date is fixed for repeatable reviews. The production console runs separately. In this draft, floating confirmations use the Ginata tree and remain visible while hovered or focused. Dismiss them with the close button or Escape. The live console uses its own authenticated routes.

## Try it

Open Ginata-Admin.html in a browser after extracting the review ZIP. No installation or sign-in is required. Reload or choose Reset demo to restore all 48 workspaces and 120 homes. No real credentials, payment evidence or personal data should be entered.

1. Open the review queue using the bell. Review a payment, add a sample reason and confirm. Check the payment count, revenue and audit entry.
2. Open Trials ending soon. Extend one trial, then compare the new count to the Trial filter, which includes trials outside the seven-day window.
3. Use Ctrl K or the search icon to find Acacia Stays. Check the team, homes, renewal and activity in the host drawer. Try a plan change, suspension and reactivation. Cancel to return without applying the action.
4. Choose Reports, change the period and download the daily sample CSV. A single workspace can also be exported as JSON from its drawer.
5. Explore the mobile Menu or desktop navigation. On a phone the review queue appears before the chart.

## Project structure

- model.js owns sample data and validates simulated state transitions.
- admin.js renders the dashboard, directories, review flows, exports and audit history.
- admin.css controls the responsive layout, keyboard focus and motion preferences.
- build.py bundles the scripts and the existing Ginata logo and DM Sans files into one HTML file. It uses only the Python standard library.
- test_admin.py exercises the built page with Playwright Chromium.

From the repository root, build with `python admin-app/build.py` and open `admin-app/dist/Ginata-Admin.html`. Run `python admin-app/test_admin.py` with Python Playwright and Chromium installed. The source is independent of the host Flutter build. The local review bundle is ignored by Git. The hosted site build does not copy this directory.

## Scope and next work

This file has no backend, authorization, live API, sessions, browser persistence, real payment processing or email delivery. The content policy blocks connections and external assets. The audit history in this demo is temporary. Anyone who opens the file can operate its simulated controls. Never load live records or secrets into it.

Use the [implementation plan](IMPLEMENTATION.md) before connecting the separate admin client to any Ginata environment. The offline draft is for workflow review and cannot replace a protected admin service.
