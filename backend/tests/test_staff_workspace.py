from datetime import datetime, time, timedelta
from urllib.parse import parse_qs, urlsplit

import pytest
from sqlalchemy import select

from backend.app.api.v1 import organization, staff
from backend.app.models.models import Subscription
from backend.app.services.staff_service import OPERATIONS_TIME_ZONE
from backend.tests.test_auth import PASSWORD, auth_env, headers, signup
from backend.tests.test_platform import platform_env


@pytest.fixture
def team_env(platform_env, monkeypatch):
    today = datetime.now(OPERATIONS_TIME_ZONE).date()
    monkeypatch.setattr(staff, "operations_now", lambda: datetime.combine(today, time(12), OPERATIONS_TIME_ZONE))
    client, factory, _ = platform_env
    for module in (organization, staff):
        client.app.include_router(module.router, prefix="/api/v1")
    owner = signup(client).json()
    with factory.begin() as db:
        subscription = db.scalar(select(Subscription).where(
            Subscription.organization_id == owner["organization_id"]
        ))
        subscription.plan, subscription.status = "premium", "active"
    return client, headers(owner["token"])


def invite(client, owner, email, role="staff"):
    invitation = client.post("/api/v1/organization/staff/invite", headers=owner, json={
        "full_name": email.split("@")[0], "email": email, "role": role,
    })
    assert invitation.status_code == 201, invitation.text
    link = urlsplit(invitation.json()["invite_url"])
    assert link.path == "/app/"
    accepted = client.post("/api/v1/auth/signup", json={
        "full_name": "Team member", "email": email, "password": PASSWORD,
        "invite_token": parse_qs(link.query)["invite"][0],
    })
    assert accepted.status_code == 201, accepted.text
    return accepted.json()["host"]["id"], headers(accepted.json()["token"])


def add_property(client, owner, name):
    response = client.post("/api/v1/properties", headers=owner, json={"name": name, "slug": name.lower()})
    assert response.status_code == 201, response.text
    return response.json()["id"]


def book(client, owner, property_id, arrival, departure, status="confirmed"):
    response = client.post("/api/v1/reservations", headers=owner, json={
        "property_id": property_id, "guest_first_name": "Private", "guest_last_name": "Guest",
        "check_in_date": arrival.isoformat(), "check_out_date": departure.isoformat(),
        "number_of_guests": 1, "reservation_status": status,
    })
    assert response.status_code == 201, response.text
    return response.json()["id"]


def test_team_turnover_access_and_readiness(team_env):
    client, owner = team_env
    cleaner_id, cleaner = invite(client, owner, "cleaner@example.com")
    _, colleague = invite(client, owner, "colleague@example.com")
    assigned = add_property(client, owner, "Villa")
    hidden = add_property(client, owner, "Loft")
    another_owner = headers(signup(client, "other@example.com").json()["token"])
    other_property = add_property(client, another_owner, "Cabin")
    for member in (cleaner, colleague):
        for endpoint in ("/properties", "/reservations", "/tasks", "/subscription", "/team/operations"):
            assert client.get(f"/api/v1{endpoint}", headers=member).status_code == 403

    assert client.put(f"/api/v1/team/properties/{other_property}", headers=owner, json={
        "staff_ids": [cleaner_id],
    }).status_code == 404
    assert client.put(f"/api/v1/team/properties/{assigned}", headers=owner, json={
        "staff_ids": [cleaner_id], "default_cleaner_id": cleaner_id,
    }).status_code == 200

    today = staff.operations_now().date()
    booking = book(client, owner, assigned, today - timedelta(days=2), today)
    book(client, owner, hidden, today - timedelta(days=2), today)
    book(client, owner, assigned, today, today + timedelta(days=2))
    board = client.get("/api/v1/team/my-work", headers=cleaner).json()
    assert board["properties"] == [{"id": assigned, "name": "Villa"}]
    assert len(board["tasks"]) == 2
    task = next(t for t in board["tasks"] if t["due_date"] == today.isoformat())
    assert task["next_arrival_time"] == "15:00"
    assert task["next_arrival_date"] == today.isoformat()
    assert "Private Guest" not in str(board)
    assert client.get("/api/v1/team/my-work", headers=colleague).json()["tasks"] == []

    thread = f"/api/v1/tasks/{task['id']}/messages"
    for member in (owner, cleaner):
        assert client.post(thread, headers=member, json={"body": "Keys collected"}).status_code == 201
    assert len(client.get(thread, headers=owner).json()) == 2
    assert client.get(thread, headers=cleaner).json()[1]["mine"]
    assert client.get(thread, headers=colleague).status_code == 404
    assert client.post(thread, headers=colleague, json={"body": "unassigned"}).status_code == 404
    assert client.get(thread, headers=another_owner).status_code in (403, 404)
    path = f"/api/v1/team/my-work/{task['id']}"
    assert client.patch(path, headers=colleague, json={"status": "done"}).status_code == 404
    assert client.patch(path, headers=cleaner, json={"status": "done"}).status_code == 409
    assert client.patch(path, headers=cleaner, json={"status": "in_progress"}).status_code == 200
    for item in task["checklist"]:
        assert client.patch(path, headers=cleaner, json={"check_item": item, "checked": True}).status_code == 200
    assert client.patch(path, headers=cleaner, json={"check_item": "linens", "checked": False}).json()["checked"] == [
        item for item in task["checklist"] if item != "linens"
    ]
    assert client.patch(path, headers=cleaner, json={"status": "done"}).status_code == 409
    assert client.patch(path, headers=cleaner, json={"check_item": "linens", "checked": True}).status_code == 200
    done = client.patch(path, headers=cleaner, json={"status": "done"})
    assert done.status_code == 200, done.text
    assert client.post(f"/api/v1/reservations/{booking}/check-out", headers=owner).status_code == 200
    assert len(client.get("/api/v1/team/my-work", headers=cleaner).json()["tasks"]) == 2

    def readiness():
        data = client.get("/api/v1/team/operations", headers=owner).json()
        return next(p["readiness"] for p in data["properties"] if p["id"] == assigned)

    assert readiness() == "ready"
    assert client.post(f"/api/v1/team/my-properties/{hidden}/issues", headers=cleaner, json={"title": "Leak"}).status_code == 404
    issue = client.post(f"/api/v1/team/my-properties/{assigned}/issues", headers=cleaner, json={"title": "Leak"})
    assert issue.status_code == 201, issue.text
    assert readiness() == "needs_attention"
    assert client.patch(f"/api/v1/tasks/{issue.json()['id']}", headers=owner, json={"status": "done"}).status_code == 200
    assert readiness() == "ready"

    assert client.put(f"/api/v1/team/properties/{assigned}", headers=owner, json={"staff_ids": []}).status_code == 200
    board = client.get("/api/v1/team/my-work", headers=cleaner).json()
    assert board["properties"] == board["tasks"] == []


def test_confirmation_retry_reschedule_and_cancellation(team_env):
    client, owner = team_env
    cleaner_id, cleaner = invite(client, owner, "cleaner@example.com")
    prop = add_property(client, owner, "Villa")
    assert client.put(f"/api/v1/team/properties/{prop}", headers=owner, json={
        "staff_ids": [cleaner_id], "default_cleaner_id": cleaner_id,
    }).status_code == 200
    today = staff.operations_now().date()
    booking = book(client, owner, prop, today + timedelta(days=7), today + timedelta(days=9), "draft")

    def tasks():
        return client.get("/api/v1/team/my-work", headers=cleaner).json()["tasks"]

    assert tasks() == []
    for _ in range(2):
        result = client.post(f"/api/v1/reservations/{booking}/confirm", headers=owner)
        assert result.status_code == 200, result.text
    task, = tasks()
    assert not task["available"]
    assert client.patch(f"/api/v1/team/my-work/{task['id']}", headers=cleaner, json={"status": "in_progress"}).status_code == 409

    later = (today + timedelta(days=11)).isoformat()
    edit = client.patch(f"/api/v1/reservations/{booking}", headers=owner, json={"check_out_date": later})
    assert edit.status_code == 200, edit.text
    updated, = tasks()
    assert updated["id"] == task["id"] and updated["due_date"] == later
    cancelled = client.post(f"/api/v1/reservations/{booking}/cancel", headers=owner)
    assert cancelled.status_code == 200, cancelled.text
    assert tasks() == []


def test_owner_and_staff_sign_in_separately_and_revocation_ends_staff_access(team_env):
    client, owner = team_env
    owner_profile = client.get("/api/v1/auth/me", headers=owner).json()
    member_id, _ = invite(client, owner, "cleaner@example.com")
    prop = add_property(client, owner, "Villa")
    assigned = client.put(f"/api/v1/team/properties/{prop}", headers=owner, json={"staff_ids": [member_id], "default_cleaner_id": member_id})
    assert assigned.status_code == 200
    today = staff.operations_now().date()
    book(client, owner, prop, today, today + timedelta(days=2))

    owner_login = client.post("/api/v1/auth/login", json={"email": owner_profile["email"], "password": PASSWORD})
    staff_login = client.post("/api/v1/auth/login", json={"email": "cleaner@example.com", "password": PASSWORD})
    assert owner_login.status_code == staff_login.status_code == 200
    assert owner_login.json()["host"]["role"] == "owner"
    assert staff_login.json()["host"]["role"] == "staff"
    staff_session = headers(staff_login.json()["token"])
    assert client.get("/api/v1/organization/staff", headers=staff_session).status_code == 403
    assert client.get("/api/v1/organization/staff", headers=owner).status_code == 200
    owner_session = headers(owner_login.json()["token"])
    assert client.get("/api/v1/team/my-work", headers=staff_session).json()["properties"] == [{"id": prop, "name": "Villa"}]
    assert client.get("/api/v1/team/operations", headers=owner_session).status_code == 200

    revoked = client.delete(f"/api/v1/organization/staff/{member_id}", headers=owner_session)
    assert revoked.status_code == 200
    assert client.get("/api/v1/team/my-work", headers=staff_session).status_code == 401
    overview = client.get("/api/v1/team/operations", headers=owner_session).json()
    assert overview["tasks"][0]["staff_id"] is None
    assert overview["properties"][0]["default_cleaner_id"] is None

    reactivate = client.patch(f"/api/v1/organization/staff/{member_id}", headers=owner_session, json={"is_active": True})
    assert reactivate.status_code == 200
    rejoined = client.post("/api/v1/auth/login", json={"email": "cleaner@example.com", "password": PASSWORD})
    assert rejoined.status_code == 200
    board = client.get("/api/v1/team/my-work", headers=headers(rejoined.json()["token"])).json()
    assert board["properties"] == board["tasks"] == []


def test_checked_in_turnover_waits_for_checkout_and_missed_arrival_is_overdue(team_env, monkeypatch):
    client, owner = team_env
    cleaner_id, cleaner = invite(client, owner, "cleaner@example.com")
    prop = add_property(client, owner, "Villa")
    assert client.put(f"/api/v1/team/properties/{prop}", headers=owner, json={
        "staff_ids": [cleaner_id], "default_cleaner_id": cleaner_id,
    }).status_code == 200
    today = staff.operations_now().date()
    booking = book(client, owner, prop, today - timedelta(days=2), today)
    book(client, owner, prop, today, today + timedelta(days=2))

    def set_time(hour):
        monkeypatch.setattr(staff, "operations_now", lambda: datetime.combine(today, time(hour), OPERATIONS_TIME_ZONE))

    def first_task():
        data = client.get("/api/v1/team/my-work", headers=cleaner).json()
        return next(task for task in data["tasks"] if task["due_date"] == today.isoformat())

    set_time(10)
    assert not first_task()["available"]
    assert "11:00 EAT" in first_task()["blocked_reason"]
    set_time(12)
    assert first_task()["available"]
    assert client.post(f"/api/v1/reservations/{booking}/check-in", headers=owner).status_code == 200
    set_time(15)
    task = first_task()
    assert task["overdue"] and not task["available"]
    assert client.patch(f"/api/v1/team/my-work/{task['id']}", headers=cleaner, json={"status": "in_progress"}).status_code == 409
    board = client.get("/api/v1/team/operations", headers=owner).json()
    assert board["properties"][0]["readiness"] == "needs_attention"
    assert client.post(f"/api/v1/reservations/{booking}/check-out", headers=owner).status_code == 200
    assert first_task()["available"]


def test_backfill_and_staff_alerts_are_scoped_and_retryable(team_env, platform_env, monkeypatch):
    from sqlalchemy import select
    from backend.app.models.models import OperationalTask, StaffTaskAlert
    from backend.app.services import staff_alert_service

    client, owner = team_env
    _, factory, _ = platform_env
    cleaner_id, cleaner = invite(client, owner, "cleaner@example.com")
    prop = add_property(client, owner, "Villa")
    assert client.put(f"/api/v1/team/properties/{prop}", headers=owner, json={
        "staff_ids": [cleaner_id], "default_cleaner_id": cleaner_id,
    }).status_code == 200
    today = staff.operations_now().date()
    booking = book(client, owner, prop, today + timedelta(days=2), today + timedelta(days=4))
    # Simulate a reservation that predates the task system.
    with factory.begin() as db:
        db.delete(db.scalar(select(OperationalTask).where(OperationalTask.reservation_id == booking)))
    path = "/api/v1/team/turnovers/backfill"
    assert client.post(path, headers=cleaner).status_code == 403
    assert client.post(path, headers=owner).json()["created"] == 1
    assert client.post(path, headers=owner).json()["created"] == 0
    assert len(client.get("/api/v1/team/my-work", headers=cleaner).json()["tasks"]) == 1

    attempted = []
    deliver = False

    def send(to, subject, title, body, **kwargs):
        attempted.append((to, body))
        return deliver

    monkeypatch.setattr(staff_alert_service, "send_email", send)
    staff_alert_service.deliver_staff_alerts(factory)
    with factory.begin() as db:
        alert = db.scalar(select(StaffTaskAlert))
        assert alert.status == "pending" and alert.attempts == 1
        alert.next_attempt_at = staff_alert_service.utc_now() - timedelta(seconds=1)
    deliver = True
    staff_alert_service.deliver_staff_alerts(factory)
    staff_alert_service.deliver_staff_alerts(factory)
    assert len(attempted) == 2
    assert all(address == "cleaner@example.com" and "Private Guest" not in body for address, body in attempted)
    owner_board = client.get("/api/v1/team/operations", headers=owner).json()
    assert owner_board["tasks"][0]["assignment_alert"] == "sent"

    second = book(client, owner, prop, today + timedelta(days=5), today + timedelta(days=7))
    assert client.post(f"/api/v1/reservations/{second}/cancel", headers=owner).status_code == 200
    staff_alert_service.deliver_staff_alerts(factory)
    assert len(attempted) == 2
    with factory() as db:
        assert db.scalar(select(StaffTaskAlert.status).where(
            StaffTaskAlert.task_id.in_(select(OperationalTask.id).where(OperationalTask.reservation_id == second)),
        )) == "skipped"

    colleague_id, _ = invite(client, owner, "colleague@example.com")
    assert client.put(f"/api/v1/team/properties/{prop}", headers=owner, json={
        "staff_ids": [cleaner_id, colleague_id], "default_cleaner_id": cleaner_id,
    }).status_code == 200
    manual = client.post("/api/v1/tasks", headers=owner, json={
        "property_id": prop, "kind": "maintenance", "title": "Inspect the sink",
    })
    assert manual.status_code == 201
    assignment = f"/api/v1/team/tasks/{manual.json()['id']}/assignment"
    for person in (cleaner_id, colleague_id, colleague_id):
        assert client.patch(assignment, headers=owner, json={"staff_id": person}).status_code == 200
    staff_alert_service.deliver_staff_alerts(factory)
    assert len(attempted) == 3 and attempted[-1][0] == "colleague@example.com"


def test_expired_invitation_can_be_replaced_safely(team_env, monkeypatch):
    client, owner = team_env
    sent = []
    clock = organization._now()
    monkeypatch.setattr(organization, "_now", lambda: clock)

    def deliver(recipient, subject, title, body, **kwargs):
        # An independent request can already see the committed invitation.
        data = client.get("/api/v1/organization/staff", headers=owner).json()
        assert any(i["email"] == recipient and i["status"] == "pending" for i in data["invites"])
        assert all(not i.get("invite_url") for i in data["invites"])
        assert kwargs["action_url"] in kwargs["plain_text"]
        sent.append(kwargs["action_url"])
        return len(sent) == 2

    monkeypatch.setattr(organization, "send_email", deliver)
    payload = {"email": "replacement@example.com", "full_name": "Test staff"}
    path = "/api/v1/organization/staff/invite"
    first = client.post(path, headers=owner, json=payload)
    assert first.status_code == 201 and not first.json()["email_sent"]
    assert client.post(path, headers=owner, json=payload).status_code == 409
    clock += timedelta(days=organization.INVITE_TTL_DAYS)
    second = client.post(path, headers=owner, json=payload)
    assert second.status_code == 201 and second.json()["email_sent"]
    assert len(sent) == 2 and sent[0] != sent[1]
    for link, status in zip(sent, (400, 201)):
        body = {**payload, "password": PASSWORD, "invite_token": parse_qs(urlsplit(link).query)["invite"][0]}
        assert client.post("/api/v1/auth/signup", json=body).status_code == status

@pytest.mark.parametrize("provider_status", [201, 401, 429])
def test_brevo_staff_invite_delivery_and_revocation(team_env, monkeypatch, provider_status):
    import httpx
    from backend.app.core.config import settings
    from backend.app.services import email_service

    client, owner = team_env
    monkeypatch.setattr(settings, "EMAIL_PROVIDER", "brevo")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "fixture-only")
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "sender@example.com")
    monkeypatch.setattr(settings, "APP_URL", "https://staging.example.com/")
    sent = []

    def deliver(url, **kwargs):
        assert url == "https://api.brevo.com/v3/smtp/email"
        sent.append(kwargs["json"])
        return httpx.Response(provider_status, json={})

    monkeypatch.setattr(email_service.httpx, "post", deliver)
    email = "invitee@example.com"
    endpoint = "/api/v1/organization/staff"
    response = client.post(endpoint + "/invite", headers=owner, json={
        "full_name": "New viewer", "email": email, "role": "viewer",
    })
    assert response.status_code == 201
    invitation = response.json()
    assert invitation["email_sent"] is (provider_status == 201)
    link = invitation["invite_url"]
    assert link.startswith("https://staging.example.com/app/?invite=")
    assert len(sent) == 1
    assert sent[0]["to"] == [{"email": email}]
    assert link in sent[0]["textContent"] and link in sent[0]["htmlContent"]
    if provider_status != 201:
        revoked = client.delete(endpoint + "/invites/" + invitation["id"], headers=owner)
        assert revoked.status_code == 200
    join = {"email": email, "password": PASSWORD, "full_name": "New viewer",
            "invite_token": parse_qs(urlsplit(link).query)["invite"][0]}
    result = client.post("/api/v1/auth/signup", json=join)
    assert result.status_code == (201 if provider_status == 201 else 400)
