import re
from datetime import date, datetime, timezone
from pydantic import BaseModel
from itertools import count
from typing import List, Optional
from fastapi import APIRouter, Depends, File, HTTPException, UploadFile, status
from sqlalchemy.orm import Session
from sqlalchemy import select

from backend.app.core.database import get_db
from backend.app.api.deps import get_current_org_id, get_current_host
from backend.app.services.reservation_service import check_booking_conflicts
from backend.app.models.models import (
    Property,
    PropertyUnit,
    Reservation,
    ExternalCalendarBlock,
    Organization,
    StorageAsset,
)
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
    # Serialize with booking creation and date changes on PostgreSQL.
    prop = db.scalar(select(Property).where(
        Property.id == property_id, Property.organization_id == org_id
    ).with_for_update())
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


@router.delete("/{property_id}/blocks/{block_id}")
def unblock_dates(property_id: str, block_id: str, db: Session = Depends(get_db),
                  org_id: str = Depends(calendar_owner)):
    block = db.scalar(select(ExternalCalendarBlock).where(
        ExternalCalendarBlock.id == block_id, ExternalCalendarBlock.source == "manual",
        ExternalCalendarBlock.organization_id == org_id,
        ExternalCalendarBlock.property_id == property_id,
    ).with_for_update())
    if not block:
        raise HTTPException(404, "Host block not found")
    db.delete(block)
    db.commit()
    return {"removed": True}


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
    prop = db.execute(
        select(Property).where(Property.id == property_id, Property.organization_id == org_id).with_for_update()
    ).scalar_one_or_none()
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
    prop = db.execute(
        select(Property).where(Property.id == property_id, Property.organization_id == org_id)
    ).scalar_one_or_none()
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

    from fastapi.responses import PlainTextResponse
    lines = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        f"PRODID:-//Ginata Luxury Estates//{prop.name}//EN",
        "CALSCALE:GREGORIAN",
        "METHOD:PUBLISH",
        f"X-WR-CALNAME:Ginata - {prop.name}",
    ]

    for res in reservations:
        start_str = res.check_in_date.strftime("%Y%m%d")
        end_str = res.check_out_date.strftime("%Y%m%d")
        guest_label = f"Reserved ({res.booking_source.upper()})"
        lines.extend([
            "BEGIN:VEVENT",
            f"UID:{res.id}@ginata.co.ke",
            f"DTSTAMP:{res.created_at.strftime('%Y%m%dT%H%M%SZ')}",
            f"DTSTART;VALUE=DATE:{start_str}",
            f"DTEND;VALUE=DATE:{end_str}",
            f"SUMMARY:{guest_label}",
            f"DESCRIPTION:Ref: {res.booking_reference or 'Direct'}",
            "STATUS:CONFIRMED",
            "END:VEVENT"
        ])

    holds = db.scalars(select(ExternalCalendarBlock).where(
        ExternalCalendarBlock.property_id == property_id,
        ExternalCalendarBlock.organization_id == prop.organization_id,
        ExternalCalendarBlock.source == "manual",
    ))
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    for hold in holds:
        lines.extend([
            "BEGIN:VEVENT", f"UID:{hold.uid}@ginata.co.ke", f"DTSTAMP:{stamp}",
            f"DTSTART;VALUE=DATE:{hold.start_date:%Y%m%d}",
            f"DTEND;VALUE=DATE:{hold.end_date:%Y%m%d}",
            "SUMMARY:Unavailable", "STATUS:CONFIRMED", "END:VEVENT",
        ])
    lines.append("END:VCALENDAR")
    return PlainTextResponse("\r\n".join(lines), media_type="text/calendar")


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
