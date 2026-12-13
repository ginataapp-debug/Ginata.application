import hashlib
import re
import secrets
from html import escape
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, ConfigDict, Field, StringConstraints
from sqlalchemy import select

from backend.app.api.deps import get_current_owner
from backend.app.api.v1.booking import BookingSettingsInput, PRIVATE_HEADERS, PrivateBookingRoute
from backend.app.core.config import settings
from backend.app.core.database import get_db
from backend.app.models.booking import ListingCollection, ListingCollectionMember, ListingSettings
from backend.app.models.models import Organization, Property
from backend.app.services.direct_booking import utc_now
from backend.app.services.inventory_lock import lock_property
from backend.app.services.public_listing import listing_url, public_details, validate_publication

router = APIRouter(tags=["Storefronts"], route_class=PrivateBookingRoute)
web_router = APIRouter(route_class=PrivateBookingRoute)
PropertyId = Annotated[str, StringConstraints(min_length=1, max_length=36)]


def require_storefront():
    if not settings.STOREFRONT_SHARING:
        raise HTTPException(404, "Storefront unavailable")


class CollectionInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    property_ids: list[PropertyId] = Field(min_length=2, max_length=50)
    publish_selected: bool = Field(default=False, strict=True)


@router.get("/properties/{property_id}/storefront-publication")
def publication(property_id: str, db=Depends(get_db), host=Depends(get_current_owner)):
    prop = db.scalar(select(Property.id).where(Property.id == property_id, Property.organization_id == host.organization_id))
    if prop is None:
        raise HTTPException(404, "Property not found")
    record = db.get(ListingSettings, property_id)
    return {"enabled": bool(record and record.storefront_published)}


@router.put("/properties/{property_id}/storefront-publication")
def set_publication(property_id: str, change: BookingSettingsInput, db=Depends(get_db), host=Depends(get_current_owner)):
    prop = lock_property(db, host.organization_id, property_id)
    if prop is None:
        raise HTTPException(404, "Property not found")
    if change.enabled:
        require_storefront()
        validate_publication(db, prop)
    record = db.get(ListingSettings, property_id)
    if record is None:
        record = ListingSettings(property_id=property_id)
        db.add(record)
    record.storefront_published = change.enabled
    if not change.enabled:
        # An old storefront stays revoked if this home is published again.
        member_links = select(ListingCollectionMember.collection_id).where(ListingCollectionMember.property_id == property_id)
        for collection in db.scalars(select(ListingCollection).where(
            ListingCollection.id.in_(member_links), ListingCollection.organization_id == host.organization_id,
            ListingCollection.revoked_at.is_(None),
        ).order_by(ListingCollection.id).with_for_update()):
            collection.revoked_at = utc_now()
    db.commit()
    return {"enabled": change.enabled}


@router.post("/listing-collections", status_code=201)
def create_collection(data: CollectionInput, db=Depends(get_db), host=Depends(get_current_owner)):
    require_storefront()
    if len(set(data.property_ids)) != len(data.property_ids):
        raise HTTPException(422, "Choose each property once")
    for property_id in sorted(data.property_ids):
        prop = lock_property(db, host.organization_id, property_id)
        if prop is None:
            raise HTTPException(404, "Property not found")
        record = db.get(ListingSettings, prop.id)
        if prop.status != "active" or (not data.publish_selected and not (record and record.storefront_published)):
            raise HTTPException(409, "Each property must be active and published for storefront sharing")
        validate_publication(db, prop)
        if data.publish_selected:
            if record is None:
                record = ListingSettings(property_id=prop.id)
                db.add(record)
            record.storefront_published = True
    token = secrets.token_urlsafe(32)
    collection = ListingCollection(
        organization_id=host.organization_id, token_digest=hashlib.sha256(token.encode()).hexdigest(),
    )
    db.add(collection)
    db.flush()
    db.add_all(ListingCollectionMember(collection_id=collection.id, property_id=property_id, position=index)
               for index, property_id in enumerate(data.property_ids))
    base = settings.PUBLIC_LISTING_BASE_URL or settings.PUBLIC_API_BASE_URL
    result = {"id": collection.id, "url": f"{base}/host/{token}"}
    db.commit()
    return result


@router.get("/listing-collections")
def list_collections(db=Depends(get_db), host=Depends(get_current_owner)):
    collections = db.scalars(select(ListingCollection).where(
        ListingCollection.organization_id == host.organization_id,
    ).order_by(ListingCollection.created_at.desc()).limit(100)).all()
    names = {item.id: [] for item in collections}
    query = select(ListingCollectionMember.collection_id, Property.name).join(Property).where(
        ListingCollectionMember.collection_id.in_(names), Property.organization_id == host.organization_id,
    ).order_by(ListingCollectionMember.position)
    for collection_id, name in db.execute(query):
        names[collection_id].append(name)
    return [{
        "id": item.id, "created_at": item.created_at, "revoked": item.revoked_at is not None,
        "property_names": names[item.id],
    } for item in collections]


@router.delete("/listing-collections/{collection_id}")
def revoke_collection(collection_id: str, db=Depends(get_db), host=Depends(get_current_owner)):
    collection = db.scalar(select(ListingCollection).where(
        ListingCollection.id == collection_id, ListingCollection.organization_id == host.organization_id,
    ).with_for_update())
    if collection is None:
        raise HTTPException(404, "Storefront not found")
    if collection.revoked_at is None:
        collection.revoked_at = utc_now()
    db.commit()
    return {"revoked": True}


def _storefront(db, token):
    require_storefront()
    if not re.fullmatch(r"[A-Za-z0-9_-]{43}", token):
        raise HTTPException(404, "Storefront not found")
    query = (
        select(Property)
        .select_from(ListingCollection)
        .join(Organization, ListingCollection.organization_id == Organization.id)
        .join(ListingCollectionMember, ListingCollection.id == ListingCollectionMember.collection_id)
        .join(Property, ListingCollectionMember.property_id == Property.id)
        .join(ListingSettings, Property.id == ListingSettings.property_id)
        .where(
            ListingCollection.token_digest == hashlib.sha256(token.encode()).hexdigest(),
            ListingCollection.revoked_at.is_(None), Organization.is_active.is_(True),
            Property.organization_id == ListingCollection.organization_id,
            Property.status == "active", ListingSettings.storefront_published.is_(True),
        )
        .order_by(ListingCollectionMember.position)
    )
    properties = db.scalars(query).all()
    if not properties:
        raise HTTPException(404, "Storefront not found")
    listings = []
    for prop in properties:
        details = public_details(db, prop)
        card = {key: details[key] for key in ("name", "location", "description", "photos", "max_guests")}
        listings.append({**card, "url": listing_url(prop.id)})
    return {"name": properties[0].organization.name, "listings": listings}


@router.get("/listing-collections/public/{token}")
def public_collection(token: str, db=Depends(get_db)):
    return _storefront(db, token)


@web_router.get("/host/{token}", response_class=HTMLResponse)
def storefront_page(token: str, db=Depends(get_db)):
    data = _storefront(db, token)
    title = escape(data["name"])
    cards = []
    for item in data["listings"]:
        name, location = escape(item["name"]), escape(item["location"])
        description, url = escape(item["description"]), escape(item["url"], quote=True)
        image = ""
        if item["photos"]:
            source = escape(item["photos"][0], quote=True)
            image = f'<img src="{source}" alt="" loading="lazy" referrerpolicy="no-referrer">'
        cards.append(f'<article>{image}<div><h2><a href="{url}">{name}</a></h2><p>{location}</p><p>{description}</p></div></article>')
    return HTMLResponse(
        f"""<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport"
        content="width=device-width,initial-scale=1"><meta name="robots" content="noindex,nofollow">
        <title>{title}</title><style>
        *{{box-sizing:border-box}} body{{margin:0;background:#f4f5ef;color:#20332a;font:1rem/1.5 system-ui,sans-serif}}
        main{{max-width:70rem;margin:auto;padding:clamp(1rem,4vw,3rem)}}
        h1{{font:600 clamp(2rem,6vw,4rem)/1.05 Georgia,serif;margin:.5em 0}}
        section{{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,19rem),1fr));gap:1.25rem}}
        article{{min-width:0;overflow:hidden;border-radius:.75rem;background:white;border:1px solid #dbe3d9}}
        article div{{padding:1.25rem}} article h2{{font-size:1.25rem;margin:0}}
        article p{{overflow-wrap:anywhere}} img{{width:100%;aspect-ratio:3/2;object-fit:cover;display:block}}
        a{{color:#1b543c}} a:focus-visible{{outline:3px solid #896831;outline-offset:.25rem}}
        </style></head><body><main><h1>{title}</h1><section aria-label="Homes">{"".join(cards)}</section></main></body></html>""",
        headers={**PRIVATE_HEADERS, "Content-Security-Policy": (
            "default-src 'none'; img-src 'self' https:; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'"
        )},
    )
