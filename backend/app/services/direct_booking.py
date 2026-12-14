import os
import secrets
from datetime import datetime, time, timedelta, timezone
from decimal import Decimal

from fastapi import HTTPException
from sqlalchemy import select

from backend.app.core.config import settings
from backend.app.models.booking import BookingMailEvent, BookingQuote, BookingRequest, ListingSettings
from backend.app.models.models import GuestFormSubmission
from backend.app.schemas.schemas import ReservationCreate
from backend.app.services.audit_service import log_audit_event
from backend.app.services.ical_service import PROPERTY_TIMEZONE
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
    for unit in active_units(prop):
        capacity = booking_capacity(prop, unit)
        unit_id = unit.id if unit is not None else None
        if capacity is not None and guests <= capacity and not check_booking_conflicts(
            db, prop.organization_id, prop.id, check_in, check_out, unit_id=unit_id,
        ):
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
        return {"reference": prior.reference, "status": "pending"}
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
    db.add_all(BookingMailEvent(request_id=booking.id, kind=kind) for kind in ("host_pending", "guest_pending"))
    result = {"reference": booking.reference, "status": "pending"}
    db.commit()
    return result


def form_delivery_enabled():
    # Explicitly opt in on the correct deployment. Never infer the origin from a request.
    expected = {
        "staging": "https://ginata-staging-api.onrender.com",
        "production": "https://ginata-backend.onrender.com",
    }.get(os.getenv("ENVIRONMENT", "").lower())
    configured = (all((settings.BREVO_FROM_EMAIL, settings.BREVO_API_KEY))
                  if settings.BOOKING_EMAIL_PROVIDER == "brevo" else
                  all((settings.GMAIL_CLIENT_ID, settings.GMAIL_CLIENT_SECRET,
                       settings.GMAIL_REFRESH_TOKEN, settings.GMAIL_FROM_EMAIL)))
    return bool(settings.BOOKING_MAIL_ENABLED and configured and expected
                and settings.BOOKING_FORM_ORIGIN == settings.PUBLIC_API_BASE_URL == expected)


def decide_request(db, host, prop, booking, decision, include_form=False):
    if booking.status == decision:
        return decision_response(booking)
    now = utc_now()
    if booking.status != "pending" or booking.expires_at <= now:
        raise HTTPException(409, "Booking request is expired or already decided")

    form_id = None
    if include_form and (decision != "accepted" or not form_delivery_enabled()):
        raise HTTPException(409, "Guest form email is unavailable")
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
        if include_form:
            form_id = form.id

    booking.status, booking.decided_at, booking.decided_by = decision, now, host.id
    log_audit_event(
        db, host.organization_id, "booking_request", booking.id, decision,
        actor_name=host.full_name[:100], details={"property_id": prop.id, "reservation_id": booking.reservation_id,
                                                  "include_check_in_form": include_form},
    )
    db.add(BookingMailEvent(request_id=booking.id, kind=f"guest_{decision}", guest_form_id=form_id))
    result = decision_response(booking)
    db.commit()
    return result


def decision_response(booking):
    result = {"status": booking.status}
    if booking.reservation_id:
        result["reservation_id"] = booking.reservation_id
    return result
