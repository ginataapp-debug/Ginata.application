from datetime import timedelta
from html import escape
from email.message import EmailMessage
from email.utils import formataddr
import logging

import httpx
from sqlalchemy import select, update

from backend.app.core.config import settings
from backend.app.models.booking import BookingMailEvent, BookingRequest
from backend.app.models.models import GuestFormSubmission, HostUser, Organization, Reservation
from backend.app.services.direct_booking import form_delivery_enabled, utc_now
from backend.app.services.email_service import gmail_delivery_result, smtp_api_status

logger = logging.getLogger("uvicorn.error")

_MESSAGES = {
    "host_pending": ("New booking request", "Open the Ginata owner workspace to review your booking request."),
    "guest_pending": ("Booking request received", "Your request is pending. Your stay has not been confirmed."),
    "guest_accepted": ("Booking request accepted", "The host confirmed your stay. Contact the host for next steps."),
    "guest_declined": ("Booking request declined", "The host could not accept your booking request."),
}


def booking_html(subject, text):
    def paragraph(line):
        if (form_delivery_enabled() and line.startswith(
                f"{settings.BOOKING_FORM_ORIGIN}{settings.API_V1_STR}/public/forms/") and line.endswith("/fill")):
            return f'<p><a href="{escape(line)}">Complete your private check-in form</a></p>'
        return f"<p>{escape(line)}</p>"

    paragraphs = "".join(paragraph(line) for line in text.split("\n\n"))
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
            ).returning(BookingMailEvent.id, BookingMailEvent.request_id, BookingMailEvent.kind, BookingMailEvent.attempts, BookingMailEvent.guest_form_id)).first()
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
            link = None
            if booking and claimed.kind == "guest_accepted":
                stay = db.get(Reservation, booking.reservation_id) if booking.reservation_id else None
                stale = (booking.status != "accepted" or not stay
                         or stay.organization_id != booking.organization_id
                         or stay.reservation_status != "confirmed"
                         or (stay.primary_guest.email or "").lower() != booking.email.lower())
                if not stale and claimed.guest_form_id and form_delivery_enabled():
                    form = db.get(GuestFormSubmission, claimed.guest_form_id)
                    if (form and form.organization_id == booking.organization_id
                            and form.reservation_id == stay.id and form.guest_email == booking.email
                            and not form.token_revoked and form.token_expires_at > utc_now()
                            and form.form_status in ("unopened", "opened") and not form.submitted_at):
                        link = f"{settings.BOOKING_FORM_ORIGIN}{settings.API_V1_STR}/public/forms/{form.token}/fill"
        result = "skipped"
        if recipient and not stale and not recipient.lower().endswith((".test", ".invalid", "@example.com", "@example.org", "@example.net")):
            subject, message = _MESSAGES[claimed.kind]
            if link:
                message = ("The host confirmed your stay. Complete your private check-in form before arrival. "
                           "Please keep this link private.\n\n" + link)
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
