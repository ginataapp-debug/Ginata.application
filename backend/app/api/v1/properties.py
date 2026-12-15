import re
from datetime import date, datetime, timedelta, timezone
from html import escape
from itertools import count
from typing import List, Optional
from urllib.parse import urlsplit
from fastapi import APIRouter, Depends, File, Header, HTTPException, Query, UploadFile, status
from fastapi.responses import HTMLResponse, Response
from icalendar import Calendar, Event
from pydantic import BaseModel
from sqlalchemy.orm import Session
from sqlalchemy import select

from backend.app.core.config import settings
from backend.app.core.database import get_db
from backend.app.api.deps import get_current_org_id, get_current_host
from backend.app.services.reservation_service import check_booking_conflicts
from backend.app.services.direct_booking import arrival_cutoff, eligible_unit, price, utc_now
from backend.app.models.models import (
    Property,
    PropertyUnit,
    Reservation,
    ExternalCalendarBlock,
    Organization,
    StorageAsset,
)
from backend.app.services.public_listing import listing_url, signed_property, public_details
from backend.app.services.inventory_lock import lock_property
from backend.app.models.booking import CalendarBlockRelease
from backend.app.services.ical_service import block_response, sync_property
from backend.app.services.storage_service import (
    MAX_IMAGE_BYTES,
    delete_image,
    store_image,
)
from backend.app.services.subscription_service import (
    check_property_limit,
    check_storage_limit,
    require_feature,
)
import secrets
from backend.app.schemas.schemas import (
    PropertyResponse,
    PropertyCreate,
    PropertyUpdate,
    PropertyCalendarResponse,
    CalendarReservationSlot,
    PropertyUnitResponse,
    GalleryReorderRequest,
    GalleryCoverRequest,
)
from backend.app.services.audit_service import log_audit_event

router = APIRouter(prefix="/properties", tags=["Properties"])

PROPERTY_TYPES = (
    "villa",
    "apartment",
    "townhouse",
    "cottage",
    "bungalow",
    "penthouse",
    "studio",
    "guesthouse",
    "hotel",
    "other",
)
PROPERTY_STATUSES = ("active", "inactive", "archived", "maintenance")


def _validate_property_fields(property_type: Optional[str], status_value: Optional[str]) -> None:
    if property_type is not None and property_type not in PROPERTY_TYPES:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Property type must be one of: {', '.join(PROPERTY_TYPES)}.",
        )
    if status_value is not None and status_value not in PROPERTY_STATUSES:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Property status must be one of: {', '.join(PROPERTY_STATUSES)}.",
        )


def _property_slug_exists(db: Session, org_id: str, slug: str, property_id: Optional[str] = None) -> bool:
    query = select(Property.id).where(Property.organization_id == org_id, Property.slug == slug)
    if property_id is not None:
        query = query.where(Property.id != property_id)
    return db.scalar(query) is not None


def _check_property_slug(db: Session, org_id: str, slug: str, property_id: Optional[str] = None) -> None:
    if _property_slug_exists(db, org_id, slug, property_id):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="This organization already has a property with that slug.",
        )


def _generate_property_slug(db: Session, org_id: str, name: str) -> str:
    base = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-") or "property"
    for index in count(1):
        suffix = "" if index == 1 else f"-{index}"
        slug = base[:255 - len(suffix)].rstrip("-") + suffix
        if not _property_slug_exists(db, org_id, slug):
            return slug


def _gallery(prop: Property) -> List[str]:
    return list(prop.gallery_urls or [])


@router.get("/{property_id}/share-link")
def share_listing(property_id: str, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    prop = db.scalar(select(Property).where(Property.id == property_id, Property.organization_id == org_id))
    if prop is None or prop.status != "active":
        raise HTTPException(404, "Active property not found")
    return {"url": listing_url(prop.id)}

@router.get("/{property_id}/listing/{signature}", response_class=HTMLResponse)
def guest_listing(
    property_id: str,
    signature: str,
    check_in: Optional[date] = None,
    check_out: Optional[date] = None,
    guests: Optional[int] = Query(default=None, ge=1, le=1000),
    db: Session = Depends(get_db),
):
    prop = signed_property(db, property_id, signature)

    availability_checked = any(value is not None for value in (check_in, check_out, guests))
    availability = ""
    if availability_checked:
        if check_in is None or check_out is None or guests is None or not timedelta(days=1) <= check_out - check_in <= timedelta(days=365):
            availability = "Choose a guest count and a stay between 1 and 365 nights."
        elif arrival_cutoff(check_in) <= utc_now():
            availability = "Choose a future arrival. Check-in closes at 3 pm Nairobi time."
        else:
            nights = (check_out - check_in).days
            try:
                eligible_unit(db, prop, check_in, check_out, guests)
                total = price(prop, nights)["total"]
            except HTTPException as exc:
                if exc.status_code != 409:
                    raise
                availability = escape(exc.detail) + "."
            else:
                duration = "1 night" if nights == 1 else f"{nights} nights"
                availability = (
                    f"These dates are currently available. Estimated total for {duration} "
                    f"including cleaning and tax is {escape(prop.currency)} {total:,.2f}. "
                    "Contact the host to book."
                )
    location = ", ".join(filter(None, (prop.city, prop.country)))
    title, place = escape(prop.name), escape(location)
    nightly = escape(f"{prop.currency} {prop.default_nightly_rate:,.2f}")
    cleaning = escape(f"{prop.currency} {prop.cleaning_fee:,.2f}")
    description = f"{place} · {nightly} per night"
    public_description = escape((prop.description or "").strip())
    about = f'<p class="description">{public_description}</p>' if public_description else ""
    details = public_details(db, prop)
    today = date.fromisoformat(details["today"])
    photos = details["photos"]
    cover = photos[0] if photos else ""
    if cover.startswith("/stay-media/"):
        cover = settings.PUBLIC_LISTING_BASE_URL + cover
    gallery = "".join(f'<img loading="lazy" src="{escape(src)}" alt="Photo {i}" referrerpolicy="no-referrer">'
                      for i, src in enumerate(photos[1:], 2))
    amenities = escape(" · ".join(details["amenities"]))
    rules = escape(details["house_rules"])
    cover_meta = cover_image = ""
    if cover.startswith(f"{settings.API_V1_STR}/media/") or cover.startswith("/uploads/"):
        cover = settings.PUBLIC_API_BASE_URL + cover
    if settings.PUBLIC_LISTING_BASE_URL and cover.startswith(f"{settings.PUBLIC_API_BASE_URL}{settings.API_V1_STR}/media/"):
        key = urlsplit(cover).path.rsplit("/", 1)[-1]
        cover = f"{settings.PUBLIC_LISTING_BASE_URL}/stay-media/{key}"
    if cover.startswith("https://"):
        url = escape(cover, quote=True)
        cover_meta = f'<meta property="og:image" content="{url}"><meta name="twitter:card" content="summary_large_image">'
        cover_image = f'<img src="{url}" alt="Main photo of {title}" referrerpolicy="no-referrer">'

    result = f'<p role="status">{availability}</p>' if availability else ""
    headers = {"Cache-Control": "private, no-store", "Referrer-Policy": "no-referrer",
               "X-Content-Type-Options": "nosniff",
               "Content-Security-Policy": "default-src 'none'; img-src https:; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'"}
    if not availability_checked:
        headers["X-Ginata-Edge-Cache"] = "listing"
    return HTMLResponse(f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow"><meta property="og:type" content="website">
<meta property="og:title" content="{title}"><meta property="og:description" content="{description}">
{cover_meta}<title>{title} | Ginata</title><style>
*{{box-sizing:border-box}}body{{margin:0;background:#edf2ed;color:#142c23;font:16px/1.5 system-ui,sans-serif}}
main{{max-width:48rem;margin:clamp(0px,4vw,48px) auto;background:#fff;border-radius:20px;overflow:hidden}}
img{{display:block;width:100%;max-height:420px;object-fit:cover}}article{{padding:clamp(22px,5vw,44px)}}
h1{{font:600 clamp(30px,5vw,48px)/1.1 Georgia,serif;margin:0 0 8px}}p{{margin:0 0 12px}}
dl{{display:flex;flex-wrap:wrap;gap:18px 44px;padding:20px 0;margin:20px 0;border-block:1px solid #dce5dc}}
dt{{color:#3f6554;font-size:14px}}dd{{margin:4px 0 0;font-weight:650}}
.description{{white-space:pre-line}}form{{display:flex;flex-wrap:wrap;gap:12px;align-items:end;margin-bottom:16px}}
article{{overflow-wrap:anywhere}}label{{display:grid;gap:4px;flex:1 1 9rem;min-width:0}}
[role=status]{{padding:16px;background:#124638;color:white;border-radius:12px}}
input,button{{min-width:0;min-height:46px;font:inherit;padding:8px;border:1px solid #567362;border-radius:6px}}
button{{flex:1 1 10rem;background:#124638;color:white;cursor:pointer}}</style></head>
<body><main>{cover_image}<article><small>{escape(details["host_name"])}</small><h1>{title}</h1><p>{place}</p><dl>
<div><dt>Nightly rate</dt><dd>{nightly}</dd></div><div><dt>Cleaning fee</dt><dd>{cleaning}</dd></div></dl>
{about}<p>{amenities}</p><p class="description">{rules}</p>
<div style="display:flex;overflow:auto;gap:8px">{gallery}</div>
<h2>Check availability</h2><form method="get">
<label>Check-in<input type="date" name="check_in" min="{today}" required value="{check_in or ''}"></label>
<label>Check-out<input type="date" name="check_out" min="{today + timedelta(days=1)}" required value="{check_out or ''}"></label>
<label>Guests<input type="number" name="guests" min="1" max="{details['max_guests'] or 1000}" required value="{guests or 1}"></label>
<button type="submit">Check dates</button></form>
{result}<p>Contact the host who shared this listing to book your stay.</p></article></main></body></html>''', headers=headers)


def _asset_key_from_url(image_url: str) -> str:
    return (image_url or "").split("?")[0].rstrip("/").rsplit("/", 1)[-1]

@router.get("", response_model=List[PropertyResponse])
def list_properties(
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    props = db.execute(
        select(Property).where(Property.organization_id == org_id)
    ).scalars().all()
    return props

class CalendarHold(BaseModel):
    start_date: date
    end_date: date


def calendar_owner(host=Depends(get_current_host)):
    if host.role != "owner":
        raise HTTPException(403, "Only the owner can change calendar blocks.")
    return host.organization_id


@router.post("/{property_id}/blocks", status_code=201)
def block_dates(property_id: str, dates: CalendarHold, db: Session = Depends(get_db),
                org_id: str = Depends(calendar_owner)):
    prop = lock_property(db, org_id, property_id)
    if not prop:
        raise HTTPException(404, "Property not found")
    if check_booking_conflicts(db, org_id, property_id, dates.start_date, dates.end_date):
        raise HTTPException(409, "These nights already include a stay or a calendar block.")
    block = ExternalCalendarBlock(
        organization_id=org_id, property_id=property_id, source="manual",
        uid=secrets.token_hex(16), summary="Blocked by host",
        start_date=dates.start_date, end_date=dates.end_date,
    )
    db.add(block)
    db.commit()
    return block_response(block)


def _manual_block(db, org_id, property_id, block_id):
    return db.scalar(select(ExternalCalendarBlock).where(
        ExternalCalendarBlock.id == block_id, ExternalCalendarBlock.source == "manual",
        ExternalCalendarBlock.organization_id == org_id,
        ExternalCalendarBlock.property_id == property_id,
    ).with_for_update())


@router.delete("/{property_id}/blocks/{block_id}")
def unblock_dates(property_id: str, block_id: str, db: Session = Depends(get_db),
                  org_id: str = Depends(calendar_owner)):
    if lock_property(db, org_id, property_id) is None:
        raise HTTPException(404, "Property not found")
    block = _manual_block(db, org_id, property_id, block_id)
    if block is None:
        raise HTTPException(404, "Host block not found")
    db.delete(block)
    db.commit()
    return {"removed": True}


class CalendarRelease(CalendarHold):
    expected_start_date: date
    expected_end_date: date


@router.post("/{property_id}/blocks/{block_id}/release")
def release_dates(
    property_id: str, block_id: str, dates: CalendarRelease,
    idempotency_key: str = Header(min_length=1, max_length=128),
    db: Session = Depends(get_db), org_id: str = Depends(calendar_owner),
):
    if lock_property(db, org_id, property_id) is None:
        raise HTTPException(404, "Property not found")
    if not settings.booking_schema_ready:
        raise HTTPException(404, "Partial release unavailable")
    payload = dates.model_dump(mode="json")
    prior = db.get(CalendarBlockRelease, (property_id, idempotency_key))
    if prior is not None:
        if prior.block_id != block_id or prior.payload != payload:
            raise HTTPException(409, "Idempotency key was used for a different release")
        return prior.result

    if not dates.expected_start_date <= dates.start_date < dates.end_date <= dates.expected_end_date:
        raise HTTPException(422, "Release dates must fall within the original block")
    block = _manual_block(db, org_id, property_id, block_id)
    if block is None:
        released = db.scalar(select(CalendarBlockRelease.block_id).where(
            CalendarBlockRelease.property_id == property_id, CalendarBlockRelease.block_id == block_id
        ).limit(1))
        if released:
            raise HTTPException(409, "Calendar block changed. Refresh and try again.")
        raise HTTPException(404, "Host block not found")
    if (block.start_date, block.end_date) != (dates.expected_start_date, dates.expected_end_date):
        raise HTTPException(409, "Calendar block changed. Refresh and try again.")

    remaining = []
    if dates.start_date > block.start_date:
        remaining.append(block)
        if dates.end_date < block.end_date:
            right = ExternalCalendarBlock(
                organization_id=org_id, property_id=property_id, source="manual",
                uid=secrets.token_hex(16), summary=block.summary,
                start_date=dates.end_date, end_date=block.end_date,
            )
            db.add(right)
            remaining.append(right)
        block.end_date = dates.start_date
    elif dates.end_date < block.end_date:
        block.start_date = dates.end_date
        remaining.append(block)
    else:
        db.delete(block)

    db.flush()
    result = {"remaining_blocks": [
        {**block_response(item), "start_date": item.start_date.isoformat(), "end_date": item.end_date.isoformat()}
        for item in remaining
    ]}
    db.add(CalendarBlockRelease(property_id=property_id, key=idempotency_key, block_id=block_id, payload=payload, result=result))
    db.commit()
    return result


@router.get("/external-blocks")
def list_external_blocks(start: Optional[date] = None, end: Optional[date] = None, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    query = select(ExternalCalendarBlock).where(ExternalCalendarBlock.organization_id == org_id)
    if start:
        query = query.where(ExternalCalendarBlock.end_date > start)
    if end:
        query = query.where(ExternalCalendarBlock.start_date < end)
    return [block_response(b) for b in db.scalars(query)]


@router.get("/{property_id}", response_model=PropertyResponse)
def get_property(
    property_id: str,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    prop = db.execute(
        select(Property).where(Property.id == property_id, Property.organization_id == org_id)
    ).scalar_one_or_none()
    if not prop:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")
    return prop

def _sync_generated_unit(prop: Property, unit: PropertyUnit) -> None:
    unit.max_guests = prop.max_guests if prop.max_guests is not None else 4
    unit.bedrooms = prop.bedrooms if prop.bedrooms is not None else 2
    unit.bathrooms = prop.bathrooms if prop.bathrooms is not None else 2


@router.post("", response_model=PropertyResponse, status_code=status.HTTP_201_CREATED)
def create_property(
    prop_in: PropertyCreate,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    db.scalar(select(Organization).where(Organization.id == org_id).with_for_update())
    _validate_property_fields(prop_in.property_type, prop_in.status)
    if prop_in.status == "active":
        check_property_limit(db, org_id)
    slug = (prop_in.slug or "").strip()
    if slug:
        _check_property_slug(db, org_id, slug)
    else:
        slug = _generate_property_slug(db, org_id, prop_in.name)

    prop = Property(
        organization_id=org_id,
        name=prop_in.name,
        slug=slug,
        address=prop_in.address,
        city=prop_in.city,
        country=prop_in.country or "Kenya",
        property_type=prop_in.property_type,
        status=prop_in.status,
        default_nightly_rate=prop_in.default_nightly_rate,
        currency=prop_in.currency or "KES",
        cleaning_fee=prop_in.cleaning_fee,
        tax_rate=prop_in.tax_rate,
        image_url=prop_in.image_url
    )
    for field in ("description", "house_rules", "amenities", "gallery_urls", "bedrooms", "bathrooms", "max_guests", "airbnb_ical_url", "booking_com_ical_url"):
        setattr(prop, field, getattr(prop_in, field))
    db.add(prop)
    db.flush()

    if prop_in.units:
        for u in prop_in.units:
            unit = PropertyUnit(
                property_id=prop.id,
                name=u.name,
                max_guests=u.max_guests,
                bedrooms=u.bedrooms,
                bathrooms=u.bathrooms,
                status=u.status
            )
            db.add(unit)
    else:
        unit = PropertyUnit(
            property_id=prop.id,
            name="Main Residence",
            is_generated=True,
        )
        _sync_generated_unit(prop, unit)
        db.add(unit)

    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="property",
        entity_id=prop.id,
        action="created_property",
        actor_name="Host",
        details={"name": prop.name, "city": prop.city}
    )

    db.commit()
    db.refresh(prop)
    return prop

@router.patch("/{property_id}", response_model=PropertyResponse)
def update_property(
    property_id: str,
    prop_in: PropertyUpdate,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    if prop_in.slug is not None or prop_in.status == "active":
        db.scalar(select(Organization).where(Organization.id == org_id).with_for_update())
    prop = lock_property(db, org_id, property_id)
    if not prop:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")

    _validate_property_fields(prop_in.property_type, prop_in.status)
    if prop_in.status == "active" and prop.status != "active":
        check_property_limit(db, org_id)

    if prop_in.name is not None:
        prop.name = prop_in.name
    if prop_in.slug is not None:
        _check_property_slug(db, org_id, prop_in.slug, property_id)
        prop.slug = prop_in.slug
    if "address" in prop_in.model_fields_set:
        prop.address = prop_in.address
    if "city" in prop_in.model_fields_set:
        prop.city = prop_in.city
    if prop_in.country is not None:
        prop.country = prop_in.country
    if prop_in.property_type is not None:
        prop.property_type = prop_in.property_type
    if prop_in.status is not None:
        prop.status = prop_in.status
    if prop_in.default_nightly_rate is not None:
        prop.default_nightly_rate = prop_in.default_nightly_rate
    if prop_in.currency is not None:
        prop.currency = prop_in.currency
    if prop_in.cleaning_fee is not None:
        prop.cleaning_fee = prop_in.cleaning_fee
    if prop_in.tax_rate is not None:
        prop.tax_rate = prop_in.tax_rate
    if prop_in.image_url is not None:
        prop.image_url = prop_in.image_url
    for field in ("description", "house_rules", "amenities", "gallery_urls", "bedrooms", "bathrooms", "max_guests", "airbnb_ical_url", "booking_com_ical_url"):
        if field in prop_in.model_fields_set:
            setattr(prop, field, getattr(prop_in, field))
    if prop_in.model_fields_set & {"max_guests", "bedrooms", "bathrooms"}:
        for unit in prop.units:
            if unit.is_generated:
                _sync_generated_unit(prop, unit)

    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="property",
        entity_id=prop.id,
        action="updated_property",
        actor_name="Host",
        details={"name": prop.name}
    )

    db.commit()
    db.refresh(prop)
    return prop

@router.delete("/{property_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_property(
    property_id: str,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    prop = lock_property(db, org_id, property_id)
    if not prop:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")

    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="property",
        entity_id=prop.id,
        action="deleted_property",
        actor_name="Host",
        details={"name": prop.name}
    )

    db.delete(prop)
    db.commit()
    return None

@router.get("/{property_id}/calendar", response_model=PropertyCalendarResponse)
def get_property_calendar(
    property_id: str,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    prop = db.execute(
        select(Property).where(
            Property.id == property_id,
            Property.organization_id == org_id
        )
    ).scalar_one_or_none()
    if not prop:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")

    reservations = db.execute(
        select(Reservation).where(
            Reservation.property_id == property_id,
            Reservation.organization_id == org_id,
            Reservation.reservation_status != "cancelled"
        ).order_by(Reservation.check_in_date.asc())
    ).scalars().all()

    slots = []
    for res in reservations:
        guest_name = f"{res.primary_guest.first_name} {res.primary_guest.last_name}" if res.primary_guest else "Direct Guest"
        slots.append(CalendarReservationSlot(
            reservation_id=res.id,
            property_id=res.property_id,
            unit_id=res.unit_id,
            guest_name=guest_name,
            booking_source=res.booking_source,
            reservation_status=res.reservation_status,
            check_in_date=res.check_in_date,
            check_out_date=res.check_out_date,
            has_conflict=res.has_conflict,
            total_amount=res.total_amount,
            currency=res.currency
        ))

    return PropertyCalendarResponse(
        property_id=prop.id,
        property_name=prop.name,
        units=[PropertyUnitResponse.model_validate(u) for u in prop.units],
        slots=slots,
        external_blocks=[block_response(b) for b in db.scalars(select(ExternalCalendarBlock).where(ExternalCalendarBlock.organization_id == org_id, ExternalCalendarBlock.property_id == prop.id))]
    )

# --- iCal Calendar Sync (Airbnb, Booking.com, and Export Feed) ---
@router.get("/{property_id}/feed.ics")
def export_property_ical_feed(
    property_id: str,
    token: Optional[str] = None,
    db: Session = Depends(get_db)
):
    """Generates standard iCalendar (.ics) feed of confirmed stays for Airbnb/Booking.com export."""
    prop = db.execute(select(Property).where(Property.id == property_id)).scalar_one_or_none()
    if not prop or not token or not secrets.compare_digest(token, prop.ical_feed_token):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")

    reservations = db.execute(
        select(Reservation).where(
            Reservation.property_id == property_id,
            Reservation.reservation_status.in_(["confirmed", "checked_in"])
        )
    ).scalars().all()

    calendar = Calendar()
    calendar.add("prodid", "-//Ginata Property Management//Calendar//EN")
    calendar.add("version", "2.0")
    calendar.add("calscale", "GREGORIAN")
    calendar.add("method", "PUBLISH")
    calendar.add("x-wr-calname", f"Ginata - {prop.name}")
    for reservation in reservations:
        event = Event()
        event.add("uid", f"{reservation.id}@ginata.co.ke")
        event.add("dtstamp", reservation.created_at.replace(tzinfo=timezone.utc))
        event.add("dtstart", reservation.check_in_date)
        event.add("dtend", reservation.check_out_date)
        event.add("summary", f"Reserved ({reservation.booking_source.upper()})")
        event.add("description", f"Ref: {reservation.booking_reference or 'Direct'}")
        event.add("status", "CONFIRMED")
        calendar.add_component(event)

    holds = db.scalars(select(ExternalCalendarBlock).where(
        ExternalCalendarBlock.property_id == property_id,
        ExternalCalendarBlock.organization_id == prop.organization_id,
        ExternalCalendarBlock.source == "manual",
    ))
    stamp = datetime.now(timezone.utc)
    for hold in holds:
        event = Event()
        event.add("uid", f"{hold.uid}@ginata.co.ke")
        event.add("dtstamp", stamp)
        event.add("dtstart", hold.start_date)
        event.add("dtend", hold.end_date)
        event.add("summary", "Unavailable")
        event.add("status", "CONFIRMED")
        calendar.add_component(event)

    return Response(calendar.to_ical(), media_type="text/calendar")


@router.post("/{property_id}/sync-channels")
def sync_property_channels(
    property_id: str,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    """Triggers live synchronization of external Airbnb and Booking.com iCal calendar feeds."""
    prop = db.execute(select(Property).where(Property.id == property_id, Property.organization_id == org_id)).scalar_one_or_none()
    if not prop:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")

    require_feature(db, org_id, "ical_sync")
    return sync_property(db, prop)


# --- Property Inventory Tracking ---
from backend.app.models.models import PropertyInventoryItem
from backend.app.schemas.schemas import (
    PropertyInventoryItemResponse, PropertyInventoryItemCreate, PropertyInventoryItemUpdate
)

@router.get("/{property_id}/inventory", response_model=List[PropertyInventoryItemResponse])
def list_property_inventory(
    property_id: str,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    items = db.execute(
        select(PropertyInventoryItem).where(
            PropertyInventoryItem.property_id == property_id,
            PropertyInventoryItem.organization_id == org_id
        ).order_by(PropertyInventoryItem.room_location.asc(), PropertyInventoryItem.name.asc())
    ).scalars().all()
    return items


@router.post("/{property_id}/inventory", response_model=PropertyInventoryItemResponse, status_code=status.HTTP_201_CREATED)
def create_property_inventory_item(
    property_id: str,
    item_in: PropertyInventoryItemCreate,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    get_property(property_id, db, org_id)
    item = PropertyInventoryItem(
        organization_id=org_id,
        property_id=property_id,
        name=item_in.name,
        category=item_in.category,
        quantity=item_in.quantity,
        condition=item_in.condition,
        room_location=item_in.room_location,
        replacement_cost_kes=item_in.replacement_cost_kes,
        notes=item_in.notes
    )
    db.add(item)
    db.commit()
    db.refresh(item)
    return item


@router.patch("/{property_id}/inventory/{item_id}", response_model=PropertyInventoryItemResponse)
def update_property_inventory_item(
    property_id: str,
    item_id: str,
    item_in: PropertyInventoryItemUpdate,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    item = db.execute(
        select(PropertyInventoryItem).where(
            PropertyInventoryItem.id == item_id,
            PropertyInventoryItem.property_id == property_id,
            PropertyInventoryItem.organization_id == org_id
        )
    ).scalar_one_or_none()
    if not item:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Inventory item not found")

    if item_in.name is not None: item.name = item_in.name
    if item_in.category is not None: item.category = item_in.category
    if item_in.quantity is not None: item.quantity = item_in.quantity
    if item_in.condition is not None: item.condition = item_in.condition
    if item_in.room_location is not None: item.room_location = item_in.room_location
    if item_in.replacement_cost_kes is not None: item.replacement_cost_kes = item_in.replacement_cost_kes
    if item_in.notes is not None: item.notes = item_in.notes

    item.last_inspected_at = datetime.now(timezone.utc).replace(tzinfo=None)

    db.commit()
    db.refresh(item)
    return item


@router.delete("/{property_id}/inventory/{item_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_property_inventory_item(
    property_id: str,
    item_id: str,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id)
):
    item = db.execute(
        select(PropertyInventoryItem).where(
            PropertyInventoryItem.id == item_id,
            PropertyInventoryItem.property_id == property_id,
            PropertyInventoryItem.organization_id == org_id
        )
    ).scalar_one_or_none()
    if not item:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Inventory item not found")

    db.delete(item)
    db.commit()
    return None

# --- Property Gallery (persistent storage, cover photo, ordering) ---
@router.post("/{property_id}/gallery", status_code=status.HTTP_201_CREATED)
def upload_property_gallery_image(
    property_id: str,
    file: UploadFile = File(...),
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Upload a gallery image for a property, tracking ownership and storage usage."""
    prop = db.execute(
        select(Property).where(Property.id == property_id, Property.organization_id == org_id)
    ).scalar_one_or_none()
    if not prop:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")
    try:
        data = file.file.read(MAX_IMAGE_BYTES + 1)
    finally:
        file.file.close()
    check_storage_limit(db, org_id, len(data))
    key, url = store_image(data, org_id)
    db.add(
        StorageAsset(
            key=key,
            organization_id=org_id,
            asset_kind="property_image",
            size_bytes=len(data),
            is_public=True,
        )
    )
    urls = _gallery(prop)
    if url not in urls:
        urls.append(url)
    prop.gallery_urls = urls
    if not prop.image_url:
        prop.image_url = url
    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="property",
        entity_id=prop.id,
        action="uploaded_gallery_image",
        actor_name="Host",
        details={"filename": key},
    )
    db.commit()
    db.refresh(prop)
    return {
        "success": True,
        "filename": key,
        "url": url,
        "cover_url": prop.image_url,
        "gallery_urls": _gallery(prop),
    }


@router.delete("/{property_id}/gallery")
def delete_property_gallery_image(
    property_id: str,
    image_url: str,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Remove a gallery image. Files are deleted only when owned by this organisation."""
    prop = db.execute(
        select(Property).where(Property.id == property_id, Property.organization_id == org_id)
    ).scalar_one_or_none()
    if not prop:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")
    urls = _gallery(prop)
    if image_url not in urls:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Image is not in this property's gallery")
    urls.remove(image_url)
    prop.gallery_urls = urls
    if prop.image_url == image_url:
        prop.image_url = urls[0] if urls else None

    key = _asset_key_from_url(image_url)
    asset = db.get(StorageAsset, key)
    if asset is not None and asset.organization_id == org_id:
        db.delete(asset)
        delete_image(key)

    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="property",
        entity_id=prop.id,
        action="deleted_gallery_image",
        actor_name="Host",
        details={"filename": key},
    )
    db.commit()
    db.refresh(prop)
    return {
        "success": True,
        "cover_url": prop.image_url,
        "gallery_urls": _gallery(prop),
    }


@router.post("/{property_id}/gallery/reorder")
def reorder_property_gallery(
    property_id: str,
    req: GalleryReorderRequest,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Persist the host's preferred gallery order."""
    prop = db.execute(
        select(Property).where(Property.id == property_id, Property.organization_id == org_id)
    ).scalar_one_or_none()
    if not prop:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")
    current = _gallery(prop)
    if sorted(req.image_urls) != sorted(current):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="The reordered gallery must contain exactly the property's current images.",
        )
    prop.gallery_urls = list(req.image_urls)
    db.commit()
    db.refresh(prop)
    return {"success": True, "gallery_urls": _gallery(prop)}


@router.post("/{property_id}/gallery/cover")
def set_property_cover_image(
    property_id: str,
    req: GalleryCoverRequest,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Choose which gallery image is used as the property cover."""
    prop = db.execute(
        select(Property).where(Property.id == property_id, Property.organization_id == org_id)
    ).scalar_one_or_none()
    if not prop:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Property not found")
    if req.image_url not in _gallery(prop):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Cover image must be in the property gallery.")
    prop.image_url = req.image_url
    db.commit()
    db.refresh(prop)
    return {"success": True, "cover_url": prop.image_url}
