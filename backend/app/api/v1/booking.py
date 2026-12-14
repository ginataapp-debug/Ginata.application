import re
from collections import OrderedDict, deque
from datetime import date
from threading import Lock
from time import monotonic
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.exceptions import RequestValidationError
from fastapi.routing import APIRoute
from pydantic import BaseModel, ConfigDict, EmailStr, Field, StringConstraints, field_validator
from sqlalchemy import select, tuple_
from starlette.responses import JSONResponse

from backend.app.api.deps import get_current_owner
from backend.app.core.config import settings
from backend.app.core.database import get_db
from backend.app.models.booking import BookingMailEvent, BookingQuote, BookingRequest, ListingSettings
from backend.app.models.models import Property
from backend.app.services.direct_booking import booking_enabled, decide_request, form_delivery_enabled, iso_utc, issue_quote, submit_request, utc_now
from backend.app.services.inventory_lock import lock_property
from backend.app.services.public_listing import public_details, signed_property, validate_publication


PRIVATE_HEADERS = {"Cache-Control": "private, no-store", "Referrer-Policy": "no-referrer",
                   "X-Content-Type-Options": "nosniff"}


class PrivateBookingRoute(APIRoute):
    def get_route_handler(self):
        handle = super().get_route_handler()

        async def private_handler(request):
            try:
                if request.method in {"POST", "PATCH", "PUT", "DELETE"}:
                    body = bytearray()
                    async for chunk in request.stream():
                        if len(body) + len(chunk) > 4096:
                            raise HTTPException(413, "Request is too large")
                        body.extend(chunk)

                    replay = bytes(body)

                    async def receive():
                        return {"type": "http.request", "body": replay, "more_body": False}

                    request = Request(request.scope, receive)
                response = await handle(request)
            except RequestValidationError:
                response = JSONResponse({"detail": "Invalid request fields"}, status_code=422)
            except HTTPException as exc:
                response = JSONResponse({"detail": exc.detail}, status_code=exc.status_code, headers=exc.headers)
            response.headers.update(PRIVATE_HEADERS)
            return response

        return private_handler


router = APIRouter(tags=["Direct booking"], route_class=PrivateBookingRoute)

_limits = OrderedDict()
_limits_lock = Lock()


def _limit(request, property_id, action):
    if not settings.RATE_LIMIT_ENABLED:
        return
    now = monotonic()
    scope = (property_id, action)
    # Only use the socket/client address provided by the trusted server configuration.
    address = request.client.host if request.client else "unknown"
    with _limits_lock:
        while _limits and (next(iter(_limits.values()))[-1] <= now - 60 or len(_limits) >= 4095):
            _limits.popitem(last=False)
        for key, maximum in ((scope, 60), ((*scope, address), 12)):
            queue = _limits.setdefault(key, deque())
            while queue and queue[0] <= now - 60:
                queue.popleft()
            if len(queue) >= maximum:
                raise HTTPException(429, "Too many requests. Try again in a minute.", headers={"Retry-After": "60"})
            queue.append(now)
            _limits.move_to_end(key)


class BookingSettingsInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    enabled: bool = Field(strict=True)


class StayDates(BaseModel):
    model_config = ConfigDict(extra="forbid")
    check_in: date
    check_out: date
    guests: int = Field(strict=True, ge=1, le=1000)

    @field_validator("check_in", "check_out", mode="before")
    @classmethod
    def iso_day(cls, value):
        if not isinstance(value, str) or not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", value):
            raise ValueError("Expected YYYY-MM-DD")
        return value


class GuestContact(BaseModel):
    model_config = ConfigDict(extra="forbid")
    quote_id: Annotated[str, StringConstraints(min_length=1, max_length=36)]
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
    email: EmailStr = Field(max_length=254)
    phone: Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^\+?[0-9][0-9 ()-]{4,31}$")]
    idempotency_key: Annotated[str, StringConstraints(pattern=r"^[A-Za-z0-9._:-]{1,128}$")]

    @field_validator("name")
    @classmethod
    def plain_name(cls, value):
        if any(ord(ch) < 32 or ord(ch) == 127 for ch in value):
            raise ValueError("Invalid name")
        return value


def _booking_property(db, property_id, signature, request, action):
    if not settings.DIRECT_BOOKING_ENABLED:
        raise HTTPException(404, "Listing not found")
    prop = signed_property(db, property_id, signature)
    _limit(request, prop.id, action)
    if action != "details":
        prop = lock_property(db, prop.organization_id, property_id)
        if prop is None or prop.status != "active" or not prop.organization.is_active:
            raise HTTPException(404, "Listing not found")
    return prop


@router.get("/properties/{property_id}/listing/{signature}/details")
def details(property_id: str, signature: str, request: Request, db=Depends(get_db)):
    prop = _booking_property(db, property_id, signature, request, "details")
    if not booking_enabled(db, prop.id):
        raise HTTPException(404, "Listing not found")
    return public_details(db, prop)


@router.post("/properties/{property_id}/listing/{signature}/quote")
def quote(property_id: str, signature: str, dates: StayDates, request: Request, db=Depends(get_db)):
    prop = _booking_property(db, property_id, signature, request, "quote")
    if not booking_enabled(db, prop.id):
        raise HTTPException(404, "Listing not found")
    return issue_quote(db, prop, dates)


@router.post("/properties/{property_id}/listing/{signature}/requests", status_code=201)
def submit(property_id: str, signature: str, contact: GuestContact, request: Request, db=Depends(get_db)):
    prop = _booking_property(db, property_id, signature, request, "submit")
    return submit_request(db, prop, contact)


@router.get("/properties/{property_id}/booking-settings")
def get_settings(property_id: str, db=Depends(get_db), host=Depends(get_current_owner)):
    prop = db.scalar(select(Property).where(Property.id == property_id, Property.organization_id == host.organization_id))
    if prop is None:
        raise HTTPException(404, "Property not found")
    return {"enabled": booking_enabled(db, prop.id)}


@router.patch("/properties/{property_id}/booking-settings")
def update_settings(property_id: str, change: BookingSettingsInput, db=Depends(get_db), host=Depends(get_current_owner)):
    prop = lock_property(db, host.organization_id, property_id)
    if prop is None:
        raise HTTPException(404, "Property not found")
    if change.enabled:
        validate_publication(db, prop)
    record = db.get(ListingSettings, property_id)
    if record is None:
        record = ListingSettings(property_id=property_id)
        db.add(record)
    record.booking_enabled = change.enabled
    db.commit()
    return {"enabled": change.enabled}


@router.get("/booking-requests")
def inbox(
    status: Literal["pending", "accepted", "declined"] = "pending",
    before: Annotated[str | None, Query(max_length=64)] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 100,
    db=Depends(get_db), host=Depends(get_current_owner),
):
    query = select(BookingRequest, BookingQuote, Property.name).select_from(BookingRequest).join(
        BookingQuote, BookingRequest.quote_id == BookingQuote.id,
    ).join(
        Property, BookingRequest.property_id == Property.id,
    ).where(
        BookingRequest.organization_id == host.organization_id, Property.organization_id == host.organization_id,
        BookingQuote.organization_id == host.organization_id, BookingQuote.property_id == Property.id,
        BookingRequest.status == status,
    )
    if status == "pending":
        query = query.where(BookingRequest.expires_at > utc_now())
    if before is not None:
        cursor = db.execute(select(BookingRequest.created_at, BookingRequest.id).where(
            BookingRequest.organization_id == host.organization_id, BookingRequest.id == before,
        )).first()
        if cursor is None:
            raise HTTPException(404, "Booking request not found")
        query = query.where(tuple_(BookingRequest.created_at, BookingRequest.id) < tuple(cursor))
    query = query.order_by(BookingRequest.created_at.desc(), BookingRequest.id.desc()).limit(limit)
    page = db.execute(query).all()
    history = {booking.id: [] for booking, _, _ in page}
    if history:
        events = select(BookingMailEvent).where(
            BookingMailEvent.request_id.in_(history),
        ).order_by(BookingMailEvent.kind)
        for event in db.scalars(events):
            history[event.request_id].append({
                "kind": event.kind, "attempts": event.attempts,
                "status": "provider_accepted" if event.status == "sent" else event.status,
            })
    return [{
        "mail_events": history[booking.id],
        "can_email_check_in_form": booking.status == "pending" and form_delivery_enabled(),
        "id": booking.id, "reference": booking.reference, "property_name": name,
        "name": booking.name, "email": booking.email, "phone": booking.phone,
        "check_in": quote.check_in, "check_out": quote.check_out, "guests": quote.guests,
        "total": f"{quote.total:.2f}", "currency": quote.currency,
        "status": booking.status, "expires_at": iso_utc(booking.expires_at),
    } for booking, quote, name in page]


class DecisionInput(BaseModel):
    model_config = ConfigDict(extra="forbid")


class ApprovalInput(DecisionInput):
    include_check_in_form: bool = Field(default=False, strict=True)


def _decide(request_id, db, host, decision, include_form=False):
    scope = (BookingRequest.id == request_id, BookingRequest.organization_id == host.organization_id)
    prop = lock_property(db, host.organization_id, select(BookingRequest.property_id).where(*scope).scalar_subquery())
    if prop is None:
        raise HTTPException(404, "Booking request not found")
    booking = db.scalar(select(BookingRequest).where(*scope).with_for_update())
    if booking is None:
        raise HTTPException(404, "Booking request not found")
    return decide_request(db, host, prop, booking, decision, include_form)


@router.post("/booking-requests/{request_id}/accept")
def accept(request_id: str, body: ApprovalInput, db=Depends(get_db), host=Depends(get_current_owner)):
    return _decide(request_id, db, host, "accepted", body.include_check_in_form)


@router.post("/booking-requests/{request_id}/decline")
def decline(request_id: str, body: DecisionInput, db=Depends(get_db), host=Depends(get_current_owner)):
    return _decide(request_id, db, host, "declined")
