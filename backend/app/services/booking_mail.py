from datetime import timedelta
from html import escape
from email.message import EmailMessage
from email.utils import formataddr
import logging

from sqlalchemy import select, update

from backend.app.core.config import settings
from backend.app.models.booking import BookingMailEvent, BookingRequest
from backend.app.models.models import HostUser, Organization, Reservation
from backend.app.services.direct_booking import utc_now
from backend.app.services.email_service import brevo_delivery_result, gmail_delivery_result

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
        return brevo_delivery_result(
            recipient, subject, text, booking_html(subject, text), event_id=event_id,
        )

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
    # Booking delivery has its own provider. Never consume queued events when
    # the booking sender is incomplete, even if account email works.
    if settings.BOOKING_EMAIL_PROVIDER == "brevo":
        required = ("BREVO_API_KEY", "BREVO_FROM_EMAIL")
    else:
        required = ("GMAIL_CLIENT_ID", "GMAIL_CLIENT_SECRET", "GMAIL_REFRESH_TOKEN", "GMAIL_FROM_EMAIL")
    missing = [name for name in required if not getattr(settings, name).strip()]
    if missing:
        logger.warning("Booking email paused. Missing configuration: %s", ", ".join(missing))
        return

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
            # Delivery can resume long after the host accepted the request.
            # An accepted request remains in history when the stay is cancelled.
            if claimed.kind == "guest_accepted":
                stay = db.get(Reservation, booking.reservation_id) if booking and booking.reservation_id else None
                stale = (
                    stay is None or booking.status != "accepted"
                    or stay.organization_id != booking.organization_id
                    or stay.property_id != booking.property_id
                    or stay.reservation_status in ("cancelled", "checked_out")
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
