from datetime import timedelta

from sqlalchemy import select

from backend.app.api.v1 import admin
from backend.app.models.models import AuditLog, HostUser, Organization, Subscription
from backend.tests.test_auth import PASSWORD, auth_env, headers, now, signup
from backend.tests.test_platform import platform_env


def test_super_admin_grant_renewal_cancellation_and_audit(platform_env):
    client, factory, _ = platform_env
    client.app.include_router(admin.router, prefix="/api/v1")
    host = signup(client).json()
    operator = signup(client, "operator@example.com").json()
    org_id = host["organization_id"]
    with factory.begin() as db:
        profile = db.get(HostUser, operator["host"]["id"])
        profile.is_super_admin, profile.admin_role = True, "super_admin"
        subscription = db.get(Subscription, org_id)
        subscription.plan, subscription.status = "pro", "active"
        subscription.current_period_end = now() + timedelta(days=45)
        subscription.auto_renew = True

    staff = headers(host["token"])
    super_admin = headers(operator["token"])
    path = f"/api/v1/admin/organizations/{org_id}/billing"
    initial = client.get(path, headers=super_admin).json()
    assert client.get(path, headers=staff).status_code == 403
    grant = {
        "action": "grant_access", "plan": "premium", "days": 30,
        "revision": initial["revision"], "reason": "Support-approved plan upgrade",
    }
    assert client.post(path, headers=staff, json=grant).status_code == 403
    assert client.post(path, headers=super_admin, json={**grant, "reason": "  a "}).status_code == 422
    renewal = client.post(path, headers=super_admin, json={
        "action": "stop_renewal", "revision": initial["revision"], "reason": "Customer request",
    })
    assert renewal.status_code == 200, renewal.text
    stopped = renewal.json()
    assert stopped["subscription"]["current_period_end"] == initial["subscription"]["current_period_end"]
    assert not stopped["subscription"]["auto_renew"]
    assert client.post(path, headers=super_admin, json=grant).status_code == 409

    changed = client.post(path, headers=super_admin, json={**grant, "revision": stopped["revision"]})
    assert changed.status_code == 200, changed.text
    upgraded = changed.json()
    assert upgraded["subscription"]["plan"] == "premium"
    assert upgraded["subscription"]["current_period_end"] == stopped["subscription"]["current_period_end"]
    assert client.get("/api/v1/subscription", headers=staff).json()["plan"] == "premium"
    assert client.post(f"/api/v1/admin/subscriptions/{org_id}/trial/extend", headers=super_admin).status_code == 409

    cancelled = client.post(path, headers=super_admin, json={
        "action": "cancel_now", "revision": upgraded["revision"], "reason": "Customer confirmed cancellation",
    })
    assert cancelled.status_code == 200, cancelled.text
    result = cancelled.json()
    assert not result["can_cancel_now"]
    assert result["subscription"]["plan"] == "starter"
    assert client.get("/api/v1/subscription", headers=staff).json()["plan"] == "starter"
    assert [item["action"] for item in result["history"][:3]] == [
        "admin_cancel_now", "admin_grant_access", "admin_stop_renewal",
    ]
    with factory() as db:
        entry = db.scalar(select(AuditLog).where(
            AuditLog.organization_id == org_id, AuditLog.action == "admin_cancel_now",
        ))
        assert entry.details["before"]["plan"] == "premium"
        assert entry.details["after"]["plan"] == "starter"
        assert entry.details["changed_by"] == "operator@example.com"


def test_suspension_preserves_disabled_members_and_invalidates_sessions(platform_env):
    client, factory, _ = platform_env
    client.app.include_router(admin.router, prefix="/api/v1")
    owner = signup(client).json()
    enabled = signup(client, "enabled@example.com").json()
    disabled = signup(client, "disabled@example.com").json()
    operator = signup(client, "operator@example.com").json()
    org = owner["organization_id"]
    with factory.begin() as db:
        profile = db.get(HostUser, operator["host"]["id"])
        profile.is_super_admin, profile.admin_role = True, "super_admin"
        for member, active in ((enabled, True), (disabled, False)):
            host = db.get(HostUser, member["host"]["id"])
            host.organization_id, host.role, host.is_active = org, "staff", active

    endpoint = f"/api/v1/admin/organizations/{org}/action"
    auth = headers(operator["token"])
    def action(name):
        return client.post(endpoint, headers=auth, json={
            "organization_id": org, "action": name, "reason": "Staging incident drill",
        })

    assert action("suspend").status_code == 200
    assert action("suspend").status_code == 200
    assert client.post("/api/v1/auth/login", json={"email": owner["host"]["email"], "password": PASSWORD}).status_code == 403
    assert action("reactivate").status_code == 200
    assert client.get("/api/v1/auth/me", headers=headers(enabled["token"])).status_code == 401
    assert client.post("/api/v1/auth/login", json={"email": "enabled@example.com", "password": PASSWORD}).status_code == 200
    assert client.post("/api/v1/auth/login", json={"email": "disabled@example.com", "password": PASSWORD}).status_code == 403

    with factory.begin() as db:
        db.get(Organization, org).is_active = False
        entry = db.scalar(select(AuditLog).where(AuditLog.organization_id == org, AuditLog.action == "organization_suspend"))
        entry.details = {"reason": "Old suspension"}
    assert action("reactivate").status_code == 409


def test_admin_directories_use_bounded_queries_and_keep_filters(platform_env):
    from sqlalchemy import event
    from backend.app.models.models import SubscriptionPayment

    client, factory, _ = platform_env
    client.app.include_router(admin.router, prefix="/api/v1")
    owner = signup(client, "sample-owner@example.com").json()
    operator = signup(client, "qa-admin@example.com").json()
    org_id = owner["organization_id"]
    with factory.begin() as db:
        profile = db.get(HostUser, operator["host"]["id"])
        profile.is_super_admin, profile.admin_role = True, "super_admin"
        db.get(Organization, org_id).name = "Pine Lodge"
        for ix in range(3):
            db.add(SubscriptionPayment(
                organization_id=org_id, plan="pro", billing_period="monthly",
                amount=900, phone_number="+254700000000", status="pending",
                provider="mpesa_manual", host_id=profile.id if ix == 0 else None,
            ))
        engine = db.get_bind()

    statements = []

    def record_sql(conn, cursor, statement, *args):
        if statement.lstrip().upper().startswith("SELECT"):
            statements.append(statement)

    with factory() as db:
        event.listen(engine, "before_cursor_execute", record_sql)
        try:
            for endpoint in (admin.admin_organizations, admin.admin_users, admin.admin_subscriptions,
                             admin.admin_payments, admin.admin_manual_payments, admin.admin_properties):
                statements.clear()
                kwargs = {"status_filter": None} if endpoint in (admin.admin_manual_payments, admin.admin_properties) else {}
                endpoint(db=db, **kwargs)
                assert len(statements) == 1, (endpoint.__name__, len(statements))
        finally:
            event.remove(engine, "before_cursor_execute", record_sql)

    auth = headers(operator["token"])
    root = "/api/v1/admin"
    assert client.get(root + "/subscriptions", headers=headers(owner["token"])).status_code == 403
    orgs = client.get(root + "/organizations?search=pine", headers=auth).json()
    assert [(o["id"], o["staff_count"], o["property_count"]) for o in orgs] == [(org_id, 1, 0)]
    for endpoint in ("organizations", "users", "payments", "payments/manual"):
        url = root + "/" + endpoint
        first = client.get(url, headers=auth, params={"limit": 1}).json()
        second = client.get(url, headers=auth, params={"limit": 1, "offset": 1}).json()
        assert len(first) == len(second) == 1 and first[0]["id"] != second[0]["id"]
        assert client.get(url, headers=auth, params={"search": "%"}).json() == []
        assert client.get(url, headers=auth, params={"search": "Pine"}).json()
        assert client.get(url, headers=auth, params={"limit": 999}).status_code == 422
        assert client.get(url, headers=headers(owner["token"])).status_code == 403
    with factory.begin() as db:
        db.get(Organization, org_id).city = "=2+3"
    exported = client.get(root + f"/organizations/{org_id}/export", headers=auth)
    assert exported.status_code == 200
    assert "City,'=2+3" in exported.text
    assert client.get(root + f"/organizations/{org_id}/export", headers=headers(owner["token"])).status_code == 403
    assert client.get(root + "/organizations?state=suspended", headers=auth).json() == []
    assert client.get(root + "/organizations?state=trial", headers=auth).json()
    response = client.get(root + "/subscriptions?search=pine&limit=1", headers=auth)
    assert response.status_code == 200
    assert [s["organization_id"] for s in response.json()] == [org_id]
    assert client.get(root + "/subscriptions?search=pine&offset=1", headers=auth).json() == []
    assert client.get(root + "/subscriptions?limit=0", headers=auth).status_code == 422
    assert client.get(root + "/subscriptions?offset=-1", headers=auth).status_code == 422
    assert len(client.get(root + "/subscriptions", headers=auth).json()) == 2
    assert client.get(root + "/audit-logs?limit=-1", headers=auth).status_code == 422
    manual = client.get(root + "/payments/manual", headers=auth).json()
    assert len(manual) == 3 and all(item["organization_name"] == "Pine Lodge" for item in manual)
    assert all(item["host_email"] != operator["host"]["email"] for item in manual)
    ledger = client.get(root + "/payments?org_id=" + org_id, headers=auth).json()
    assert len(ledger) == 3 and all(item["host_email"] == owner["host"]["email"] for item in ledger)
    with factory.begin() as db:
        db.get(Organization, org_id).name = "=sample"
        db.get(SubscriptionPayment, ledger[0]["id"]).status = "successful"
    report = client.get(root + "/revenue/export?end_date=9999-12-31", headers=auth)
    assert report.status_code == 200 and "'=sample" in report.text
    assert report.text.count("900.00") == 1 and "'+254700000000" in report.text
    assert client.get(root + "/revenue?start_date=2026-02-01&end_date=2026-01-01", headers=auth).status_code == 422


def test_admin_actions_match_target_and_reject_false_trial_audits(platform_env):
    client, factory, _ = platform_env
    client.app.include_router(admin.router, prefix="/api/v1")
    owner = signup(client).json()
    operator = signup(client, "admin-test@example.com").json()
    org = owner["organization_id"]
    with factory.begin() as db:
        profile = db.get(HostUser, operator["host"]["id"])
        profile.is_super_admin, profile.admin_role = True, "super_admin"
        sub = db.get(Subscription, org)
        sub.status, sub.plan = "active", "premium"

    auth = headers(operator["token"])
    path = f"/api/v1/admin/organizations/{org}/action"
    payload = {"organization_id": org, "reason": "Operator review", "action": "revoke_trial"}
    assert client.post(path, json=payload, headers=auth).status_code == 409
    for change in ({"organization_id": operator["organization_id"]}, {"reason": "    "}):
        body = {**payload, "action": "suspend", **change}
        assert client.post(path, json=body, headers=auth).status_code == 422
    with factory() as db:
        assert db.get(Organization, org).is_active
        assert db.get(Subscription, org).plan == "premium"
        assert db.scalar(select(AuditLog).where(
            AuditLog.organization_id == org, AuditLog.action == "organization_revoke_trial"
        )) is None
