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
