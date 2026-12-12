# Admin Console rollout

## What changed

- Desktop uses a grouped sidebar for operations, billing, insights, and system tools. Mobile keeps touch-sized section tabs. Overview shortcuts open the payment and trial queues, and subscriptions can be searched and filtered.
- **Manage billing** opens from an organisation or subscription. The workspace shows plan, status, expiry, renewal, and recent audit history. Every action displays the selected organisation and requires a reason.
- **Grant or extend access** supports Pro and Premium for 30, 90, or 365 days. Switching plans preserves a longer existing paid period. Selecting the current paid plan adds the chosen time. Manual grants disable automatic renewal.
- **Turn off renewal** preserves a valid current paid period. **End paid access now** changes the organisation to Starter immediately and keeps its records. The console manages entitlement. Refunds, charging, and payment-provider reconciliation remain separate workflows.
- The backend rejects stale action requests, records the administrator and before/after billing state in the audit log, and sends an in-app subscription notice. An expired or active paid plan cannot be overwritten by extending a trial through the trial endpoints.

## Deploy the API before the web app

1. Apply the admin backend diff to the current branch deployed by Render in `xjijou/Ginata`. Keep the live Gmail transport, signup verification cutoff, and iCal changes. This review does not depend on the staff drafts.
2. Run the existing backend suite and `backend/tests/test_admin_billing.py` on staging. This change uses existing subscription, audit, and notification fields. It needs no schema migration or new environment variables.
3. Verify `GET` and `POST /api/v1/admin/organizations/{org_id}/billing` with an authorized Super Admin in staging. Confirm an ordinary owner receives 403. On a disposable organisation, grant Premium, check entitlement and audit history, turn off renewal on a subscription with a future period end, and cancel it back to Starter. Send a stale request and confirm the API requires a reload.
4. Confirm the Render backend is healthy and exposes both billing methods before publishing the matching Cloudflare web build. Use an authorized Super Admin to smoke-test navigation and read-only organisation billing in production. Check the Pages revision and record both deployed SHAs.

## Local verification

- 60 Flutter tests passed, including phone and desktop navigation and the billing confirmation workflow. The Cloudflare Pages package built locally.
- 131 backend tests passed. The existing security configuration module with hard-coded Windows fixture paths was excluded from this Linux run. The new billing test covered role enforcement, stale revisions, preserving a paid end date, trial protection, cancellation and audit history.

- The packaged web app signed in a local Super Admin in Chromium, found a test organisation using subscription search, and ended its paid plan against local FastAPI. The UI showed the audit entry and the backend confirmed the organisation was on Starter.

## Remaining backend work

- End-to-end staging verification on the Render branch and a real Google-authenticated Super Admin session.
- Payment-provider refund or credit workflows, approval for sensitive overrides, and reconciliation. The entitlement controls in this change leave payment records intact.
- Server-side pagination and plan/status filters for large subscription lists. The console currently filters the returned list in the browser.
- Review support and finance role permissions and whether to expose curated plan actions to those roles. The billing workspace currently requires Super Admin access.
- Audit the organisation-wide suspension/reactivation flow separately. Older suspend logic changes every member's active flag, which can lose a member's prior deactivation state.
