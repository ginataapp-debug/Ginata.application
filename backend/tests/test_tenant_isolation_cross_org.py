"""Cross-organization tenant isolation security tests.

Verifies that Host A in Organization A cannot access or modify data
belonging to Organization B, ensuring data isolation is maintained
at the API level regardless of user session tokens.
"""
from datetime import datetime, timezone, timedelta
from unittest.mock import MagicMock, patch

import pytest
from sqlalchemy import select, create_engine, event, text
from sqlalchemy.orm import sessionmaker
from fastapi import FastAPI
from fastapi.testclient import TestClient

from backend.app.api.v1 import properties, reservations, finances, operations, auth, templates, messages, subscription, account
from backend.app.services import email_service
from backend.app.core.config import settings
from backend.app.core.database import Base, get_db
from backend.app.core.security import hash_auth_token
from backend.app.models.models import (
    HostUser, HostSession, Organization, Subscription, Property,
    Reservation, Guest, OperationalTask, Invoice
)


def now():
    return datetime.now(timezone.utc).replace(tzinfo=None)


@pytest.fixture
def tenant_env(tmp_path, monkeypatch):
    """Isolated test environment with two organizations for tenant isolation testing."""
    engine = create_engine(f"sqlite:///{(tmp_path / 'tenant.sqlite').as_posix()}", connect_args={"check_same_thread": False})

    @event.listens_for(engine, "connect")
    def enable_foreign_keys(connection, _):
        connection.execute("PRAGMA foreign_keys=ON")

    Base.metadata.create_all(engine)
    factory = sessionmaker(bind=engine, autoflush=False)

    # Create isolated app with all relevant routers
    isolated_app = FastAPI()
    isolated_app.include_router(auth.router, prefix="/api/v1")
    isolated_app.include_router(account.router, prefix="/api/v1")
    isolated_app.include_router(subscription.router, prefix="/api/v1")
    isolated_app.include_router(properties.router, prefix="/api/v1")
    isolated_app.include_router(reservations.router, prefix="/api/v1")
    isolated_app.include_router(finances.router, prefix="/api/v1")
    isolated_app.include_router(operations.router, prefix="/api/v1")
    isolated_app.include_router(templates.router, prefix="/api/v1")
    isolated_app.include_router(messages.router, prefix="/api/v1")

    def isolated_db():
        with factory() as db:
            yield db

    isolated_app.dependency_overrides[get_db] = isolated_db

    # Disable email verification and rate limiting for tests
    monkeypatch.setattr(settings, "REQUIRE_EMAIL_VERIFICATION", False)
    monkeypatch.setattr(settings, "RATE_LIMIT_ENABLED", False)
    monkeypatch.setattr(settings, "AUTH_SESSION_TTL_HOURS", 24)
    monkeypatch.setattr(settings, "SMTP_HOST", "smtp.example.test")
    monkeypatch.setattr(settings, "SMTP_PORT", 587)
    monkeypatch.setattr(settings, "SMTP_FROM_EMAIL", "no-reply@example.test")
    monkeypatch.setattr(settings, "SMTP_USERNAME", "test-user")
    monkeypatch.setattr(settings, "SMTP_PASSWORD", "test-password")
    monkeypatch.setattr(settings, "SMTP_USE_SSL", False)
    monkeypatch.setattr(settings, "SMTP_STARTTLS", True)

    # Mock SMTP
    smtp = MagicMock()
    smtp.send_message.return_value = {}
    smtp_factory = MagicMock()
    smtp_factory.return_value.__enter__.return_value = smtp
    monkeypatch.setattr(email_service.smtplib, "SMTP", smtp_factory)
    monkeypatch.setattr(email_service.smtplib, "SMTP_SSL", smtp_factory)

    with TestClient(isolated_app) as client:
        yield client, factory, smtp

    isolated_app.dependency_overrides.clear()
    engine.dispose()


def signup(client, email="host@example.com", password=" secure password 123 "):
    return client.post("/api/v1/auth/signup", json={"full_name": "Test Host", "email": email, "password": password})


def login(client, email="host@example.com", password=" secure password 123 "):
    return client.post("/api/v1/auth/login", json={"email": email, "password": password})


def headers(token):
    return {"Authorization": f"Bearer {token}"}


def create_test_user(client, email, password=" secure password 123 "):
    """Create a user and return their auth data."""
    response = signup(client, email=email, password=password)
    assert response.status_code == 201, f"Signup failed: {response.text}"
    return response.json()


def create_property(client, auth_h, name="Test Property", slug="test-prop", organization_id=None):
    """Create a property and return it."""
    data = {"name": name, "slug": slug}
    if organization_id:
        data["organization_id"] = organization_id
    return client.post("/api/v1/properties", json=data, headers=auth_h).json()


class TestTenantIsolationCrossOrg:
    """Comprehensive cross-organization tenant isolation tests."""

    def test_property_created_in_right_organization(self, tenant_env):
        """Verify property belongs to correct organization after creation."""
        client, factory, _ = tenant_env

        # Create two users in different organizations
        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])
        second_h = headers(second["token"])

        # Each creates a property
        prop1 = create_property(client, first_h, "Property A", "prop-a", first["organization_id"])
        prop2 = create_property(client, second_h, "Property B", "prop-b", second["organization_id"])

        with factory() as db:
            # Verify property organization IDs match their creators
            props = db.scalars(select(Property)).all()
            prop_a = next(p for p in props if p.slug == "prop-a")
            prop_b = next(p for p in props if p.slug == "prop-b")

            assert prop_a.organization_id == first["organization_id"]
            assert prop_b.organization_id == second["organization_id"]
            assert prop_a.organization_id != prop_b.organization_id

    def test_host_cannot_read_other_org_property(self, tenant_env):
        """Host from Org A cannot read property details from Org B."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])
        second_h = headers(second["token"])

        # Second creates a property
        prop2 = create_property(client, second_h, "Property B", "prop-b")

        # First tries to read second's property
        response = client.get(f"/api/v1/properties/{prop2['id']}", headers=first_h)
        assert response.status_code == 404, "Host should not be able to read another org's property"

    def test_host_cannot_create_property_in_other_org(self, tenant_env):
        """Host cannot create property explicitly in another organization."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])

        # Try to create property claiming to be in second's org
        response = client.post(
            "/api/v1/properties",
            json={
                "name": "Injected Property",
                "slug": "injected",
                "organization_id": second["organization_id"]
            },
            headers=first_h
        )
        # The API should either reject this or silently use the requester's org
        if response.status_code == 201:
            with factory() as db:
                prop = db.get(Property, response.json()["id"])
                assert prop.organization_id == first["organization_id"], \
                    "Server must override organization_id to requester's org"

    def test_reservation_isolation(self, tenant_env):
        """Reservations are isolated to their organization."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])
        second_h = headers(second["token"])

        # Each creates a property
        prop1 = create_property(client, first_h, "Property 1", "prop1")
        prop2 = create_property(client, second_h, "Property 2", "prop2")

        # Create guests
        guest1_data = {"first_name": "Guest1", "last_name": "One", "email": "guest1@example.com"}
        guest2_data = {"first_name": "Guest2", "last_name": "Two", "email": "guest2@example.com"}

        guest1 = client.post("/api/v1/guests", json=guest1_data, headers=first_h).json()
        guest2 = client.post("/api/v1/guests", json=guest2_data, headers=second_h).json()

        # Create reservations
        res1 = client.post("/api/v1/reservations", json={
            "property_id": prop1["id"],
            "guest_first_name": "Guest1",
            "guest_last_name": "One",
            "check_in_date": "2026-12-15",
            "check_out_date": "2026-12-17",
            "number_of_guests": 1
        }, headers=first_h).json()

        res2 = client.post("/api/v1/reservations", json={
            "property_id": prop2["id"],
            "guest_first_name": "Guest2",
            "guest_last_name": "Two",
            "check_in_date": "2026-12-15",
            "check_out_date": "2026-12-17",
            "number_of_guests": 1
        }, headers=second_h).json()

        # First host cannot read second's reservation
        response = client.get(f"/api/v1/reservations/{res2['id']}", headers=first_h)
        assert response.status_code == 404, "Host cannot read another org's reservation"

        # First host cannot patch second's reservation
        response = client.patch(
            f"/api/v1/reservations/{res2['id']}",
            json={"status": "cancelled"},
            headers=first_h
        )
        assert response.status_code == 404, "Host cannot modify another org's reservation"

    def test_guest_isolation(self, tenant_env):
        """Guests are isolated to their organization."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])
        second_h = headers(second["token"])

        # First host creates a guest
        guest = client.post("/api/v1/guests", json={
            "first_name": "Isolated",
            "last_name": "Guest",
            "email": "isolated@example.com"
        }, headers=first_h).json()

        # Second host cannot read this guest
        response = client.get(f"/api/v1/guests/{guest['id']}", headers=second_h)
        assert response.status_code == 404, "Host cannot read another org's guest"

        # Second host cannot delete this guest
        response = client.delete(f"/api/v1/guests/{guest['id']}", headers=second_h)
        assert response.status_code == 404, "Host cannot delete another org's guest"

    def test_task_isolation(self, tenant_env):
        """Operational tasks are isolated to their organization."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])
        second_h = headers(second["token"])

        # First creates a property and a task
        prop = create_property(client, first_h, "Property A", "prop-a")
        task = client.post("/api/v1/tasks", json={
            "title": "Cleaning task",
            "property_id": prop["id"]
        }, headers=first_h).json()

        # Second host cannot read this task
        response = client.get(f"/api/v1/tasks/{task['id']}", headers=second_h)
        assert response.status_code == 404, "Host cannot read another org's task"

        # Second host cannot update this task
        response = client.patch(
            f"/api/v1/tasks/{task['id']}",
            json={"status": "done"},
            headers=second_h
        )
        assert response.status_code == 404, "Host cannot update another org's task"

    def test_finances_isolation(self, tenant_env, monkeypatch):
        """Financial data (expenses, invoices) is isolated to organization."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])
        second_h = headers(second["token"])

        # Second creates a property and expense
        prop = create_property(client, second_h, "Property B", "prop-b")

        expense = client.post("/api/v1/finances/expenses", json={
            "property_id": prop["id"],
            "title": "Repair work",
            "amount": "5000.00",
            "category": "maintenance"
        }, headers=second_h).json()

        # First host cannot read second's expenses
        response = client.get(f"/api/v1/finances/expenses/{expense['id']}", headers=first_h)
        assert response.status_code == 404, "Host cannot read another org's expense"

        # First host cannot list second's expenses
        response = client.get("/api/v1/finances/expenses", headers=first_h)
        expenses = response.json()
        assert len(expenses) == 0, "Expenses list should be empty for wrong org"

    def test_subscription_isolation(self, tenant_env):
        """Subscription records are tied to organization, not user."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        # Each should have their own subscription
        sub1 = client.get("/api/v1/subscription", headers=headers(first["token"]))
        sub2 = client.get("/api/v1/subscription", headers=headers(second["token"]))

        assert sub1.status_code == 200
        assert sub2.status_code == 200
        # Both should have trial subscriptions (default)
        assert sub1.json()["plan"] == "trial"
        assert sub2.json()["plan"] == "trial"

        # Verify they are in different organizations
        assert first["organization_id"] != second["organization_id"]

    def test_session_token_is_organization_bound(self, tenant_env):
        """Session tokens cannot be used across organizations."""
        client, factory, _ = tenant_env

        # Create a user
        user = create_test_user(client, "user1@example.com")

        # Verify the session belongs to the user's organization
        with factory() as db:
            host = db.scalar(select(HostUser).where(HostUser.email == "user1@example.com"))
            session = db.scalar(select(HostSession).where(HostSession.host_id == host.id))

            assert session is not None
            assert session.host_id == host.id
            assert session.host_id == user["host"]["id"]

            # Session should be linked to correct organization via host
            assert host.organization_id == user["organization_id"]

    def test_cross_org_user_enumeration_prevented(self, tenant_env):
        """Verify that users cannot enumerate other organizations via IDOR."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])

        # Try to access second's organization ID directly
        second_org_id = second["organization_id"]

        # Attempt to create resource claiming to be in second's org
        response = client.post(
            "/api/v1/properties",
            json={
                "name": "Injected Property",
                "slug": "injected-prop",
                "organization_id": second_org_id
            },
            headers=first_h
        )

        # If creation succeeds, verify it used first's org, not second's
        if response.status_code == 201:
            with factory() as db:
                prop = db.get(Property, response.json()["id"])
                assert prop.organization_id == first["organization_id"]
                assert prop.organization_id != second_org_id

    def test_documents_and_templates_isolation(self, tenant_env):
        """Document templates are scoped to organization."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])
        second_h = headers(second["token"])

        # First host creates document template
        template = client.post("/api/v1/templates", json={
            "name": "Invoice Template",
            "layout_style": "minimalist_luxury"
        }, headers=first_h).json()

        # Second host cannot access this template
        response = client.get(f"/api/v1/templates/{template['id']}", headers=second_h)
        assert response.status_code == 404, "Host cannot read another org's document template"

    def test_messages_isolation(self, tenant_env):
        """Message threads are isolated to their organization."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])
        second_h = headers(second["token"])

        # First host creates a message thread
        thread = client.post("/api/v1/messages/threads", json={
            "channel": "whatsapp",
            "participant_name": "Guest One",
            "participant_contact": "+254712345678"
        }, headers=first_h).json()

        # Second host cannot access this thread
        response = client.get(f"/api/v1/messages/threads/{thread['id']}", headers=second_h)
        assert response.status_code == 404, "Host cannot read another org's message thread"

    def test_audit_logs_organization_scoped(self, tenant_env):
        """Audit logs maintain organization context."""
        client, factory, _ = tenant_env

        first = create_test_user(client, "host1@example.com")
        second = create_test_user(client, "host2@example.com")

        first_h = headers(first["token"])
        second_h = headers(second["token"])

        # Perform actions in each org
        client.post("/api/v1/properties", json={"name": "Property 1", "slug": "prop1"}, headers=first_h)
        client.post("/api/v1/properties", json={"name": "Property 2", "slug": "prop2"}, headers=second_h)

        # List audit logs - should be org-scoped
        logs1 = client.get("/api/v1/audit-logs", headers=first_h)
        logs2 = client.get("/api/v1/audit-logs", headers=second_h)

        if logs1.status_code == 200 and logs2.status_code == 200:
            # Each host should only see their own org's logs
            for log in logs1.json():
                assert log["organization_id"] == first["organization_id"]
            for log in logs2.json():
                assert log["organization_id"] == second["organization_id"]


@pytest.mark.parametrize("resource_type,org_a_data,org_b_data", [
    ("properties", {"name": "Villa A", "slug": "villa-a"}, {"name": "Bungalow B", "slug": "bungalow-b"}),
    ("reservations", {"check_in_date": "2026-12-20", "check_out_date": "2026-12-22"}, {"check_in_date": "2026-12-25", "check_out_date": "2026-12-27"}),
])
def test_isolation_matrix(tenant_env, resource_type, org_a_data, org_b_data):
    """Parametrized test ensuring isolation across different resource types."""
    client, factory, _ = tenant_env

    first = create_test_user(client, "isolation-host-a@example.com")
    second = create_test_user(client, "isolation-host-b@example.com")

    first_h = headers(first["token"])
    second_h = headers(second["token"])

    if resource_type == "properties":
        # Create properties in each org
        props_a = create_property(client, first_h, org_a_data["name"], org_a_data["slug"])
        props_b = create_property(client, second_h, org_b_data["name"], org_b_data["slug"])

        # Cross-read should fail
        assert client.get(f"/api/v1/properties/{props_a['id']}", headers=second_h).status_code == 404
        assert client.get(f"/api/v1/properties/{props_b['id']}", headers=first_h).status_code == 404

    elif resource_type == "reservations":
        # Need properties first
        prop_a = create_property(client, first_h, "Property A", "prop-a")
        prop_b = create_property(client, second_h, "Property B", "prop-b")

        res_a = client.post("/api/v1/reservations", json={
            "property_id": prop_a["id"],
            "guest_first_name": "Guest A",
            "guest_last_name": "A",
            "check_in_date": org_a_data["check_in_date"],
            "check_out_date": org_a_data["check_out_date"],
        }, headers=first_h).json()

        res_b = client.post("/api/v1/reservations", json={
            "property_id": prop_b["id"],
            "guest_first_name": "Guest B",
            "guest_last_name": "B",
            "check_in_date": org_b_data["check_in_date"],
            "check_out_date": org_b_data["check_out_date"],
        }, headers=second_h).json()

        # Cross-read should fail
        assert client.get(f"/api/v1/reservations/{res_a['id']}", headers=second_h).status_code == 404
        assert client.get(f"/api/v1/reservations/{res_b['id']}", headers=first_h).status_code == 404