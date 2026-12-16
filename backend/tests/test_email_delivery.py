import re

import httpx

from backend.app.core.config import settings
from backend.app.services import email_service
from backend.app.services.booking_mail import send_booking_mail
from backend.tests.test_auth import EMAIL, auth_env, signup
from backend.tests.test_platform import platform_env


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
    monkeypatch.setattr(settings, "BOOKING_EMAIL_PROVIDER", "brevo")
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "bookings@ginata.example")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "fixture")
    booking_attempts = []
    messages = []
    oauth_error = None

    def post(url, **params):
        if url == "https://api.brevo.com/v3/smtp/email":
            booking_attempts.append(params["json"]["subject"])
            return httpx.Response(401)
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
    assert send_booking_mail(EMAIL, "Booking", "Test", "test-id") == "failed"
    assert not messages
    signup_response = signup(client)
    assert signup_response.status_code == 201
    assert signup_response.json()["verification_required"]
    code = re.search(r"code is (\d{6})", messages[-1].get_content())[1]
    verified = client.post("/api/v1/auth/verification/verify", json={"email": EMAIL, "code": code})
    assert verified.status_code == 200
    verified_session = verified.json()["token"]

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

    assert client.post("/api/v1/auth/login", json={
        "email": EMAIL, "password": "another-strong-password",
    }).status_code == 200
    assert client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {verified_session}"}).status_code == 401

    oauth_error = None
    assert email_service.send_email(EMAIL, "Invitation", "Join your team", "<p>Join Ginata</p>")
    assert "Join Ginata" in messages[-1].get_body(preferencelist=("html",)).get_content()
    assert email_service.send_email(EMAIL, "Invoice", "Invoice", "View your invoice")
    assert str(messages[-1]["Subject"]) == "Invoice"
    assert booking_attempts == ["Booking"]
    smtp.send_message.assert_not_called()


def test_brevo_opt_in_signup_reset_and_private_errors(platform_env, monkeypatch, caplog):
    client, _, smtp = platform_env
    monkeypatch.setattr(settings, "REQUIRE_EMAIL_VERIFICATION", True)
    monkeypatch.setattr(settings, "EMAIL_PROVIDER", "brevo")
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "")
    assert "BREVO_FROM_EMAIL" in email_service.email_configuration_problem()
    assert "BREVO_API_KEY" in email_service.email_configuration_problem()
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "updates@ginata.example")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "fixture-brevo-key")
    payloads = []
    status_code = 201

    def mock_send(url, **kw):
        assert url == "https://api.brevo.com/v3/smtp/email"
        assert kw["headers"]["api-key"] == "fixture-brevo-key"
        payload = kw["json"]
        assert payload["sender"]["email"] == "updates@ginata.example"
        assert payload["to"] == [{"email": EMAIL}]
        payloads.append(payload)
        return httpx.Response(status_code, json={"message": "private-rejection-body"})

    monkeypatch.setattr(email_service.httpx, "post", mock_send)
    assert signup(client).status_code == 201
    code = re.search(r"code is (\d{6})", payloads[-1]["textContent"])[1]
    assert client.post("/api/v1/auth/verification/verify", json={"email": EMAIL, "code": code}).status_code == 200
    assert client.post("/api/v1/auth/password/forgot", json={"email": EMAIL}).status_code == 200
    reset_code = re.search(r"code is (\d{6})", payloads[-1]["textContent"])[1]
    assert client.post("/api/v1/auth/password/reset", json={
        "email": EMAIL, "code": reset_code, "new_password": "a-new-test-password",
    }).status_code == 200
    assert client.post("/api/v1/auth/login", json={"email": EMAIL, "password": "a-new-test-password"}).status_code == 200
    assert email_service.send_email(EMAIL, "Invitation", "Team", "<p>Welcome aboard</p>")
    assert "Welcome aboard" in payloads[-1]["htmlContent"]
    status_code = 401
    caplog.clear()
    assert not email_service.send_verification_email(EMAIL, code)
    assert all(secret not in caplog.text for secret in (EMAIL, code, "fixture-brevo-key", "private-rejection-body"))
    smtp.send_message.assert_not_called()


def test_brevo_error_categories_never_log_provider_content(monkeypatch, caplog):
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "updates@ginata.example")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "fixture-key")
    for body, category in [
        ({"message": "Unrecognised IP address 192.0.2.1"}, "ip_restriction"),
        ({"message": "Key not found: fixture-key"}, "key_rejected"),
        ({"message": "Insufficient permission for fixture-key"}, "permission_denied"),
        ({"message": "Sender blocked for " + EMAIL}, "sender_rejected"),
        ([], "unknown"),
        (None, "unknown"),
    ]:
        caplog.clear()
        response = httpx.Response(401, json=body) if body is not None else httpx.Response(401, text="private")
        monkeypatch.setattr(httpx, "post", lambda *a, **kw: response)
        assert email_service.brevo_delivery_result(EMAIL, "Booking", "Sample") == "failed"
        assert f"401 ({category})" in caplog.text
        assert all(value not in caplog.text for value in ["192.0.2.1", "fixture-key", EMAIL, "private"])
