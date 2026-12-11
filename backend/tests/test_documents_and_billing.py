from datetime import datetime, timedelta

import pytest
from sqlalchemy import select

from backend.tests.test_auth import auth_env, headers, signup
from backend.app.api.v1 import account, documents, subscription, uploads
from backend.app.core.config import settings
from backend.app.models.models import HostNotification, Subscription, SubscriptionPayment
from backend.app.services.storage_service import read_document, store_document


@pytest.fixture
def documents_env(auth_env, monkeypatch, tmp_path):
    client, factory, smtp = auth_env
    for module in (account, documents, subscription, uploads):
        client.app.include_router(module.router, prefix="/api/v1")
    monkeypatch.setattr(settings, "RATE_LIMIT_ENABLED", False)
    monkeypatch.setattr(settings, "SUPABASE_URL", "")
    monkeypatch.setattr(settings, "SUPABASE_SERVICE_ROLE_KEY", "")
    monkeypatch.setattr(settings, "DOCUMENTS_DIR", tmp_path / "documents")
    return client, factory


def _payment(factory, org_id, *, status="successful"):
    with factory() as db:
        payment = SubscriptionPayment(
            organization_id=org_id,
            plan="pro",
            billing_period="monthly",
            amount=1500,
            currency="KES",
            phone_number="254712345678",
            mpesa_receipt_number=f"TEST{datetime.utcnow():%H%M%S%f}"[:20],
            transaction_date=datetime.utcnow(),
            status=status,
            callback_status="processed" if status == "successful" else "pending",
            subscription_activated=status == "successful",
            activation_status="activated" if status == "successful" else "pending",
        )
        db.add(payment)
        db.commit()
        db.refresh(payment)
        return payment.id


def test_trial_start_creates_notification(documents_env):
    client, factory = documents_env
    signup(client)
    with factory() as db:
        notification = db.scalar(
            select(HostNotification).where(HostNotification.kind == "trial_started")
        )
        assert notification is not None
        assert "7-day Pro trial" in notification.title


def test_paid_subscription_renewal_notifies_once_per_period(documents_env):
    client, factory = documents_env
    account = signup(client).json()
    with factory() as db:
        plan = db.get(Subscription, account["organization_id"])
        plan.status = "active"
        plan.plan = "pro"
        plan.current_period_end = datetime.utcnow() + timedelta(days=3)
        db.commit()

    for _ in range(2):
        response = client.get("/api/v1/subscription", headers=headers(account["token"]))
        assert response.status_code == 200
    with factory() as db:
        reminder = db.scalars(select(HostNotification).where(
            HostNotification.kind == "subscription_renewal_reminder"
        )).one()
        assert reminder.entity_type == "subscription"
        assert reminder.organization_id == account["organization_id"]


def test_subscription_receipt_downloads_only_for_own_successful_payment(documents_env):
    client, factory = documents_env
    created = signup(client).json()
    org_id = created["organization_id"]
    payment_id = _payment(factory, org_id)

    response = client.get(
        f"/api/v1/subscription/payments/{payment_id}/receipt",
        headers=headers(created["token"]),
    )
    assert response.status_code == 200
    assert response.headers["content-type"] == "application/pdf"
    assert response.content.startswith(b"%PDF")
    assert "ginata-receipt-" in response.headers["content-disposition"]

    pending_id = _payment(factory, org_id, status="pending")
    pending = client.get(
        f"/api/v1/subscription/payments/{pending_id}/receipt",
        headers=headers(created["token"]),
    )
    assert pending.status_code == 409

    other = signup(client, email="receipt-other@example.com").json()
    forbidden = client.get(
        f"/api/v1/subscription/payments/{payment_id}/receipt",
        headers=headers(other["token"]),
    )
    assert forbidden.status_code == 404


def test_document_storage_round_trip_and_key_validation(documents_env, tmp_path):
    client, _ = documents_env
    key = "org-test_0123456789abcdef0123456789abcdef.pdf"
    payload = b"%PDF-1.4 test document"
    stored_ref = store_document(payload, key, "application/pdf")

    assert stored_ref.endswith(key)
    assert read_document(stored_ref) == payload
    assert read_document(str(settings.DOCUMENTS_DIR / key)) == payload
    assert read_document("..\\outside.pdf") is None
    assert read_document("") is None

    with pytest.raises(Exception):
        store_document(b"data", "../../evil.pdf", "application/pdf")
