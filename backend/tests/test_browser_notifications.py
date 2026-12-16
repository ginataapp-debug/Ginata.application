import base64
import os
from datetime import timedelta
from types import SimpleNamespace

import http_ece
import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec
from sqlalchemy import select

from backend.app.models.models import HostSession, HostNotification, HostUser
from backend.app.services import web_push as push
from backend.tests.test_auth import auth_env, headers, signup

URL = "/api/v1/notifications/browser"


def enc(data):
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


@pytest.fixture()
def devices(auth_env, monkeypatch):
    c, factory, _ = auth_env
    c.app.include_router(push.router, prefix="/api/v1")
    owner = headers(signup(c).json()["token"])
    private = ec.generate_private_key(ec.SECP256R1())
    auth = os.urandom(16)
    data = {"endpoint": "https://fcm.googleapis.com/fcm/send/device-1", "auth": enc(auth),
            "p256dh": enc(private.public_key().public_bytes(
                serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint))}
    sent = []

    def gateway(endpoint, **options):
        assert endpoint == data["endpoint"] and not options["allow_redirects"]
        assert options["headers"]["Authorization"].startswith("vapid ")
        sent.append(http_ece.decrypt(options["data"], private_key=private, auth_secret=auth, version="aes128gcm"))
        return SimpleNamespace(status_code=201)

    monkeypatch.setattr(push.requests, "post", gateway)
    yield c, factory, owner, data, sent


def enroll(c, owner, data):
    assert c.post(URL, headers=owner, json=data).status_code == 200
    config = c.get(URL, headers=owner).json()
    assert len(config["key"]) == 87
    device_id, = config["registered"]
    return {"id": device_id}


def event(factory):
    with factory.begin() as db:
        host = db.scalars(select(HostUser)).first()
        db.add(HostNotification(organization_id=host.organization_id, title="Private booking", kind="booking"))


def test_encryption_and_session_privacy(devices):
    c, factory, owner, data, sent = devices
    assert c.get(URL).status_code == 401
    device = enroll(c, owner, data)
    with factory() as db:
        assert data["endpoint"] not in db.get(push.WebPushDevice, device["id"]).subscription
    assert push.deliver_pending(factory) == 0
    outsider = headers(signup(c, email="outside@example.com").json()["token"])
    assert c.post(URL + "/test", json=device, headers=outsider).status_code == 404
    assert c.post(URL + "/test", json=device, headers=owner).status_code == 200
    assert c.post(URL + "/test", json=device, headers=owner).status_code == 429
    assert sent == [b'{"test":true}']
    assert c.post(URL + "/disable", json=device, headers=outsider).status_code == 200
    event(factory)
    event(factory)
    assert push.deliver_pending(factory) == 1
    assert push.deliver_pending(factory) == 0
    assert sent[-1] == b'{"inbox":true}'
    assert c.post("/api/v1/auth/logout", headers=owner).status_code == 200
    with factory() as db:
        assert db.get(push.WebPushDevice, device["id"]) is None


def test_retries_revocation_and_suspension(devices, monkeypatch):
    c, factory, owner, data, sent = devices
    device = enroll(c, owner, data)
    event(factory)
    with factory.begin() as db:
        db.scalars(select(HostUser)).one().is_active = False
    assert push.deliver_pending(factory) == 0
    with factory.begin() as db:
        db.scalars(select(HostUser)).one().is_active = True
    monkeypatch.setattr(push, "send_device", lambda *_: 503)
    assert push.deliver_pending(factory) == 1
    assert push.deliver_pending(factory) == 0
    with factory.begin() as db:
        row = db.get(push.WebPushDevice, device["id"])
        assert row.failures == 1
        row.retry_at = push.now() - timedelta(seconds=1)
    monkeypatch.setattr(push, "send_device", lambda *_: 410)
    assert push.deliver_pending(factory) == 1
    assert c.get(URL, headers=owner).json()["registered"] == []


def test_disable_and_invalid_subscriptions(devices):
    c, factory, owner, data, sent = devices
    for endpoint in ["https://example.com/push", "http://fcm.googleapis.com/", "https://unknown.example/abc"]:
        assert c.post(URL, json={**data, "endpoint": endpoint}, headers=owner).status_code == 422
    assert c.post(URL, json={**data, "p256dh": "a"*87}, headers=owner).status_code == 422
    device = enroll(c, owner, data)
    assert c.post(URL + "/disable", json=device, headers=owner).status_code == 200
    event(factory)
    assert push.deliver_pending(factory) == 0
    assert not sent


def test_inbox_wakes_worker_only_on_commit(devices, monkeypatch):
    from unittest.mock import Mock
    _, factory, _, _, _ = devices
    loop, signal = Mock(), Mock()
    loop.is_closed.return_value = False
    monkeypatch.setattr(push, "_wake", (loop, signal))
    with factory() as db:
        engine = db.get_bind()
        workspace = db.scalars(select(HostUser.organization_id)).one()
    with push.SessionLocal(bind=engine) as db:
        for commit in [False, True]:
            db.add(HostNotification(organization_id=workspace, title="Private", kind="booking"))
            db.flush()
            loop.call_soon_threadsafe.assert_not_called()
            if commit:
                db.commit()
            else:
                db.rollback()
                db.commit()
                loop.call_soon_threadsafe.assert_not_called()
        loop.call_soon_threadsafe.assert_called_once_with(signal.set)
