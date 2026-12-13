"""Exercise staff invites and turnover alerts through a trusted local SMTP sink.

Run from the repo root with the backend test dependencies, OpenSSL and aiosmtpd.
The script uses a fresh, temporary SQLite database and never connects to Gmail.
"""
import os
import socket
import ssl
import subprocess
from datetime import timedelta
from email import policy
from email.parser import BytesParser
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import parse_qs, urlsplit

from aiosmtpd.controller import Controller


class Mailbox:
    def __init__(self):
        self.messages = []

    async def handle_DATA(self, server, session, envelope):
        self.messages.append((
            tuple(envelope.rcpt_tos), BytesParser(policy=policy.default).parsebytes(envelope.content)
        ))
        return "250 accepted"


def run(tmp, *, database_url=None):
    if database_url and urlsplit(database_url).hostname != "127.0.0.1":
        raise ValueError("Only a disposable loopback PostgreSQL database may be used")
    cert, key = tmp / "localhost.crt", tmp / "localhost.key"
    subprocess.run([
        "openssl", "req", "-new", "-x509", "-newkey", "rsa:2048", "-nodes",
        "-days", "1", "-subj", "/CN=localhost",
        "-addext", "subjectAltName=DNS:localhost",
        "-keyout", str(key), "-out", str(cert),
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.load_cert_chain(cert, key)
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    os.environ.update(
        ENVIRONMENT="development",
        DATABASE_URL=database_url or f"sqlite:///{(tmp / 'staff.sqlite').as_posix()}",
        SEED_DEMO_HOST="false",
        SUPABASE_URL="",
        SUPABASE_ANON_KEY="",
        SUPABASE_SERVICE_ROLE_KEY="",
        SSL_CERT_FILE=str(cert),
        APP_URL="http://localhost:3010",
        EMAIL_PROVIDER="smtp",
        SMTP_HOST="localhost",
        SMTP_PORT=str(port),
        SMTP_FROM_EMAIL="ginata@example.com",
        SMTP_USERNAME="",
        SMTP_PASSWORD="",
        SMTP_USE_SSL="false",
        SMTP_STARTTLS="true",
        REQUIRE_EMAIL_VERIFICATION="false",
        GOOGLE_FORMS_POLL_SECONDS="0",
    )
    mailbox = Mailbox()
    server = Controller(mailbox, hostname="127.0.0.1", port=port, tls_context=tls, require_starttls=True)
    server.start()
    try:
        verify(mailbox)
    finally:
        server.stop()
        from backend.app.core.database import engine
        engine.dispose()


def verify(mailbox):
    from fastapi.testclient import TestClient
    from backend.app.core.database import SessionLocal
    from backend.app.main import app
    from backend.app.models.models import Subscription
    from backend.app.services.staff_alert_service import deliver_staff_alerts
    from backend.app.services.staff_service import operations_now

    with TestClient(app) as client:
        def api(method, path, *, auth=None, data=None, status=200):
            response = client.request(method, "/api/v1" + path, headers=auth, json=data)
            assert response.status_code == status, (method, path, response.status_code)
            return response.json()

        def session(body):
            return {"Authorization": "Bearer " + body["token"]}

        password = "local acceptance fixture password"
        owner = api("POST", "/auth/signup", data={
            "full_name": "Acceptance Owner", "email": "owner@example.com", "password": password,
        }, status=201)
        org_id = owner["organization_id"]
        with SessionLocal.begin() as db:
            subscription = db.get(Subscription, org_id)
            subscription.plan, subscription.status = "premium", "active"
        owner_auth = session(owner)

        def invite_and_join(email, role="staff"):
            invited = api("POST", "/organization/staff/invite", auth=owner_auth, data={
                "full_name": "Acceptance Staff", "email": email, "role": role,
            }, status=201)
            assert invited["email_sent"] is True
            recipients, message = mailbox.messages[-1]
            assert recipients == (email,) and "invited" in message["Subject"].lower()
            invite_url = urlsplit(invited["invite_url"])
            assert invite_url.path == "/app/"
            assert invited["invite_url"] in message.get_body(preferencelist=("html",)).get_content()
            token = parse_qs(invite_url.query)["invite"][0]
            return api("POST", "/auth/signup", data={
                "full_name": "Acceptance Staff", "email": email, "password": password, "invite_token": token,
            }, status=201)

        cleaner = invite_and_join("cleaner@example.com")
        colleague = invite_and_join("colleague@example.com")
        viewer = invite_and_join("viewer@example.com", role="viewer")
        other_owner = api("POST", "/auth/signup", data={
            "full_name": "Other Owner", "email": "other@example.com", "password": password,
        }, status=201)
        cleaner_auth = session(api("POST", "/auth/login", data={"email": "cleaner@example.com", "password": password}))
        property_id = api("POST", "/properties", auth=owner_auth, data={
            "name": "Acceptance Villa", "slug": "acceptance-villa",
        }, status=201)["id"]
        staff_id = cleaner["host"]["id"]
        api("PUT", f"/team/properties/{property_id}", auth=owner_auth, data={
            "staff_ids": [staff_id, viewer["host"]["id"]], "default_cleaner_id": staff_id,
        })
        today = operations_now().date()
        booking_id = api("POST", "/reservations", auth=owner_auth, data={
            "property_id": property_id, "check_in_date": (today - timedelta(days=1)).isoformat(),
            "check_out_date": today.isoformat(), "guest_first_name": "Dummy", "guest_last_name": "Guest",
            "number_of_guests": 1,
        }, status=201)["id"]
        api("POST", f"/reservations/{booking_id}/check-in", auth=owner_auth)
        task = api("GET", "/team/my-work", auth=cleaner_auth)["tasks"][0]
        assert not task["available"]
        assert api("GET", "/team/my-work", auth=session(colleague))["tasks"] == []
        deliver_staff_alerts(SessionLocal)
        assert sum(msg["Subject"] == "Work assigned in Ginata" for _, msg in mailbox.messages) == 1
        assert mailbox.messages[-1][0] == ("cleaner@example.com",)
        api("POST", f"/reservations/{booking_id}/check-out", auth=owner_auth)
        path = f"/team/my-work/{task['id']}"
        api("PATCH", path, auth=session(colleague), data={"status": "in_progress"}, status=404)
        api("PATCH", path, auth=cleaner_auth, data={"status": "in_progress"})
        for item in task["checklist"]:
            api("PATCH", path, auth=cleaner_auth, data={"check_item": item, "checked": True})
        api("PATCH", path, auth=cleaner_auth, data={"status": "done"})
        assert api("GET", "/team/operations", auth=owner_auth)["properties"][0]["readiness"] == "ready"
        thread = f"/tasks/{task['id']}/messages"
        api("POST", thread, auth=owner_auth, data={"body": "Please check the linen cupboard."}, status=201)
        api("POST", thread, auth=cleaner_auth, data={"body": "Restocked and ready."}, status=201)
        assert [message["body"] for message in api("GET", thread, auth=cleaner_auth)] == [
            "Please check the linen cupboard.", "Restocked and ready.",
        ]
        forbidden = client.get("/api/v1" + thread, headers=session(colleague))
        assert forbidden.status_code in (403, 404)
        assert api("GET", "/team/my-work", auth=session(viewer))["can_work"] is False
        assert client.get("/api/v1" + thread, headers=session(viewer)).status_code == 403
        assert client.get("/api/v1" + thread, headers=session(other_owner)).status_code in (403, 404)
        print("Passed: STARTTLS invitations, cleaner-only mail, checkout, checklist, Ready, and private replies. Viewer and cross-workspace access were denied.")


if __name__ == "__main__":
    with TemporaryDirectory(prefix="ginata-staff-starttls-") as directory:
        run(Path(directory))
