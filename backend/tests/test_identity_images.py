"""Isolated identity image lifecycle, including failed writes and plan changes."""
from io import BytesIO
from pathlib import Path

import pytest
from PIL import Image
from sqlalchemy import select

from backend.app.api.v1 import account, organization, templates
from backend.app.core.config import settings
from backend.app.models.models import Organization, StorageAsset, Subscription
from backend.tests.test_auth import auth_env, headers, signup

AVATAR = "/api/v1/auth/avatar"
LOGO = "/api/v1/organization/logo"


@pytest.fixture
def workspace(auth_env, monkeypatch, tmp_path):
    client, factory, _ = auth_env
    for module in (account, organization, templates):
        client.app.include_router(module.router, prefix="/api/v1")
    monkeypatch.setattr(settings, "SUPABASE_URL", "")
    monkeypatch.setattr(settings, "SUPABASE_SERVICE_ROLE_KEY", "")
    monkeypatch.setattr(settings, "UPLOADS_DIR", tmp_path / "images")
    client.headers.update(headers(signup(client).json()["token"]))
    with factory.begin() as db:
        sub = db.scalars(select(Subscription)).one()
        sub.plan, sub.status = "premium", "active"
    return client, factory


def upload(client, path, color="purple"):
    stream = BytesIO()
    Image.new("RGB", (18, 6), color).save(stream, format="PNG")
    return client.post(path, files={"file": ("brand.png", stream.getvalue(), "image/png")})


@pytest.mark.parametrize("path,field,profile", [
    (AVATAR, "avatar_url", "/api/v1/auth/me"),
    (LOGO, "logo_url", "/api/v1/organization"),
])
def test_replace_reload_and_remove(workspace, path, field, profile):
    client, factory = workspace
    first = upload(client, path).json()[field]
    second = upload(client, path, "blue").json()[field]
    assert first != second
    assert client.get(profile).json()[field] == second
    assert [file.name for file in settings.UPLOADS_DIR.iterdir()] == [Path(second).name]
    assert client.delete(path).is_success
    assert client.get(profile).json()[field] is None
    assert not list(settings.UPLOADS_DIR.iterdir())
    with factory() as db:
        assert db.scalar(select(StorageAsset)) is None


@pytest.mark.parametrize("path", [AVATAR, LOGO])
@pytest.mark.parametrize("remove", [True, False])
def test_failed_commit_preserves_original(workspace, monkeypatch, path, remove):
    client, factory = workspace
    assert upload(client, path).is_success
    original = next(settings.UPLOADS_DIR.iterdir())
    before = original.read_bytes()

    def reject_commit(session):
        raise RuntimeError("simulated write failure")

    with monkeypatch.context() as mp:
        mp.setattr(factory.class_, "commit", reject_commit)
        with pytest.raises(RuntimeError, match="simulated write failure"):
            if remove:
                client.delete(path)
            else:
                upload(client, path, "blue")
    assert list(settings.UPLOADS_DIR.iterdir()) == [original]
    assert original.read_bytes() == before
    with factory() as db:
        assert db.scalars(select(StorageAsset)).one().key == original.name


def test_removing_logo_cannot_erase_a_profile_photo(workspace):
    client, factory = workspace
    avatar = upload(client, AVATAR).json()["avatar_url"]
    with factory.begin() as db:
        db.scalars(select(Organization)).one().logo_url = avatar
    assert client.delete(LOGO).is_success
    assert (settings.UPLOADS_DIR / Path(avatar).name).is_file()


def test_template_logo_uses_the_same_plan_and_storage_rules(workspace):
    client, factory = workspace
    template_id = client.get("/api/v1/templates").json()[0]["id"]
    path = f"/api/v1/templates/{template_id}/logo"
    logo = upload(client, path).json()["logo_url"]
    assert client.get("/api/v1/organization").json()["logo_url"] == logo
    with factory.begin() as db:
        assert db.scalars(select(StorageAsset)).one().asset_kind == "org_logo"
        db.scalars(select(Subscription)).one().plan = "starter"
    for endpoint in (LOGO, path):
        assert upload(client, endpoint).status_code == 403
    assert client.get("/api/v1/organization").json()["logo_url"] == logo
    assert client.delete(LOGO).is_success
    assert client.get("/api/v1/templates").json()[0]["logo_url"] is None


def test_failed_logo_storage_read_does_not_generate_misbranded_document(workspace, monkeypatch):
    from fastapi import HTTPException
    from backend.app.services import storage_service
    from backend.app.services.document_generator import get_logo_path

    def offline(key):
        raise HTTPException(503, "Storage unavailable")

    client, factory = workspace
    with factory.begin() as db:
        db.scalars(select(Organization)).one().logo_url = "/api/v1/media/test.png"
    monkeypatch.setattr(storage_service, "read_image", offline)
    for kind in ("invoice", "receipt"):
        response = client.post("/api/v1/templates/preview", params={"kind": kind}, json={})
        assert response.status_code == 503
        assert "logo" in response.json()["detail"].lower()

    monkeypatch.setattr(settings, "STATIC_DIR", settings.UPLOADS_DIR)
    settings.STATIC_DIR.mkdir(exist_ok=True, parents=True)
    (settings.STATIC_DIR / "logo.png").write_bytes(b"default")
    assert get_logo_path()
    assert get_logo_path("/uploads/missing-logo.png") is None


def test_replacement_counts_only_net_storage_and_rejects_invalid_images(workspace, monkeypatch):
    from backend.app.services import subscription_service

    client, factory = workspace
    first = upload(client, LOGO).json()["logo_url"]
    config = subscription_service.get_plan_config

    def capacity(db, plan):
        return {**config(db, plan), "storage_limit_mb": 1}

    monkeypatch.setattr(subscription_service, "get_plan_config", capacity)
    with factory.begin() as db:
        asset = db.scalars(select(StorageAsset)).one()
        db.add(StorageAsset(
            key="other", organization_id=asset.organization_id,
            asset_kind="property_image", size_bytes=1024 * 1024 - asset.size_bytes,
        ))
    second = upload(client, LOGO).json()["logo_url"]
    assert first != second
    response = client.post(LOGO, files={"file": ("logo.png", b"bad", "image/png")})
    assert response.status_code == 400
    assert client.get("/api/v1/organization").json()["logo_url"] == second
    assert (settings.UPLOADS_DIR / Path(second).name).is_file()
    assert upload(client, AVATAR).status_code == 403
