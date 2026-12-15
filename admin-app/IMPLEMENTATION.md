# Ginata Admin implementation plan

## Product direction

A platform operator should be able to answer three questions quickly. Which hosts need attention today? What has changed for a workspace? What will a proposed action do to that host? The app should open on exceptions and allow navigation from any review item to the affected workspace.

Keep the admin project separate from the host download. Start with the responsive browser app for desktop and mobile. Decide on a separate Android package only after live identity, session expiry and authorization are tested. The existing Ginata admin console stays available during development.

## API mapping for a connected version

The repository references are backend/app/api/v1/admin.py, frontend/lib/screens/admin_login_screen.dart and docs/ginata-admin-console-handoff.md. Confirm the deployed schema against the Render repository before integrating. Paths below are relative to the admin API prefix. The offline build makes none of these calls.

| Area | Contract to review | Required behavior |
| --- | --- | --- |
| Access | GET /session | Check identity before loading any workspace. Clear cached state on denial, expiration and sign-out. |
| Overview and reporting | GET /dashboard, /reports, /revenue, /revenue/export | Label reporting dates and currency. Use successful payments and separate amounts from entitlements. Show data freshness and partial failures. |
| Hosts, staff and inventory | GET /organizations, /organizations/{id}, /users, /properties | Add server search, paging, per-record access checks and minimal field selection. Keep private documents and guest details out of broad lists. |
| Host access | POST /organizations/{id}/action | Require a reason, show impact, prohibit self-suspension and preserve disabled staff flags. Handle legacy suspension conflicts explicitly. |
| Subscriptions | GET /subscriptions, GET and POST /organizations/{id}/billing | Submit the latest billing revision. On conflict, fetch a new snapshot and ask the operator to review it. Separate stopping renewal from ending paid access. |
| Trials | POST /subscriptions/{id}/trial/extend and /trial/revoke | Check eligibility on the server. An extension must never overwrite paid access. |
| Manual payments | GET /payments and /payments/manual, POST /payments/{id}/verify | Compare receipt, amount, payer, currency and provider state. Support approve, reject and needs information. Check settlement and activation independently. |
| Plans and settings | /plans and /settings | Use curated controls and server-side field allowlists. Preview impact, require appropriate authority and retain change history. No credential display. |
| Audit and export | GET /audit-logs, /organizations/{id}/export | Restrict exports by purpose, redact sensitive fields and log access. Use authoritative actor IDs and time stamps. |

## Release sequence

1. **Identity first.** Decide on a dedicated admin origin and test environment. Implement server-verified sign-in and MFA, session timeout, revocation and logout. Check the actual role on each request. Start with the existing Super Admin boundary. Define explicit permissions before granting a support or finance role. Never ship service-role credentials or a privileged API key in a client. Follow the [OWASP authorization guidance](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html).
2. **Read-only pilot.** Connect the overview and directories to staging. Verify empty results, partial failures, timeout recovery, search, server pagination and cross-workspace isolation. Test denial for anonymous visitors, hosts, staff and former administrators. Display only fields the role is allowed to view. Keep the prototype fixtures out of the live client.
3. **Protected actions.** Add a review step with the exact workspace, current state and proposed outcome. Use server validation, fresh authorization for sensitive changes, replay protection, explicit conflict handling and an audit record. Prevent duplicate payment approvals. Avoid silent retries on writes. Follow [OWASP transaction authorization guidance](https://cheatsheetseries.owasp.org/cheatsheets/Transaction_Authorization_Cheat_Sheet.html).
4. **Operations.** Add a service status view only from a trusted monitored source. Show delivery problems, booking request issues and integration failures using redacted summaries. No fabricated uptime, remote restarts or direct database access. Add server-side alert handling and audit retention. Validate accessible keyboard and screen reader flows on real devices.
5. **Acceptance.** Verify role restrictions, signing in again after expiry, stale edits, trial and paid plan preservation, provider reconciliation, reason capture, audit durability, redacted exports and rollbacks on staging. Require a reviewed release and a rollback route before replacing any live entry point.

## Outstanding decisions

Decide which roles may review financial evidence, which operations need a second approver and how long to retain exported data. The draft covers navigation and sample actions. It leaves production controls, billing effects, broader service monitoring, real integration testing and an admin APK for subsequent work.
