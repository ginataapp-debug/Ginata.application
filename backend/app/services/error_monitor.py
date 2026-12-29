"""Optional, anonymous backend fault counters. Never attach requests or exceptions."""
import logging
import os
import re


def scrub(event, hint):
    label = event.get("message")
    if label not in ("Backend exception", "Backend server error"):
        return None
    return {"event_id": event["event_id"], "timestamp": event["timestamp"],
            "level": "error", "message": label, "platform": "python"}


class ReportFaults:
    def __init__(self, app, client):
        self.app = app
        self.client = client

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            return await self.app(scope, receive, send)
        reported = False

        def report(label):
            nonlocal reported
            if reported:
                return
            reported = True
            try:
                self.client.capture_event({"message": label, "level": "error"})
            except Exception:
                logging.getLogger(__name__).warning("Error reporting unavailable")

        async def observe(message):
            if message["type"] == "http.response.start" and message["status"] >= 500:
                report("Backend server error")
            await send(message)

        try:
            await self.app(scope, receive, observe)
        except Exception:
            report("Backend exception")
            raise


def configure(app):
    dsn = os.getenv("GINATA_SENTRY_DSN", "")
    if not dsn or os.getenv("GINATA_ENABLE_SENTRY") != "true":
        return
    if not re.fullmatch(r"https://[a-fA-F0-9]+@o[0-9]+\.ingest(?:\.[a-z]+)?\.sentry\.io/[0-9]+", dsn):
        logging.getLogger(__name__).warning("Invalid monitoring configuration")
        return
    try:
        from sentry_sdk import Client
        client = Client(dsn=dsn, default_integrations=False, auto_enabling_integrations=False,
                        before_send=scrub, send_default_pii=False, send_client_reports=False,
                        auto_session_tracking=False, include_local_variables=False)
        app.add_middleware(ReportFaults, client=client)
    except Exception:
        logging.getLogger(__name__).warning("Optional error monitoring unavailable")
