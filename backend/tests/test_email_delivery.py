import re

import httpx

from backend.app.core.config import settings
from backend.app.services import email_service
from backend.tests.test_auth import EMAIL, auth_env, signup
from backend.tests.test_platform import platform_env


def test_brevo_sends_verification_and_reset_without_smtp(platform_env, monkeypatch):
    client, _, smtp = platform_env
    monkeypatch.setattr(settings, "REQUIRE_EMAIL_VERIFICATION", True)
    monkeypatch.setattr(settings, "EMAIL_PROVIDER", "brevo")
    monkeypatch.setattr(settings, "SMTP_HOST", "")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "test-key")
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "")
    assert signup(client).status_code == 503

    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "ginata@example.com")
    sent = []
    provider_status = 201

    def post(url, *, headers, json, timeout):
        assert url == "https://api.brevo.com/v3/smtp/email"
        assert headers == {"api-key": "test-key"}
        assert timeout > 0
        assert json["sender"]["email"] == "ginata@example.com"
        assert json["to"] == [{"email": EMAIL}]
        sent.append(json)
        return httpx.Response(provider_status)

    monkeypatch.setattr(email_service.httpx, "post", post)
    assert signup(client).json()["verification_required"]
    code = re.search(r"code is (\d{6})", sent[-1]["textContent"])[1]
    assert client.post("/api/v1/auth/verification/verify", json={"email": EMAIL, "code": code}).status_code == 200
    assert client.post("/api/v1/auth/password/forgot", json={"email": EMAIL}).status_code == 200
    assert sent[-1]["subject"] == "Reset your Ginata password"
    reset_code = re.search(r"code is (\d{6})", sent[-1]["textContent"])[1]

    # A refusal stays generic and leaves the last successfully sent reset code usable.
    provider_status = 401
    failed_delivery = client.post("/api/v1/auth/password/forgot", json={"email": EMAIL})
    absent = client.post("/api/v1/auth/password/forgot", json={"email": "absent@example.com"})
    assert failed_delivery.json() == absent.json()
    assert client.post("/api/v1/auth/password/reset", json={
        "email": EMAIL, "code": reset_code, "new_password": "a-new-strong-password",
    }).status_code == 200
    smtp.send_message.assert_not_called()
