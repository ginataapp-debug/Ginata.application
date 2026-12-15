from datetime import timedelta
from html import escape
from email.message import EmailMessage
from email.utils import formataddr
import logging

import httpx
from sqlalchemy import select, update

from backend.app.core.config import settings
from backend.app.models.booking import BookingMailEvent, BookingRequest
from backend.app.models.models import HostUser, Organization
from backend.app.services.direct_booking import utc_now
from backend.app.services.email_service import gmail_delivery_result, smtp_api_status

logger = logging.getLogger("uvicorn.error")

_MESSAGES = {
    "host_pending": ("New booking request", "Open the Ginata owner workspace to review your booking request."),
    "guest_pending": ("Booking request received", "Your request is pending. Your stay has not been confirmed."),
    "guest_accepted": ("Booking request accepted", "The host confirmed your stay. Contact the host for next steps."),
    "guest_declined": ("Booking request declined", "The host could not accept your booking request."),
}


def booking_html(subject, text):
    paragraphs = "".join(f"<p>{escape(line)}</p>" for line in text.split("\n\n"))
    return (
        '<div style="background:#edf4ef;padding:20px;font:16px/1.6 Arial,sans-serif;color:#14382d">'
        '<div style="max-width:560px;margin:auto;background:white;border-radius:16px;padding:24px">'
        '<strong style="color:#126143">Ginata</strong>'
        f'<h1 style="font-size:23px">{escape(subject)}</h1>{paragraphs}</div></div>'
    )


def send_booking_mail(recipient, subject, text, event_id):
    if settings.BOOKING_EMAIL_PROVIDER == "brevo":
        if not settings.BREVO_API_KEY or not settings.BREVO_FROM_EMAIL:
            return "failed"
        try:
            response = httpx.post(
                "https://api.brevo.com/v3/smtp/email",
                headers={"api-key": settings.BREVO_API_KEY},
                json={
                    "sender": {"name": "Ginata", "email": settings.BREVO_FROM_EMAIL},
                    "to": [{"email": recipient}], "subject": subject, "textContent": text,
                    "htmlContent": booking_html(subject, text),
                    "tags": [event_id],
                },
                timeout=10,
            )
        except (httpx.ConnectError, httpx.ConnectTimeout, httpx.PoolTimeout):
            return "retry"
        except httpx.RequestError:
            return "uncertain"
        return smtp_api_status(response.status_code)

    if not all((settings.GMAIL_CLIENT_ID, settings.GMAIL_CLIENT_SECRET, settings.GMAIL_REFRESH_TOKEN, settings.GMAIL_FROM_EMAIL)):
        return "failed"
    message = EmailMessage()
    message["From"] = formataddr(("Ginata", settings.GMAIL_FROM_EMAIL))
    message["To"] = recipient
    message["Subject"] = subject
    message["Message-ID"] = f"<{event_id}@ginata.co.ke>"
    message.set_content(text)
    message.add_alternative(booking_html(subject, text), subtype="html")
    return gmail_delivery_result(message)


def deliver_booking_mail(factory, batch_size=20):
    """Claim durable jobs before delivery. Ambiguous sends require reconciliation."""
    for _ in range(batch_size):
        now = utc_now()
        with factory() as db:
            db.execute(update(BookingMailEvent).where(
                BookingMailEvent.status == "sending", BookingMailEvent.next_attempt_at < now,
            ).values(status="uncertain"))
            due = select(BookingMailEvent.id).where(
                BookingMailEvent.status.in_(("queued", "retry")), BookingMailEvent.next_attempt_at <= now,
            ).order_by(BookingMailEvent.next_attempt_at, BookingMailEvent.id).limit(1)
            if db.get_bind().dialect.name == "postgresql":
                due = due.with_for_update(skip_locked=True)
            claimed = db.execute(update(BookingMailEvent).where(
                BookingMailEvent.id == due.scalar_subquery(), BookingMailEvent.status.in_(("queued", "retry")),
            ).values(
                status="sending", attempts=BookingMailEvent.attempts + 1, next_attempt_at=now + timedelta(minutes=5),
            ).returning(BookingMailEvent.id, BookingMailEvent.request_id, BookingMailEvent.kind, BookingMailEvent.attempts)).first()
            db.commit()
            if claimed is None:
                return

        with factory() as db:
            booking = db.get(BookingRequest, claimed.request_id)
            org = db.get(Organization, booking.organization_id) if booking else None
            recipient = None
            if org and org.is_active:
                if claimed.kind == "host_pending":
                    recipient = db.scalar(select(HostUser.email).where(
                        HostUser.organization_id == org.id, HostUser.role == "owner", HostUser.is_active.is_(True),
                    ).order_by(HostUser.created_at, HostUser.id).limit(1))
                else:
                    recipient = booking.email
            stale = claimed.kind.endswith("_pending") and booking and (
                booking.status != "pending" or booking.expires_at <= now
            )
            reference = booking.reference if booking else ""
        result = "skipped"
        if recipient and not stale and not recipient.lower().endswith((".test", ".invalid", "@example.com", "@example.org", "@example.net")):
            subject, message = _MESSAGES[claimed.kind]
            result = send_booking_mail(recipient, subject, f"{message}\n\nReference: {reference}", claimed.id)
        if result == "retry" and claimed.attempts >= 5:
            result = "failed"
        if result in ("failed", "uncertain"):
            logger.warning("Booking mail event %s finished with status %s.", claimed.id, result)
        with factory() as db:
            db.execute(update(BookingMailEvent).where(
                BookingMailEvent.id == claimed.id, BookingMailEvent.status == "sending",
            ).values(status=result, next_attempt_at=utc_now() + timedelta(minutes=2 ** claimed.attempts)))
            db.commit()
