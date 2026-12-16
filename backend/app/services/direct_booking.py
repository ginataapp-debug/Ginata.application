import secrets
from datetime import datetime, time, timedelta, timezone
from decimal import Decimal

from fastapi import HTTPException
from sqlalchemy import select

from backend.app.models.booking import BookingMailEvent, BookingQuote, BookingRequest, ListingSettings
from backend.app.models.models import GuestFormSubmission
from backend.app.schemas.schemas import ReservationCreate
from backend.app.services.audit_service import log_audit_event
from backend.app.services.ical_service import PROPERTY_TIMEZONE
from backend.app.services.notification_service import notify_org
from backend.app.services.public_listing import active_units
from backend.app.services.reservation_service import booking_capacity, check_booking_conflicts, create_manual_booking


def utc_now():
    return datetime.now(timezone.utc).replace(tzinfo=None)


def arrival_cutoff(check_in):
    return datetime.combine(check_in, time(15), PROPERTY_TIMEZONE).astimezone(timezone.utc).replace(tzinfo=None)


def iso_utc(value):
    return value.isoformat(timespec="seconds") + "Z"


def booking_enabled(db, property_id):
    return bool(db.scalar(select(ListingSettings.booking_enabled).where(ListingSettings.property_id == property_id)))


def eligible_unit(db, prop, check_in, check_out, guests):
    # Quotes, requests and approvals always check current conflicts independently.
    return choose_unit(prop, guests, lambda unit_id: check_booking_conflicts(
        db, prop.organization_id, prop.id, check_in, check_out, unit_id=unit_id,
    ))


def choose_unit(prop, guests, has_conflict):
    for unit in active_units(prop):
        capacity = booking_capacity(prop, unit)
        unit_id = unit.id if unit is not None else None
        if capacity is not None and guests <= capacity and not has_conflict(unit_id):
            return unit_id
    raise HTTPException(409, "These dates are unavailable for your group")


def price(prop, nights):
    room = prop.default_nightly_rate * nights
    tax = ((room + prop.cleaning_fee) * prop.tax_rate).quantize(Decimal("0.01"))
    total = room + prop.cleaning_fee + tax
    if min(room, prop.cleaning_fee, tax) < 0 or total > Decimal("9999999999.99"):
        raise HTTPException(409, "These dates cannot be quoted")
    return {
        "currency": prop.currency,
        "nightly_rate": prop.default_nightly_rate,
        "room_total": room,
        "cleaning_fee": prop.cleaning_fee,
        "tax": tax,
        "total": total,
    }


def verify_price(prop, quote):
    current = price(prop, (quote.check_out - quote.check_in).days)
    if any(getattr(quote, key) != value for key, value in current.items()):
        raise HTTPException(409, "The listing price has changed")


def issue_quote(db, prop, dates):
    now = utc_now()
    nights = (dates.check_out - dates.check_in).days
    today = now.replace(tzinfo=timezone.utc).astimezone(PROPERTY_TIMEZONE).date()
    if not 1 <= nights <= 365 or dates.check_in < today:
        raise HTTPException(422, "Choose a stay from today between 1 and 365 nights")
    if arrival_cutoff(dates.check_in) <= now:
        raise HTTPException(409, "The arrival cutoff has passed")
    eligible_unit(db, prop, dates.check_in, dates.check_out, dates.guests)
    quote = BookingQuote(
        organization_id=prop.organization_id, property_id=prop.id, **dates.model_dump(),
        expires_at=now + timedelta(minutes=15), **price(prop, nights),
    )
    db.add(quote)
    db.flush()
    result = {
        "quote_id": quote.id, "currency": quote.currency, "nights": nights,
        **{key: f"{getattr(quote, key):.2f}" for key in ("room_total", "cleaning_fee", "tax", "total")},
        "expires_at": iso_utc(quote.expires_at),
    }
    db.commit()
    return result


def submit_request(db, prop, contact):
    prior = db.scalar(select(BookingRequest).where(
        BookingRequest.property_id == prop.id,
        BookingRequest.idempotency_key == contact.idempotency_key,
    ))
    if prior is not None:
        if any(getattr(prior, key) != getattr(contact, key) for key in ("quote_id", "name", "email", "phone")):
            raise HTTPException(409, "Idempotency key was used for a different request")
        status = prior.status
        if status == "pending" and prior.expires_at <= utc_now():
            status = "expired"
        return {"reference": prior.reference, "status": status}
    if not booking_enabled(db, prop.id):
        raise HTTPException(404, "Listing not found")

    now = utc_now()
    quote = db.scalar(select(BookingQuote).where(
        BookingQuote.id == contact.quote_id, BookingQuote.property_id == prop.id,
        BookingQuote.organization_id == prop.organization_id,
    ))
    if quote is None or quote.expires_at <= now:
        raise HTTPException(409, "Quote is invalid or expired")
    if db.scalar(select(BookingRequest.id).where(BookingRequest.quote_id == quote.id)) is not None:
        raise HTTPException(409, "This quote already has a request")
    expires = min(now + timedelta(hours=24), arrival_cutoff(quote.check_in))
    if expires <= now:
        raise HTTPException(409, "The arrival cutoff has passed")
    verify_price(prop, quote)
    eligible_unit(db, prop, quote.check_in, quote.check_out, quote.guests)

    booking = BookingRequest(
        organization_id=prop.organization_id, property_id=prop.id,
        **contact.model_dump(), reference=f"GR-{secrets.token_hex(10).upper()}",
        status="pending", expires_at=expires,
    )
    db.add(booking)
    db.flush()
    # The owner's in-app inbox works independently of optional booking email.
    nights = (quote.check_out - quote.check_in).days
    guests_label = "guest" if quote.guests == 1 else "guests"
    nights_label = "night" if nights == 1 else "nights"
    notify_org(
        db, organization_id=prop.organization_id, kind="booking_request",
        title="New booking request",
        body=f"{prop.name} · {quote.guests} {guests_label} · {nights} {nights_label}",
        entity_type="booking_request", entity_id=booking.id,
        dedupe_key=f"booking-request-{booking.id}", email=False,
    )
    db.add_all(BookingMailEvent(request_id=booking.id, kind=kind) for kind in ("host_pending", "guest_pending"))
    result = {"reference": booking.reference, "status": "pending"}
    db.commit()
    return result


def decide_request(db, host, prop, booking, decision):
    if booking.status == decision:
        return decision_response(booking)
    now = utc_now()
    if booking.status != "pending" or booking.expires_at <= now:
        raise HTTPException(409, "Booking request is expired or already decided")

    if decision == "accepted":
        if prop.status != "active":
            raise HTTPException(409, "The listing is no longer active")
        quote = db.scalar(select(BookingQuote).where(
            BookingQuote.id == booking.quote_id, BookingQuote.property_id == prop.id,
            BookingQuote.organization_id == host.organization_id,
        ))
        if quote is None:
            raise HTTPException(409, "The booking request no longer has a valid quote")
        if arrival_cutoff(quote.check_in) <= now:
            raise HTTPException(409, "The arrival cutoff has passed")
        verify_price(prop, quote)
        unit_id = eligible_unit(db, prop, quote.check_in, quote.check_out, quote.guests)
        first_name, _, last_name = booking.name.partition(" ")
        try:
            stay = create_manual_booking(
                db, host.organization_id,
                ReservationCreate(
                    property_id=prop.id, unit_id=unit_id, check_in_date=quote.check_in, check_out_date=quote.check_out,
                    guest_first_name=first_name, guest_last_name=last_name, guest_email=booking.email,
                    guest_phone=booking.phone, number_of_guests=quote.guests, nightly_rate=quote.nightly_rate,
                    cleaning_fee=quote.cleaning_fee, tax_amount=quote.tax, currency=quote.currency,
                    booking_reference=booking.reference,
                ),
                actor_name=host.full_name[:100], commit=False, audit_guest_name=False, reuse_guest=False,
            )
        except HTTPException as exc:
            raise HTTPException(409, "The booking request can no longer be accepted") from exc
        form = db.scalar(select(GuestFormSubmission).where(GuestFormSubmission.reservation_id == stay.id))
        form.guest_name, form.guest_email, form.guest_phone = booking.name, booking.email, booking.phone
        booking.reservation_id = stay.id

    booking.status, booking.decided_at, booking.decided_by = decision, now, host.id
    log_audit_event(
        db, host.organization_id, "booking_request", booking.id, decision,
        actor_name=host.full_name[:100], details={"property_id": prop.id, "reservation_id": booking.reservation_id},
    )
    db.add(BookingMailEvent(request_id=booking.id, kind=f"guest_{decision}"))
    result = decision_response(booking)
    db.commit()
    return result


def decision_response(booking):
    result = {"status": booking.status}
    if booking.reservation_id:
        result["reservation_id"] = booking.reservation_id
    return result
