from datetime import datetime

import pytest
from sqlalchemy import select

from backend.tests.test_auth import auth_env, headers, signup
from backend.app.api.v1 import account, documents, subscription, uploads
from backend.app.core.config import settings
from backend.app.models.models import HostNotification, SubscriptionPayment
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


@pytest.mark.parametrize("kind", ["pdf", "docx"])
def test_shared_download_survives_loss_of_local_disk_and_reads_storage_once(
    documents_env, monkeypatch, tmp_path, kind
):
    from types import SimpleNamespace
    from unittest.mock import Mock
    import httpx
    from backend.app.services import storage_service

    monkeypatch.setattr(settings, "SUPABASE_URL", "https://storage.example.test")
    monkeypatch.setattr(settings, "SUPABASE_SERVICE_ROLE_KEY", "fixture")
    body = b"sample file content"
    key = f"test_reference.{kind}"
    write = Mock(return_value=httpx.Response(
        200, request=httpx.Request("POST", "https://storage.example.test")
    ))
    monkeypatch.setattr(storage_service.httpx, "post", write)
    path = store_document(body, key, "application/octet-stream")
    assert path == f"supabase://documents/{key}"
    write.assert_called_once()
    assert not (settings.DOCUMENTS_DIR / key).exists()

    monkeypatch.setattr(settings, "DOCUMENTS_DIR", tmp_path / "after-restart")
    read = Mock(return_value=httpx.Response(200, content=body))
    monkeypatch.setattr(storage_service.httpx, "get", read)
    db = Mock()
    db.execute.return_value.scalar_one_or_none.return_value = SimpleNamespace(
        file_path=path, file_format=kind, file_name=key,
        token_expires_at=datetime(2099, 1, 1), is_revoked=False,
    )
    response = documents.public_secure_download("fixture", db)
    assert response.body == body
    assert response.headers["cache-control"] == "private, no-store"
    read.assert_called_once()
    assert read.call_args.args[0].endswith(f"/documents/{key}")
    # A migrated local reference must still find its durable copy.
    assert read_document(f"/opt/render/old/{key}") == body


@pytest.mark.parametrize("status", [404, 503])
def test_document_outage_and_missing_file_have_different_responses(
    documents_env, monkeypatch, status
):
    from unittest.mock import Mock
    from fastapi import HTTPException
    import httpx
    from backend.app.services import storage_service

    monkeypatch.setattr(settings, "SUPABASE_URL", "https://storage.example.test")
    monkeypatch.setattr(settings, "SUPABASE_SERVICE_ROLE_KEY", "fixture")
    read = Mock(return_value=httpx.Response(
        status, request=httpx.Request("GET", "https://storage.example.test")
    ))
    monkeypatch.setattr(storage_service.httpx, "get", read)
    db = Mock()
    db.execute.return_value.scalar_one_or_none.return_value.file_path = "supabase://documents/archive.pdf"
    with pytest.raises(HTTPException) as error:
        documents.authorized_download("fixture", db, "sample")
    assert error.value.status_code == status
    assert ("retry" if status == 503 else "Export a new copy") in error.value.detail
    read.assert_called_once()
