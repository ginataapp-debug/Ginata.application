"""Opt-in deployment check. Never consume a real booking or expose an HTTP send endpoint."""
import logging
from uuid import UUID, uuid5

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError

from backend.app.core.config import settings
from backend.app.models.models import AuditLog, HostUser
from backend.app.services.booking_mail import _MESSAGES, send_booking_mail

logger = logging.getLogger("uvicorn.error")


def check_booking_sender(factory, run_id, inbox):
    """Claim one batch per operator-supplied UUID, even across multiple workers."""
    if settings.BOOKING_MAIL_ENABLED or settings.BOOKING_EMAIL_PROVIDER != "brevo":
        return
    if not (settings.BREVO_API_KEY.strip() and settings.BREVO_FROM_EMAIL.strip()):
        logger.warning("Booking test skipped because Brevo configuration is incomplete.")
        return
    run = UUID(run_id)
    with factory() as db:
        host = db.scalar(select(HostUser).where(
            func.lower(HostUser.email) == inbox.strip().lower(),
            HostUser.is_verified.is_(True), HostUser.is_active.is_(True),
        ))
        if not host:
            logger.warning("Booking test skipped. No verified active test recipient.")
            return
        recipient = host.email
        entry = AuditLog(id=str(run), organization_id=host.organization_id,
                         entity_type="booking_mail_test", entity_id=str(run),
                         action="started", actor_name="Ginata deployment")
        db.add(entry)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            if db.get(AuditLog, str(run)) is None:
                raise
            return

    results = {}
    for kind, (subject, message) in _MESSAGES.items():
        result = send_booking_mail(
            recipient, f"[Ginata test] {subject}",
            f"Delivery test only. No real booking.\n\n{message}\n\nReference: DEMO-{kind}",
            str(uuid5(run, kind)),
        )
        results[kind] = result
        logger.warning("Booking delivery test %s: %s", kind, result)
        if result != "sent":
            break
    with factory.begin() as db:
        entry = db.get(AuditLog, str(run))
        entry.action = "provider_accepted" if all(v == "sent" for v in results.values()) else "check_delivery"
        entry.details = results
