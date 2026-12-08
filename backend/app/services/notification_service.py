"""In-app and email notifications for host-facing events."""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.app.core.config import settings
from backend.app.models.models import HostNotification, HostUser, Organization
from backend.app.services.email_service import send_email

logger = logging.getLogger("uvicorn.error")


def _now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _org_recipient(db: Session, organization_id: str) -> Optional[str]:
    org = db.get(Organization, organization_id)
    if org is not None and org.email and "@" in org.email:
        return org.email.strip()
    owner = db.execute(
        select(HostUser).where(
            HostUser.organization_id == organization_id,
            HostUser.is_active.is_(True),
            HostUser.role == "owner",
        ).limit(1)
    ).scalar_one_or_none()
    if owner is None:
        owner = db.execute(
            select(HostUser).where(
                HostUser.organization_id == organization_id,
                HostUser.is_active.is_(True),
            ).limit(1)
        ).scalar_one_or_none()
    return owner.email if owner else None


def org_recipient(db: Session, organization_id: str) -> Optional[str]:
    """Public helper: resolve the billing/notification recipient for an organisation."""
    return _org_recipient(db, organization_id)


def notify_org(
    db: Session,
    *,
    organization_id: str,
    kind: str,
    title: str,
    body: str,
    dedupe_key: Optional[str] = None,
    email: bool = False,
    entity_type: Optional[str] = None,
    entity_id: Optional[str] = None,
) -> Optional[HostNotification]:
    """Create an in-app notification and optionally deliver an email.

    Deduplication is enforced by dedupe_key so repeated events (poller cycles,
    duplicate callbacks, retries) never spam the host.
    """
    if dedupe_key:
        existing = db.scalar(select(HostNotification.id).where(HostNotification.dedupe_key == dedupe_key))
        if existing is not None:
            return None

    notification = HostNotification(
        organization_id=organization_id,
        kind=kind,
        title=title,
        body=body,
        entity_type=entity_type,
        entity_id=entity_id,
        dedupe_key=dedupe_key,
    )
    db.add(notification)
    db.flush()

    if email:
        recipient = _org_recipient(db, organization_id)
        if recipient:
            action_url = f"{settings.APP_URL.rstrip('/')}/app/"
            send_email(recipient, title, title, body, action_url=action_url)
    return notification


def notify_booking_created(db: Session, *, organization_id: str, reservation) -> None:
    guest = reservation.primary_guest
    guest_name = f"{guest.first_name} {guest.last_name}".strip() if guest else "A guest"
    notify_org(
        db,
        organization_id=organization_id,
        kind="booking_created",
        title="New booking received",
        body=(
            f"{guest_name} booked {reservation.check_in_date:%d %b} to "
            f"{reservation.check_out_date:%d %b %Y}. Total KES {float(reservation.total_amount):,.2f}."
        ),
        dedupe_key=f"booking-created-{reservation.id}",
        email=True,
        entity_type="reservation",
        entity_id=reservation.id,
    )


def notify_booking_changed(db: Session, *, organization_id: str, reservation, summary: str) -> None:
    notify_org(
        db,
        organization_id=organization_id,
        kind="booking_changed",
        title="Booking updated",
        body=f"Booking {reservation.booking_reference or reservation.id[:8]} was updated: {summary}.",
        dedupe_key=f"booking-changed-{reservation.id}-{reservation.updated_at.isoformat() if reservation.updated_at else _now().isoformat()}",
        email=True,
        entity_type="reservation",
        entity_id=reservation.id,
    )


def notify_booking_cancelled(db: Session, *, organization_id: str, reservation, reason: Optional[str]) -> None:
    notify_org(
        db,
        organization_id=organization_id,
        kind="booking_cancelled",
        title="Booking cancelled",
        body=(
            f"Booking {reservation.booking_reference or reservation.id[:8]} was cancelled."
            + (f" Reason: {reason}." if reason else "")
        ),
        dedupe_key=f"booking-cancelled-{reservation.id}",
        email=True,
        entity_type="reservation",
        entity_id=reservation.id,
    )


def notify_payment_received(db: Session, *, organization_id: str, payment) -> None:
    notify_org(
        db,
        organization_id=organization_id,
        kind="payment_received",
        title="Payment recorded",
        body=(
            f"KES {float(payment.amount):,.2f} recorded via {payment.payment_method.replace('_', ' ')}"
            + (f" (ref {payment.transaction_reference})" if payment.transaction_reference else "")
            + "."
        ),
        dedupe_key=f"payment-received-{payment.id}",
        email=True,
        entity_type="payment",
        entity_id=payment.id,
    )


def notify_payment_failed(db: Session, *, organization_id: str, payment_id: str, reason: str) -> None:
    notify_org(
        db,
        organization_id=organization_id,
        kind="payment_failed",
        title="Payment failed",
        body=f"A payment attempt failed: {reason}",
        dedupe_key=f"payment-failed-{payment_id}",
        email=True,
        entity_type="payment",
        entity_id=payment_id,
    )


def notify_google_forms_error(db: Session, *, organization_id: str, form_id: str, error: str) -> None:
    notify_org(
        db,
        organization_id=organization_id,
        kind="google_forms_error",
        title="Google Forms sync needs attention",
        body=f"Ginata could not sync your Google Form responses: {error}",
        dedupe_key=f"google-forms-error-{organization_id}-{form_id}",
        email=True,
        entity_type="guest_form",
        entity_id=form_id,
    )


def notify_subscription_changed(db: Session, *, organization_id: str, plan: str, status: str) -> None:
    from backend.app.services.email_service import send_subscription_changed_email

    note = notify_org(
        db,
        organization_id=organization_id,
        kind="subscription_changed",
        title="Subscription updated",
        body=f"Your organisation is now on the {plan.title()} plan ({status}).",
        dedupe_key=f"subscription-changed-{organization_id}-{plan}-{status}-{_now().date().isoformat()}",
        email=False,
        entity_type="subscription",
        entity_id=organization_id,
    )
    if note is not None:
        recipient = _org_recipient(db, organization_id)
        if recipient:
            send_subscription_changed_email(recipient, plan=plan, status=status)
