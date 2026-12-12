# Admin Console rollout

## What changed

- Desktop uses a grouped sidebar for operations, billing, insights, and system tools. Mobile keeps touch-sized section tabs. Overview shortcuts open the payment and trial queues, and subscriptions can be searched and filtered.
- **Manage billing** opens from an organisation or subscription. The workspace shows plan, status, expiry, renewal, and recent audit history. Every action displays the selected organisation and requires a reason.
- **Grant or extend access** supports Pro and Premium for 30, 90, or 365 days. Switching plans preserves a longer existing paid period. Selecting the current paid plan adds the chosen time. Manual grants disable automatic renewal.
- **Turn off renewal** preserves a valid current paid period. **End paid access now** changes the organisation to Starter immediately and keeps its records. The console manages entitlement. Refunds, charging, and payment-provider reconciliation remain separate workflows.
- The backend rejects stale action requests, records the administrator and before/after billing state in the audit log, and sends an in-app subscription notice. An expired or active paid plan cannot be overwritten by extending a trial through the trial endpoints.

## Organisation reactivation

Suspending an organisation revokes its sessions and preserves each member's active flag. The session issuer refuses new sessions during suspension. Reactivation restores access only to active members. A legacy suspension without an audit marker blocks reactivation with HTTP 409 because the original access flags cannot be inferred. Review those members individually with the owner before a staging-approved recovery. A Super Admin cannot suspend their own organisation.

Port the change to `_issue_session` in `backend/app/api/v1/auth.py` as a small merge onto the active Render implementation. Preserve the live Gmail verification code flow and signup verification cutoff. Apply the organization action change in `admin.py` with it. There is no migration for this fix.

## Deploy the API before the web app

1. Apply the admin backend diff to the current branch deployed by Render in `xjijou/Ginata`. Keep the live Gmail transport, signup verification cutoff, and iCal changes. This review does not depend on the staff drafts.
2. Run the existing backend suite and `backend/tests/test_admin_billing.py` on staging. This change uses existing subscription, audit, and notification fields. It needs no schema migration or new environment variables.
3. Verify `GET` and `POST /api/v1/admin/organizations/{org_id}/billing` with an authorized Super Admin in staging. Confirm an ordinary owner receives 403. On a disposable organisation, grant Premium, check entitlement and audit history, turn off renewal on a subscription with a future period end, and cancel it back to Starter. Send a stale request and confirm the API requires a reload.
4. On a disposable staging organisation, sign in an owner and an active worker, and separately disable a second worker. Suspend and reactivate. Confirm prior sessions are expired, an active worker can sign in again, and the disabled worker stays blocked. Check an authorized password-reset inbox as a Gmail regression check.
5. Confirm the Render backend is healthy and exposes both billing methods before publishing the matching Cloudflare web build. Use an authorized Super Admin to smoke-test navigation and read-only organisation billing in production. Check the Pages revision and record both deployed SHAs.

## Local verification

- After merging the released web baseline (`de4c007`), the Overview shows its metrics as soon as its request finishes. Audit history and the other sections continue loading with a progress indicator. The regression test holds the audit response open and checks that Overview is already usable. All 63 Flutter tests and the two focused admin backend tests passed on this revision.
- 60 Flutter tests passed, including phone and desktop navigation and the billing confirmation workflow. The Cloudflare Pages package built locally.
- 132 backend tests passed after the reactivation fix. The regression reproduced an individually disabled worker gaining access before the fix and now verifies the worker remains disabled, prior sessions expire, and a legacy suspension requires review. The existing security configuration module with hard-coded Windows fixture paths was excluded from this Linux run. The new billing test covered role enforcement, stale revisions, preserving a paid end date, trial protection, cancellation and audit history.

- The packaged web app signed in a local Super Admin in Chromium, found a test organisation using subscription search, and ended its paid plan against local FastAPI. The UI showed the audit entry and the backend confirmed the organisation was on Starter.

## Remaining backend work

- Live Render exposes the admin session endpoint. The organisation billing route was absent from the live OpenAPI document when checked. The release owner still needs to apply and test the API changes in `xjijou/Ginata` before deploying the web build.
- End-to-end staging verification on the Render branch and a real Google-authenticated Super Admin session.
- Payment-provider refund or credit workflows, approval for sensitive overrides, and reconciliation. The entitlement controls in this change leave payment records intact.
- Server-side pagination and plan/status filters for large subscription lists. The console currently filters the returned list in the browser.
- Review support and finance role permissions and whether to expose curated plan actions to those roles. The billing workspace currently requires Super Admin access.
- Review any organisations still suspended by the older implementation. Before raising production access, confirm individual staff status with the owner and record the decision in the audit trail.
