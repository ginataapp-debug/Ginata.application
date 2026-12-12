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


def test_gmail_delivers_verification_reset_and_html_messages(platform_env, monkeypatch):
    from base64 import urlsafe_b64decode
    from email import policy
    from email.parser import BytesParser

    client, _, smtp = platform_env
    monkeypatch.setattr(settings, "REQUIRE_EMAIL_VERIFICATION", True)
    monkeypatch.setattr(settings, "EMAIL_PROVIDER", "gmail")
    monkeypatch.setattr(settings, "SMTP_HOST", "")
    monkeypatch.setattr(settings, "GMAIL_CLIENT_ID", "mock-client")
    monkeypatch.setattr(settings, "GMAIL_CLIENT_SECRET", "mock-secret")
    monkeypatch.setattr(settings, "GMAIL_REFRESH_TOKEN", "mock-refresh")
    monkeypatch.setattr(settings, "GMAIL_FROM_EMAIL", "")
    missing_sender = signup(client)
    assert missing_sender.status_code == 503
    assert "GMAIL_FROM_EMAIL" in missing_sender.json()["detail"]

    monkeypatch.setattr(settings, "GMAIL_FROM_EMAIL", "ginata@example.com")
    messages = []
    oauth_error = None

    def post(url, **params):
        if url == "https://oauth2.googleapis.com/token":
            assert params["data"] == {
                "client_id": "mock-client", "client_secret": "mock-secret",
                "refresh_token": "mock-refresh", "grant_type": "refresh_token",
            }
            if oauth_error:
                return httpx.Response(400, json={"error": oauth_error})
            return httpx.Response(200, json={"access_token": "mock-access"})
        assert url == "https://gmail.googleapis.com/gmail/v1/users/me/messages/send"
        assert params["headers"] == {"Authorization": "Bearer mock-access"}
        message = BytesParser(policy=policy.default).parsebytes(urlsafe_b64decode(params["json"]["raw"]))
        assert message["From"].addresses[0].addr_spec == "ginata@example.com"
        assert str(message["To"]) == EMAIL
        messages.append(message)
        return httpx.Response(200, json={"id": "message-id"})

    monkeypatch.setattr(email_service.httpx, "post", post)
    signup_response = signup(client)
    assert signup_response.status_code == 201
    assert signup_response.json()["verification_required"]
    code = re.search(r"code is (\d{6})", messages[-1].get_content())[1]
    assert client.post("/api/v1/auth/verification/verify", json={"email": EMAIL, "code": code}).status_code == 200

    assert client.post("/api/v1/auth/password/forgot", json={"email": EMAIL}).status_code == 200
    assert str(messages[-1]["Subject"]) == "Reset your Ginata password"
    reset_code = re.search(r"code is (\d{6})", messages[-1].get_content())[1]
    sent_count = len(messages)
    # Provider failure neither sends a message nor overwrites the previous usable code.
    oauth_error = "invalid_grant"
    assert client.post("/api/v1/auth/password/forgot", json={"email": EMAIL}).status_code == 200
    assert len(messages) == sent_count
    assert client.post("/api/v1/auth/password/reset", json={
        "email": EMAIL, "code": reset_code, "new_password": "another-strong-password",
    }).status_code == 200

    oauth_error = None
    assert email_service.send_email(EMAIL, "Invitation", "Join your team", "<p>Join Ginata</p>")
    assert "Join Ginata" in messages[-1].get_body(preferencelist=("html",)).get_content()
    smtp.send_message.assert_not_called()
