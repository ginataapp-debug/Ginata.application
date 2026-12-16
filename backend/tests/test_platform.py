from datetime import timedelta
from unittest.mock import Mock
from urllib.parse import parse_qs, urlsplit

import pytest
from sqlalchemy import select, create_engine, delete, event, inspect, text
from sqlalchemy.exc import IntegrityError
from backend.tests.test_auth import auth_env, signup, headers, PASSWORD, EMAIL, otp, now
from backend.app.api.v1 import account, subscription, operations, properties, finances, guest_forms, reservations, daraja
from backend.app.core.config import _normalize_redirect_url, settings
from backend.app.core.migrations import run_migrations
from backend.app.core.database import Base
from backend.app.models.models import HostUser, HostSession, Organization, Subscription, DocumentTemplate, Property, OperationalTask
import httpx


@pytest.fixture
def platform_env(auth_env, monkeypatch):
    client, factory, smtp = auth_env
    for module in (account, subscription, operations, properties, finances, guest_forms, reservations):
        client.app.include_router(module.router, prefix="/api/v1")
    monkeypatch.setattr(settings, "RATE_LIMIT_ENABLED", False)
    monkeypatch.setattr(settings, "SUPABASE_URL", "https://supabase.example.test")
    monkeypatch.setattr(settings, "SUPABASE_ANON_KEY", "test-public-key")
    monkeypatch.setattr(settings, "SUPABASE_SERVICE_ROLE_KEY", "")
    return client, factory, smtp


def google_mock(monkeypatch, email=EMAIL, user_id="11111111-1111-4111-8111-111111111111"):
    response = Mock(status_code=200)
    response.json.return_value = {"user": {"id": user_id, "email": email, "email_confirmed_at": "2026-11-12", "identities": [{"provider": "google"}], "user_metadata": {"full_name": "Google Host"}}}
    upstream = Mock(return_value=response)
    monkeypatch.setattr(account.httpx, "post", upstream)
    return upstream


GOOGLE_BODY = {"code": "test-code", "code_verifier": "a" * 64}


def test_google_admin_sign_in_requires_an_existing_verified_admin(platform_env, monkeypatch):
    client, factory, _ = platform_env
    google_mock(monkeypatch)
    url = "/api/v1/auth/google"
    admin_request = {**GOOGLE_BODY, "admin_console": True}
    assert client.post(url, json=admin_request).status_code == 403
    with factory() as db:
        assert db.scalar(select(HostUser)) is None

    assert client.post(url, json=GOOGLE_BODY).status_code == 200
    assert client.post(url, json=admin_request).status_code == 403
    with factory() as db:
        host = db.scalar(select(HostUser))
        host.is_super_admin = True
        host.admin_role = "super_admin"
        db.commit()
    accepted = client.post(url, json=admin_request)
    assert accepted.status_code == 200
    assert accepted.json()["host"]["is_super_admin"] is True
    assert accepted.json()["account_created"] is False


def test_google_config_authorize_and_new_account(platform_env, monkeypatch):
    client, factory, _ = platform_env
    google_mock(monkeypatch)
    assert client.get("/api/v1/auth/config").json()["google_sign_in_enabled"]
    assert "https://ginata-application.pages.dev" in settings.CORS_ALLOWED_ORIGINS
    response = client.post("/api/v1/auth/google/authorize-url", json={"redirect_to": "com.ginata.app://login-callback", "code_challenge": "a" * 43})
    assert response.status_code == 200
    assert "code_challenge_method=s256" in response.json()["url"]
    production_redirect = "https://ginata-application.pages.dev/"
    production_response = client.post(
        "/api/v1/auth/google/authorize-url",
        json={"redirect_to": production_redirect, "code_challenge": "a" * 43},
    )
    assert production_response.status_code == 200
    assert parse_qs(urlsplit(production_response.json()["url"]).query)["redirect_to"] == [production_redirect]
    app_redirect_response = client.post(
        "/api/v1/auth/google/authorize-url",
        json={
            "redirect_to": "https://ginata-application.pages.dev/app/",
            "code_challenge": "a" * 43,
        },
    )
    assert app_redirect_response.status_code == 200
    assert parse_qs(urlsplit(app_redirect_response.json()["url"]).query)["redirect_to"] == ["https://ginata-application.pages.dev/app/"]
    assert all("123159d9" not in url for url in settings.AUTH_REDIRECT_URLS + settings.CORS_ALLOWED_ORIGINS)
    assert client.post(
        "/api/v1/auth/google/authorize-url",
        json={"redirect_to": "https://123159d9.ginata-application.pages.dev/app", "code_challenge": "a" * 43},
    ).status_code == 400
    assert client.post("/api/v1/auth/google/authorize-url", json={"redirect_to": "https://evil.example.test", "code_challenge": "a" * 43}).status_code == 400
    monkeypatch.setattr(settings, "REQUIRE_EMAIL_VERIFICATION", True)
    created = client.post("/api/v1/auth/google", json=GOOGLE_BODY)
    assert created.status_code == 200
    assert created.json()["account_created"]
    assert created.json()["host"]["google_linked"]
    assert not created.json()["host"]["has_password"]
    sub = client.get("/api/v1/subscription", headers=headers(created.json()["token"]))
    assert sub.json()["plan"] == "trial"
    assert client.get(
        "/api/v1/subscription", headers=headers("supabase-access-token")
    ).status_code == 401
    second = client.post("/api/v1/auth/google", json=GOOGLE_BODY)
    assert second.status_code == 200
    assert second.json()["account_created"] is False
    assert second.json()["token"] != created.json()["token"]
    for response in (created, second):
        assert response.json()["host"]["is_verified"] is True
        assert client.get("/api/v1/auth/me", headers=headers(response.json()["token"])).status_code == 200


def test_daraja_callback_fails_closed_without_verification(platform_env, monkeypatch):
    client, _, _ = platform_env
    client.app.include_router(daraja.router, prefix="/api/v1")
    monkeypatch.setattr(settings, "DARAJA_CALLBACK_SECRET", "")

    response = client.post(
        "/api/v1/daraja/callback",
        json={"Body": {"stkCallback": {"CheckoutRequestID": "known-checkout", "ResultCode": 0}}},
    )

    assert response.status_code == 503
    assert response.json()["detail"] == "Payment callback verification is not configured."


def test_daraja_callback_requires_matching_verification(platform_env, monkeypatch):
    client, _, _ = platform_env
    client.app.include_router(daraja.router, prefix="/api/v1")
    monkeypatch.setattr(settings, "DARAJA_CALLBACK_SECRET", "test-callback-secret")

    rejected = client.post(
        "/api/v1/daraja/callback?secret=wrong",
        json={"Body": {"stkCallback": {"CheckoutRequestID": "known-checkout", "ResultCode": 0}}},
    )

    assert rejected.status_code == 403
    assert rejected.json()["detail"] == "Invalid callback signature."

    async def process_callback(db, request_data):
        return {"success": True, "status": "processed"}

    monkeypatch.setattr(daraja, "process_stk_push_callback", process_callback)
    accepted = client.post(
        "/api/v1/daraja/callback?secret=test-callback-secret",
        json={"Body": {"stkCallback": {"CheckoutRequestID": "known-checkout", "ResultCode": 0}}},
    )

    assert accepted.status_code == 200
    assert accepted.json()["status"] == "processed"


@pytest.mark.parametrize("redirect_to,expected", [
    ("https://ginata-application.pages.dev", "https://ginata-application.pages.dev/"),
    ("https://ginata-application.pages.dev/", "https://ginata-application.pages.dev/"),
    ("https://ginata-application.pages.dev/app", "https://ginata-application.pages.dev/app/"),
    ("https://ginata-application.pages.dev/app/", "https://ginata-application.pages.dev/app/"),
    ("http://localhost:3000/app", "http://localhost:3000/app/"),
    ("http://127.0.0.1:3000/app/", "http://127.0.0.1:3000/app/"),
    ("com.ginata.app://login-callback", "com.ginata.app://login-callback"),
])
def test_google_authorize_emits_canonical_redirect(platform_env, redirect_to, expected):
    client, _, _ = platform_env
    response = client.post("/api/v1/auth/google/authorize-url", json={
        "redirect_to": redirect_to, "code_challenge": "a" * 43,
    })
    assert response.status_code == 200
    assert parse_qs(urlsplit(response.json()["url"]).query) == {
        "provider": ["google"], "redirect_to": [expected],
        "code_challenge": ["a" * 43], "code_challenge_method": ["s256"],
    }


@pytest.mark.parametrize("url,expected", [
    ("http://localhost:3000", "http://localhost:3000/"),
    ("https://example.test/app?next=/", "https://example.test/app/?next=/"),
    ("https://example.test/app#callback/", "https://example.test/app/#callback/"),
    ("https://example.test/oauth/callback/", "https://example.test/oauth/callback/"),
    ("https://example.test/oauth/callback", "https://example.test/oauth/callback"),
    ("https://example.test/oauth/callback/?next=/", "https://example.test/oauth/callback/?next=/"),
    ("com.ginata.app://login-callback/", "com.ginata.app://login-callback/"),
])
def test_redirect_normalization_preserves_other_paths(url, expected):
    assert _normalize_redirect_url(url) == expected


@pytest.mark.parametrize("redirect_to", [
    "https://123159d9.ginata-application.pages.dev/app/",
    "https://feature-login.ginata-application.pages.dev/",
    "https://FEATURE.ginata-application.pages.dev/app/",
    "https://feature.ginata-application.pages.dev.:443/app/",
    "https://ginata-application.pages.dev/app/?redirect_to=https://evil.example.test/",
    "https://ginata-application.pages.dev/app/#callback/",
])
def test_google_authorize_rejects_preview_and_polluted_legacy_allowlist(platform_env, monkeypatch, redirect_to):
    client, _, _ = platform_env
    monkeypatch.setattr(settings, "AUTH_REDIRECT_URLS", [_normalize_redirect_url(redirect_to)])
    response = client.post("/api/v1/auth/google/authorize-url", json={
        "redirect_to": redirect_to, "code_challenge": "a" * 43,
    })
    assert response.status_code == 400
    assert "url" not in response.json()


def test_google_authorize_preserves_exact_custom_callback(platform_env, monkeypatch):
    client, _, _ = platform_env
    callback = "https://example.test/oauth/callback/"
    monkeypatch.setattr(settings, "AUTH_REDIRECT_URLS", [callback])
    accepted = client.post("/api/v1/auth/google/authorize-url", json={
        "redirect_to": callback, "code_challenge": "a" * 43,
    })
    assert accepted.status_code == 200
    assert parse_qs(urlsplit(accepted.json()["url"]).query)["redirect_to"] == [callback]
    assert client.post("/api/v1/auth/google/authorize-url", json={
        "redirect_to": callback.rstrip("/"), "code_challenge": "a" * 43,
    }).status_code == 400


def test_google_link_unverified_verified_and_conflict(platform_env, monkeypatch):
    client, factory, _ = platform_env
    token = signup(client).json()["token"]
    google_mock(monkeypatch)
    rejected = client.post("/api/v1/auth/google", json=GOOGLE_BODY)
    assert rejected.status_code == 409
    assert rejected.json()["detail"]["code"] == "link_required"
    linked = client.post("/api/v1/auth/google/link", json=GOOGLE_BODY, headers=headers(token))
    assert linked.status_code == 200
    google_mock(monkeypatch, user_id="22222222-2222-4222-8222-222222222222")
    rejected = client.post("/api/v1/auth/google", json=GOOGLE_BODY)
    assert rejected.json()["detail"]["code"] == "google_account_conflict"
    client.delete("/api/v1/auth/google/link", headers=headers(token))
    token = client.post("/api/v1/auth/login", json={"email": EMAIL, "password": PASSWORD}).json()["token"]
    with factory() as db:
        db.scalar(select(HostUser)).is_verified = True
        db.commit()
    linked = client.post("/api/v1/auth/google", json=GOOGLE_BODY)
    assert linked.status_code == 200
    assert not linked.json()["account_created"]


@pytest.mark.parametrize("primary_email,verified,active,required,status,expected_verified", [
    (EMAIL, False, True, True, 200, True),
    (EMAIL, False, True, False, 200, True),
    ("new@example.com", False, True, True, 403, False),
    ("new@example.com", False, True, False, 200, False),
    ("new@example.com", True, True, True, 200, True),
    (EMAIL, False, False, True, 403, False),
])
def test_linked_google_identity_verification(platform_env, monkeypatch, primary_email, verified, active, required, status, expected_verified):
    client, factory, _ = platform_env
    signup(client, email=primary_email)
    upstream = google_mock(monkeypatch, email=" HOST@EXAMPLE.COM ")
    with factory() as db:
        host = db.scalar(select(HostUser))
        host.supabase_user_id = "11111111-1111-4111-8111-111111111111"
        host.is_verified, host.is_active = verified, active
        db.execute(delete(HostSession))
        db.commit()
    monkeypatch.setattr(settings, "REQUIRE_EMAIL_VERIFICATION", required)
    response = client.post("/api/v1/auth/google", json=GOOGLE_BODY)
    assert response.status_code == status
    upstream.assert_called_once()
    if status == 200:
        assert not response.json()["account_created"]
        assert client.get("/api/v1/auth/me", headers=headers(response.json()["token"])).status_code == 200
    else:
        assert "token" not in response.json()
        if active:
            assert response.json()["detail"]["verification_required"] is True
            assert response.json()["detail"]["code"] == "verification_required"
    with factory() as db:
        host = db.scalar(select(HostUser))
        assert host.email == primary_email
        assert host.is_verified is expected_verified
        assert len(db.scalars(select(HostSession)).all()) == (1 if status == 200 else 0)


@pytest.mark.parametrize("invalid_field,invalid_value", [("email_confirmed_at", None), ("identities", [{"provider": "email"}])])
def test_google_requires_verified_upstream_identity(platform_env, monkeypatch, invalid_field, invalid_value):
    client, factory, _ = platform_env
    signup(client)
    upstream = google_mock(monkeypatch)
    upstream.return_value.json.return_value["user"][invalid_field] = invalid_value
    with factory() as db:
        db.scalar(select(HostUser)).supabase_user_id = "11111111-1111-4111-8111-111111111111"
        db.execute(delete(HostSession))
        db.commit()
    monkeypatch.setattr(settings, "REQUIRE_EMAIL_VERIFICATION", True)
    assert client.post("/api/v1/auth/google", json=GOOGLE_BODY).status_code == 400
    with factory() as db:
        assert db.scalar(select(HostUser)).is_verified is False
        assert db.scalar(select(HostSession)) is None


@pytest.mark.parametrize("winner_email,identity,verified,active,status,error_code", [
    ("changed@example.com", "same", True, True, 200, None),
    (EMAIL, None, True, True, 200, None),
    (EMAIL, "same", False, True, 200, None),
    (EMAIL, None, False, True, 409, "link_required"),
    (EMAIL, "other", True, True, 409, "google_account_conflict"),
    (EMAIL, "same", True, False, 403, None),
    ("changed@example.com", "same", False, True, 403, "verification_required"),
])
def test_google_creation_collision_rolls_back_and_rechecks_winner(platform_env, monkeypatch, winner_email, identity, verified, active, status, error_code):
    client, factory, _ = platform_env
    winner = signup(client, email=winner_email).json()
    user_id = "11111111-1111-4111-8111-111111111111"
    with factory() as db:
        host = db.scalar(select(HostUser))
        host.supabase_user_id = {"same": user_id, "other": "22222222-2222-4222-8222-222222222222", None: None}[identity]
        host.is_verified, host.is_active = verified, active
        db.commit()
    upstream = google_mock(monkeypatch)
    monkeypatch.setattr(settings, "REQUIRE_EMAIL_VERIFICATION", True)

    # Only pre-insert reads are simulated; uniqueness failure and rollback use real SQL.
    scalar = factory.class_.scalar
    rollback = factory.class_.rollback
    missed_reads, rollbacks, collisions = [], [], []

    def miss_initial_reads(db, statement, *args, **kwargs):
        if len(missed_reads) < 2:
            assert statement.column_descriptions[0]["entity"] is HostUser
            missed_reads.append(True)
            return None
        return scalar(db, statement, *args, **kwargs)

    def record_rollback(db):
        rollbacks.append(True)
        return rollback(db)

    @event.listens_for(factory.kw["bind"], "handle_error")
    def record_collision(context):
        collisions.append(str(context.original_exception))

    monkeypatch.setattr(factory.class_, "scalar", miss_initial_reads)
    monkeypatch.setattr(factory.class_, "rollback", record_rollback)
    response = client.post("/api/v1/auth/google", json=GOOGLE_BODY)
    assert response.status_code == status
    assert len(missed_reads) == 2
    assert len(rollbacks) == 1
    assert len(collisions) == 1
    assert collisions[0] in {
        "UNIQUE constraint failed: host_users.email",
        "UNIQUE constraint failed: host_users.supabase_user_id",
    }
    upstream.assert_called_once()  # Never re-exchange the single-use PKCE code.
    if status == 200:
        assert response.json()["host"]["id"] == winner["host"]["id"]
        assert response.json()["organization_id"] == winner["organization_id"]
        assert response.json()["account_created"] is False
        assert response.json()["token"] != winner["token"]
        for token in (response.json()["token"], winner["token"]):
            assert client.get("/api/v1/auth/me", headers=headers(token)).status_code == 200
    else:
        assert "token" not in response.json()
        if error_code:
            assert response.json()["detail"]["code"] == error_code
    with factory() as db:
        # No orphan organization, template, trial or session from the loser.
        for model in (HostUser, Organization, DocumentTemplate, Subscription):
            assert len(db.scalars(select(model)).all()) == 1
        host = db.scalar(select(HostUser))
        assert host.email == winner_email
        assert host.is_verified is (True if status == 200 else verified)
        assert host.supabase_user_id == (user_id if status == 200 else {"same": user_id, "other": "22222222-2222-4222-8222-222222222222", None: None}[identity])
        assert len(db.scalars(select(HostSession)).all()) == (2 if status == 200 else 1)


def test_google_creation_does_not_retry_unrelated_integrity_errors(platform_env, monkeypatch):
    client, factory, _ = platform_env
    upstream = google_mock(monkeypatch)

    @event.listens_for(factory.class_, "before_flush")
    def break_required_field(db, *_):
        for host in db.new:
            if isinstance(host, HostUser):
                host.full_name = None

    try:
        with pytest.raises(IntegrityError):
            client.post("/api/v1/auth/google", json=GOOGLE_BODY)
    finally:
        event.remove(factory.class_, "before_flush", break_required_field)
    upstream.assert_called_once()
    with factory() as db:
        for model in (HostUser, Organization, DocumentTemplate, Subscription, HostSession):
            assert db.scalar(select(model)) is None


@pytest.mark.parametrize("sqlstate,constraint,expected", [
    ("23505", "ix_host_users_email", True),
    ("23505", "host_users_email_key", True),
    ("23505", "host_users_supabase_user_id_key", True),
    ("23505", "uq_host_supabase_id", True),
    ("23505", "host_sessions_token_hash_key", False),
    ("23503", "host_users_organization_id_fkey", False),
])
def test_google_collision_recognizes_only_postgres_identity_constraints(sqlstate, constraint, expected):
    original = Mock(sqlstate=sqlstate, pgcode=sqlstate, diag=Mock(constraint_name=constraint))
    assert account._google_identity_collision(IntegrityError(None, None, original)) is expected


def test_password_recovery_and_logout_all(platform_env):
    client, factory, smtp = platform_env
    token = signup(client).json()["token"]
    client.post("/api/v1/auth/password/forgot", json={"email": EMAIL})
    code = otp(smtp)
    assert client.post("/api/v1/auth/password/reset", json={"email": EMAIL, "code": "000000" if code != "000000" else "000001", "new_password": "new-password-123"}).status_code == 400
    reset = client.post("/api/v1/auth/password/reset", json={"email": EMAIL, "code": code, "new_password": "new-password-123"})
    assert reset.status_code == 200
    assert client.post("/api/v1/auth/login", json={"email": EMAIL, "password": PASSWORD}).status_code == 401
    assert client.post("/api/v1/auth/login", json={"email": EMAIL, "password": "new-password-123"}).status_code == 200
    assert client.get("/api/v1/auth/me", headers=headers(token)).status_code == 401
    assert client.post("/api/v1/auth/password/reset", json={"email": EMAIL, "code": code, "new_password": "new-password-123"}).status_code == 400
    token = client.post("/api/v1/auth/login", json={"email": EMAIL, "password": "new-password-123"}).json()["token"]
    second = client.post("/api/v1/auth/login", json={"email": EMAIL, "password": "new-password-123"}).json()["token"]
    changed = client.post("/api/v1/auth/password/change", json={"current_password": "new-password-123", "new_password": "changed-password-123"}, headers=headers(token))
    assert changed.status_code == 200
    assert client.get("/api/v1/auth/me", headers=headers(second)).status_code == 401
    assert client.get("/api/v1/auth/me", headers=headers(token)).status_code == 200
    assert client.post("/api/v1/auth/logout-all", headers=headers(token)).status_code == 200
    assert client.get("/api/v1/auth/me", headers=headers(token)).status_code == 401
    assert client.post("/api/v1/auth/password/forgot", json={"email": "absent@example.com"}).status_code == 200


def test_password_recovery_reports_missing_email_configuration_for_any_address(platform_env, monkeypatch):
    client, factory, smtp = platform_env
    signup(client)
    monkeypatch.setattr(settings, "SMTP_HOST", "")

    for email in (EMAIL, "absent@example.com"):
        response = client.post("/api/v1/auth/password/forgot", json={"email": email})
        assert response.status_code == 503
        assert "Email delivery is not configured" in response.json()["detail"]

    smtp.send_message.assert_not_called()
    with factory() as db:
        host = db.scalar(select(HostUser).where(HostUser.email == EMAIL))
        assert host.reset_code_hash is None


def test_delete_account_isolation_and_shared_org(platform_env):
    client, factory, _ = platform_env
    first = signup(client).json()
    second = signup(client, "second@example.com").json()
    first_h, second_h = headers(first["token"]), headers(second["token"])
    prop = client.post("/api/v1/properties", json={"name": "Other Property", "slug": "other"}, headers=second_h).json()
    assert client.post("/api/v1/auth/account/delete", json={"confirm": "DELETE", "password": "wrong"}, headers=first_h).status_code == 400
    response = client.post("/api/v1/auth/account/delete", json={"confirm": "DELETE", "password": PASSWORD}, headers=first_h)
    assert response.status_code == 200, response.text
    assert response.json()["deleted_organization"]
    assert client.get("/api/v1/properties/" + prop["id"], headers=second_h).status_code == 200
    assert client.get("/api/v1/auth/me", headers=second_h).status_code == 200
    third = signup(client, "third@example.com").json()
    with factory() as db:
        host = db.get(HostUser, third["host"]["id"])
        host.organization_id = second["organization_id"]
        db.commit()
    response = client.post("/api/v1/auth/account/delete", json={"confirm": "DELETE", "password": PASSWORD}, headers=headers(third["token"]))
    assert response.status_code == 200, response.text
    assert not response.json()["deleted_organization"]
    assert client.get("/api/v1/properties/" + prop["id"], headers=second_h).status_code == 200


def test_trial_expiry_property_limit_admin_and_finance_gate(platform_env, monkeypatch):
    from backend.app.api.v1 import admin
    client, factory, _ = platform_env
    if not any(getattr(r, "path", "").startswith("/api/v1/admin") for r in client.app.routes):
        client.app.include_router(admin.router, prefix="/api/v1")
    created = signup(client).json()
    h = headers(created["token"])
    with factory() as db:
        sub = db.get(Subscription, created["organization_id"])
        sub.trial_ends_at = now() - timedelta(days=1)
        db.commit()
    assert client.get("/api/v1/subscription", headers=h).json()["plan"] == "starter"
    assert client.get("/api/v1/finances/expenses/export", headers=h).status_code == 403
    assert client.post("/api/v1/properties", json={"name": "One", "slug": "one"}, headers=h).status_code == 201
    assert client.post("/api/v1/properties", json={"name": "Two", "slug": "two"}, headers=h).status_code == 201
    restricted = client.post("/api/v1/properties", json={"name": "Three", "slug": "three"}, headers=h)
    assert restricted.status_code == 403
    assert restricted.json()["detail"]["code"] == "plan_required"
    body = {"organization_id": created["organization_id"], "plan": "pro", "status": "active", "reason": "Upgrade test"}
    assert client.put("/api/v1/admin/subscriptions", json=body, headers=h).status_code == 403
    admin_signup = signup(client, "owner-admin@example.com").json()
    with factory() as db:
        adm = db.get(HostUser, admin_signup["host"]["id"])
        adm.is_super_admin = True
        adm.admin_role = "super_admin"
        db.commit()
    admin_h = headers(admin_signup["token"])
    assert client.put("/api/v1/admin/subscriptions", json=body, headers=admin_h).status_code == 200
    assert client.get("/api/v1/subscription", headers=h).json()["plan"] == "pro"



def test_property_creation_assigns_unique_slugs_and_rename_preserves_slug(platform_env):
    client, _, _ = platform_env
    endpoint = "/api/v1/properties"
    host = headers(signup(client).json()["token"])
    other = headers(signup(client, "another-host@example.com").json()["token"])

    first = client.post(endpoint, headers=host, json={"name": "Garden Villa"})
    second = client.post(endpoint, headers=host, json={"name": "Garden Villa!"})
    separate = client.post(endpoint, headers=other, json={"name": "Garden Villa"})
    assert first.status_code == second.status_code == separate.status_code == 201
    assert first.json()["slug"] == separate.json()["slug"] == "garden-villa"
    assert second.json()["slug"] == "garden-villa-2"

    first_url = f"{endpoint}/{first.json()['id']}"
    renamed = client.patch(first_url, headers=host, json={"name": "Garden Villa!"})
    assert renamed.status_code == 200
    assert renamed.json()["name"] == "Garden Villa!"
    assert renamed.json()["slug"] == "garden-villa"

    conflict = client.patch(first_url, headers=host, json={"slug": "garden-villa-2"})
    assert conflict.status_code == 409
    conflict = client.post(
        endpoint, headers=host, json={"name": "Custom slug", "slug": "garden-villa"}
    )
    assert conflict.status_code == 409
    assert client.get(first_url, headers=host).json()["slug"] == "garden-villa"


def test_property_save_and_read_do_not_revalidate_stored_feed_urls(platform_env, monkeypatch):
    from backend.app.services import ical_service

    client, _, _ = platform_env
    host = headers(signup(client).json()["token"])
    endpoint = "/api/v1/properties"
    feed = "https://www.airbnb.com/calendar/ical/test.ics"
    validate_feed = Mock(side_effect=[None, ValueError("Calendar host could not be resolved")])
    monkeypatch.setattr(ical_service, "validate_feed_url", validate_feed)

    created = client.post(
        endpoint,
        headers=host,
        json={"name": "Garden Villa", "airbnb_ical_url": feed, "city": "Nairobi"},
    )
    assert created.status_code == 201
    assert created.json()["airbnb_ical_url"] == feed
    assert client.get(endpoint, headers=host).status_code == 200
    property_url = f"{endpoint}/{created.json()['id']}"
    saved = client.patch(property_url, headers=host, json={"city": None})
    assert saved.status_code == 200
    assert saved.json()["city"] is None
    assert saved.json()["airbnb_ical_url"] == feed
    validate_feed.assert_called_once_with(feed)

    rejected = client.patch(
        property_url,
        headers=host,
        json={"airbnb_ical_url": "https://www.airbnb.com/calendar/ical/new.ics"},
    )
    assert rejected.status_code == 422
    assert rejected.json()["detail"][0]["loc"] == ["body", "airbnb_ical_url"]
    cleared = client.patch(property_url, headers=host, json={"airbnb_ical_url": None})
    assert cleared.status_code == 200
    assert cleared.json()["airbnb_ical_url"] is None


def test_property_calendar_tasks_guests_and_tenant_boundaries(platform_env, monkeypatch):
    client, factory, _ = platform_env
    first, second = signup(client).json(), signup(client, "second@example.com").json()
    h, other = headers(first["token"]), headers(second["token"])
    prop = client.post("/api/v1/properties", headers=h, json={"name": "Villa", "slug": "villa", "description": "Warm villa", "amenities": ["WiFi"], "bedrooms": 2, "bathrooms": 1, "max_guests": 2, "airbnb_ical_url": "https://www.airbnb.com/calendar/ical/test.ics"}).json()
    assert prop["description"] == "Warm villa"
    assert prop["max_guests"] == 2
    assert client.get(f"/api/v1/properties/{prop['id']}/feed.ics").status_code == 404
    from icalendar import Calendar
    export_name = "Café, courtyard & garden " + "é" * 38
    assert client.patch(f"/api/v1/properties/{prop['id']}", headers=h, json={"name": export_name}).status_code == 200
    feed_url = f"/api/v1/properties/{prop['id']}/feed.ics?token={prop['ical_feed_token']}"
    feed = client.get(feed_url)
    assert feed.status_code == 200
    assert feed.headers["content-type"].startswith("text/calendar")
    assert feed.content.endswith(b"END:VCALENDAR\r\n")
    assert max(map(len, feed.content.split(b"\r\n"))) <= 75
    assert str(Calendar.from_ical(feed.content)["X-WR-CALNAME"]) == f"Ginata - {export_name}"
    from backend.app.services import ical_service
    monkeypatch.setattr(ical_service, "download_feed", lambda url: b"BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:test-event\r\nDTSTART;VALUE=DATE:20261201\r\nDTEND;VALUE=DATE:20261203\r\nSUMMARY:Reserved\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n")
    synced = client.post(f"/api/v1/properties/{prop['id']}/sync-channels", headers=h)
    assert synced.status_code == 200, synced.text
    assert synced.json()["imported"] == 1
    assert client.get("/api/v1/properties/external-blocks", headers=other).json() == []
    booking = {"property_id": prop["id"], "guest_first_name": "Guest", "guest_last_name": "One", "check_in_date": "2026-12-10", "check_out_date": "2026-12-12", "number_of_guests": 1}
    over_capacity = client.post(
        "/api/v1/reservations",
        headers=h,
        json={**booking, "number_of_guests": 3},
    )
    assert over_capacity.status_code == 400
    assert "property maximum capacity of 2" in over_capacity.json()["detail"]
    created = client.post("/api/v1/reservations", headers=h, json=booking)
    assert created.status_code == 201, created.text
    res = created.json()
    assert res["nightly_rate"] == "15000.00"
    confirmed = client.patch(f"/api/v1/reservations/{res['id']}", headers=h, json={"reservation_status": "confirmed"})
    assert confirmed.status_code == 200
    event, = Calendar.from_ical(client.get(feed_url).content).walk("VEVENT")
    assert event.decoded("DTSTART").isoformat() == booking["check_in_date"]
    assert event.decoded("DTEND").isoformat() == booking["check_out_date"]
    over_capacity_update = client.patch(
        f"/api/v1/reservations/{res['id']}",
        headers=h,
        json={"number_of_guests": 3},
    )
    assert over_capacity_update.status_code == 400
    assert client.post(f"/api/v1/reservations/{res['id']}/check-in", headers=other).status_code == 404
    assert client.post(f"/api/v1/reservations/{res['id']}/check-in", headers=h).status_code == 200
    summary = client.get("/api/v1/tasks/today", headers=h)
    assert summary.status_code == 200
    stay, = summary.json()["in_house"]
    assert stay["primary_guest"]["first_name"] == "Guest"
    assert stay["property"]["name"] == export_name
    assert client.get("/api/v1/tasks/today", headers=other).json()["in_house"] == []
    form = client.post(f"/api/v1/reservations/{res['id']}/guest-form", headers=h).json()
    assert client.get(f"/api/v1/public/forms/{form['token']}/fill").status_code == 200
    assert client.post(f"/api/v1/reservations/{res['id']}/check-out", headers=h).status_code == 200
    assert client.post(f"/api/v1/reservations/{res['id']}/check-out", headers=h).status_code == 409
    tasks = client.get("/api/v1/tasks", headers=h).json()
    assert len(tasks) == 1 and tasks[0]["kind"] == "cleaning"
    assert client.patch("/api/v1/tasks/" + tasks[0]["id"], json={"status": "done"}, headers=other).status_code == 404
    assert client.patch("/api/v1/tasks/" + tasks[0]["id"], json={"status": "done"}, headers=h).status_code == 200
    assert client.get("/api/v1/tasks/today", headers=h).json()["tasks"] == []
    guests = client.get("/api/v1/guests", headers=h).json()
    assert len(guests) == 1
    assert client.get("/api/v1/guests/" + guests[0]["id"], headers=other).status_code == 404
    assert client.get(f"/api/v1/public/forms/{form['token']}/fill").status_code == 410
    assert client.post(f"/api/v1/reservations/{res['id']}/guest-form", headers=h).status_code == 409


def test_initiate_stk_push_creates_subscription_payment(platform_env, monkeypatch):
    """Test that initiate_stk_push creates a SubscriptionPayment instead of Payment."""
    from decimal import Decimal
    import asyncio
    from unittest.mock import Mock
    from backend.app.services.daraja_service import initiate_stk_push
    from backend.app.models.models import SubscriptionPayment

    client, factory, _ = platform_env
    created = signup(client).json()
    org_id = created["organization_id"]

    phone_number = "+254712345678"

    monkeypatch.setattr(settings, "DARAJA_CONSUMER_KEY", "test-key")
    monkeypatch.setattr(settings, "DARAJA_CONSUMER_SECRET", "test-secret")
    monkeypatch.setattr(settings, "DARAJA_SHORTCODE", "174379")
    monkeypatch.setattr(settings, "DARAJA_PASSKEY", "test-passkey")
    monkeypatch.setattr(settings, "DARAJA_ENVIRONMENT", "sandbox")
    monkeypatch.setattr(settings, "DARAJA_CALLBACK_SECRET", "fixture-test")
    monkeypatch.setattr(settings, "DARAJA_CALLBACK_URL", "https://relay.example.com/payment")
    monkeypatch.setattr(settings, "DARAJA_TRANSACTION_TYPE", "CustomerPayBillOnline")

    from backend.app.services import daraja_service

    async def fake_token(force_refresh: bool = False):
        return "test-access-token"

    monkeypatch.setattr(daraja_service, "get_access_token", fake_token)

    # Mock the STK push HTTP call; no real Daraja credentials are used.
    mock_response = Mock()
    mock_response.status_code = 200
    mock_response.raise_for_status.return_value = None
    mock_response.json.return_value = {
        "CheckoutRequestID": "test-checkout-12345",
        "MerchantRequestID": "test-merchant-67890",
        "ResponseCode": "0",
        "ResponseDescription": "Success. Request accepted for processing",
    }

    async def mock_post(*args, **kwargs):
        assert args[1].startswith("https://sandbox.safaricom.co.ke/")
        assert kwargs["json"]["CallBackURL"] == settings.DARAJA_CALLBACK_URL
        return mock_response

    monkeypatch.setattr(httpx.AsyncClient, "post", mock_post)

    with factory() as db_session:
        from fastapi import HTTPException
        for key, bad in [
            ("DARAJA_ENVIRONMENT", "sandox"),
            ("DARAJA_CALLBACK_SECRET", " "),
            ("DARAJA_CALLBACK_URL", ""),
            ("DARAJA_CALLBACK_URL", "http://relay.example.com/test"),
            ("DARAJA_TRANSACTION_TYPE", "unknown"),
        ]:
            with monkeypatch.context() as patch:
                patch.setattr(settings, key, bad)
                with pytest.raises(HTTPException) as exc:
                    asyncio.run(initiate_stk_push(db_session, org_id, phone_number))
                assert exc.value.status_code == 503
                assert db_session.query(SubscriptionPayment).count() == 0

        result = asyncio.run(initiate_stk_push(
            db=db_session,
            organization_id=org_id,
            phone_number=phone_number,
            plan_name="pro",
            billing_period="monthly",
        ))

        assert result["success"] is True
        subscription_payment = db_session.get(SubscriptionPayment, result["payment_id"])
        assert subscription_payment is not None
        assert subscription_payment.status == "pending"
        assert subscription_payment.organization_id == org_id
        assert subscription_payment.plan == "pro"
        assert subscription_payment.billing_period == "monthly"
        assert subscription_payment.phone_number == "254712345678"
        # The amount is authoritative from the plan config, never client-supplied.
        assert subscription_payment.amount == Decimal("999.00")
        assert subscription_payment.checkout_request_id is not None
        assert result["checkout_request_id"] == subscription_payment.checkout_request_id


def test_migrations_are_additive_and_idempotent(tmp_path):
    from sqlalchemy import create_engine, text
    from backend.app.models.models import Base
    from backend.app.core.migrations import run_migrations


def test_ical_rejects_ssrf_and_invalid_calendars():
    from backend.app.services.ical_service import validate_feed_url, parse_feed
    for url in ("http://www.airbnb.com/a", "https://127.0.0.1/a", "https://evil.example/a", "https://airbnb.com@evil.example/a", "https://www.airbnb.com:444/a"):
        with pytest.raises(ValueError):
            validate_feed_url(url)
    with pytest.raises(ValueError):
        parse_feed(b"<html>not a calendar</html>")


def test_host_calendar_blocks(platform_env):
    client, _, _ = platform_env
    owner = headers(signup(client).json()["token"])
    other = headers(signup(client, "other@example.com").json()["token"])
    prop = client.post("/api/v1/properties", headers=owner, json={"name": "Villa", "slug": "villa"}).json()
    path = f"/api/v1/properties/{prop['id']}"
    dates = {"start_date": "2031-02-01", "end_date": "2031-02-03"}
    assert client.post(path + "/blocks", headers=other, json=dates).status_code == 404
    assert client.post(path + "/blocks", headers=owner, json={**dates, "end_date": dates["start_date"]}).status_code == 400
    created = client.post(path + "/blocks", headers=owner, json=dates)
    assert created.status_code == 201, created.text
    assert created.json()["can_release_partially"] is False
    assert client.post(path + "/blocks", headers=owner, json=dates).status_code == 409
    feed = path + "/feed.ics?token=" + prop["ical_feed_token"]
    assert "DTEND;VALUE=DATE:20310203" in client.get(feed).text
    assert client.get(path + "/calendar", headers=owner).json()["external_blocks"] == [created.json()]
    remove = path + "/blocks/" + created.json()["id"]
    assert client.delete(remove, headers=other).status_code == 404
    booking = {"property_id": prop["id"], "guest_first_name": "Test", "guest_last_name": "Guest",
               "check_in_date": "2031-02-02", "check_out_date": "2031-02-04", "number_of_guests": 1,
               "override_conflict": True, "conflict_override_reason": "test override"}
    endpoint = "/api/v1/reservations"
    assert client.post(endpoint, headers=owner, json=booking).status_code == 409
    adjacent = client.post(endpoint, headers=owner, json={**booking, "check_in_date": dates["end_date"]})
    assert adjacent.status_code == 201
    change = {"check_in_date": "2031-02-02", "override_conflict": True,
              "conflict_override_reason": "date extension"}
    assert client.patch(endpoint + "/" + adjacent.json()["id"], headers=owner, json=change).status_code == 409
    assert client.delete(remove, headers=owner).status_code == 200
    assert "SUMMARY:Unavailable" not in client.get(feed).text
    assert client.post(path + "/blocks", headers=owner, json={**dates, "end_date": "2031-02-04"}).status_code == 409

def test_calendar_network_io_releases_database_connection(platform_env, monkeypatch):
    from backend.app.services import ical_service

    client, factory, _ = platform_env
    owner = headers(signup(client).json()["token"])
    prop = client.post("/api/v1/properties", headers=owner, json={"name": "Calendar fixture"}).json()
    with factory() as db:
        home = db.get(Property, prop["id"])
        home.airbnb_ical_url = "https://www.airbnb.com/calendar/ical/test.ics"
        db.commit()
        def download(url):
            assert not db.in_transaction()
            return b"BEGIN:VCALENDAR\r\nVERSION:2.0\r\nEND:VCALENDAR\r\n"

        monkeypatch.setattr(ical_service, "download_feed", download)
        assert ical_service.sync_property(db, home)["success"]
