import hmac
import re
from datetime import datetime
from urllib.parse import urlsplit

from fastapi import HTTPException
from sqlalchemy import select

from backend.app.core.config import settings
from backend.app.models.models import Organization, Property, StorageAsset
from backend.app.services.ical_service import PROPERTY_TIMEZONE
from backend.app.services.reservation_service import booking_capacity


def listing_signature(property_id):
    return hmac.digest(settings.SECRET_KEY.encode(), f"guest-listing:{property_id}".encode(), "sha256").hex()


def listing_url(property_id):
    signature = listing_signature(property_id)
    if settings.PUBLIC_LISTING_BASE_URL:
        return f"{settings.PUBLIC_LISTING_BASE_URL}/stay/{property_id}/{signature}"
    return f"{settings.PUBLIC_API_BASE_URL}{settings.API_V1_STR}/properties/{property_id}/listing/{signature}"


def signed_property(db, property_id, signature):
    if not re.fullmatch(r"[0-9a-f]{64}", signature) or not hmac.compare_digest(signature, listing_signature(property_id)):
        raise HTTPException(404, "Listing not found")
    prop = db.scalar(select(Property).join(Organization).where(
        Property.id == property_id, Property.status == "active", Organization.is_active.is_(True),
    ))
    if prop is None:
        raise HTTPException(404, "Listing not found")
    return prop


def active_units(prop):
    return sorted((unit for unit in prop.units if unit.status == "active"), key=lambda unit: unit.id) if prop.units else [None]


MEDIA_KEY = r"(?:[A-Za-z0-9-]{1,64}_)?[a-f0-9]{32}\.(?:jpg|png|webp|gif)"


def _photo_candidates(prop):
    candidates = {}
    prefix = f"{settings.API_V1_STR}/media/"
    origin = urlsplit(settings.PUBLIC_API_BASE_URL)
    for value in (prop.image_url, *(prop.gallery_urls or [])):
        if not isinstance(value, str) or any(ord(ch) <= 32 for ch in value):
            continue
        try:
            url = urlsplit(value)
            if url.username or url.password or url.query or url.fragment:
                continue
        except ValueError:
            continue
        same_api = (url.scheme, url.netloc) in (("", ""), (origin.scheme, origin.netloc))
        if same_api and url.path.startswith((prefix, "/uploads/")):
            key = url.path.removeprefix(prefix) if url.path.startswith(prefix) else url.path.removeprefix("/uploads/")
            if re.fullmatch(MEDIA_KEY, key):
                candidates[value] = key
        elif url.scheme == "https" and url.hostname and not url.path.startswith(("/uploads/", "/storage/", "/api/")):
            candidates[value] = None

    return candidates


def portfolio_photos(db, properties):
    """Resolve public images in one ownership check, preserving each home's cover order."""
    candidates = {prop.id: _photo_candidates(prop) for prop in properties}
    keys = {key for values in candidates.values() for key in values.values() if key is not None}
    owners = {prop.organization_id for prop in properties}
    allowed = set(db.execute(select(StorageAsset.organization_id, StorageAsset.key).where(
        StorageAsset.key.in_(keys), StorageAsset.organization_id.in_(owners),
        StorageAsset.asset_kind == "property_image", StorageAsset.is_public.is_(True),
    )).tuples()) if keys else set()
    api = settings.PUBLIC_API_BASE_URL
    secure = urlsplit(api).scheme == "https"
    photos = {}
    for prop in properties:
        result = []
        for value, key in candidates[prop.id].items():
            if key is None:
                result.append(value)
            elif (prop.organization_id, key) in allowed:
                if settings.PUBLIC_LISTING_BASE_URL:
                    result.append(f"/stay-media/{key}")
                elif secure:
                    result.append(f"{api}{settings.API_V1_STR}/media/{key}")
        photos[prop.id] = list(dict.fromkeys(result))
    return photos


def public_details(db, prop, *, include_photos=True):
    return {
        "name": prop.name,
        "location": ", ".join(filter(None, (prop.city, prop.country))),
        "host_name": prop.organization.name,
        "description": prop.description or "",
        "photos": portfolio_photos(db, [prop])[prop.id] if include_photos else [],
        "amenities": [item for item in (prop.amenities or []) if isinstance(item, str)],
        "house_rules": prop.house_rules or "",
        "cancellation_policy": "Contact your host for the cancellation policy.",
        "max_guests": max((booking_capacity(prop, unit) or 0 for unit in active_units(prop)), default=0),
        "bedrooms": prop.bedrooms,
        "bathrooms": prop.bathrooms,
        "currency": prop.currency,
        "nightly_rate": f"{prop.default_nightly_rate:.2f}",
        "cleaning_fee": f"{prop.cleaning_fee:.2f}",
        "today": datetime.now(PROPERTY_TIMEZONE).date().isoformat(),
    }


def validate_publication(db, prop):
    public = public_details(db, prop, include_photos=False)
    if (
        prop.status != "active" or not prop.organization.is_active
        or not all(public[key].strip() for key in ("name", "host_name", "location"))
        or public["max_guests"] < 1
        or prop.default_nightly_rate < 0 or prop.cleaning_fee < 0 or prop.tax_rate < 0
    ):
        raise HTTPException(422, "Publish an active listing with a location, guest capacity and valid rates")
