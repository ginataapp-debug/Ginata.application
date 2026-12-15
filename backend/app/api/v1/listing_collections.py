import hashlib
import re
import secrets
from datetime import date, datetime
from decimal import Decimal
from html import escape
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, ConfigDict, Field, StringConstraints
from sqlalchemy import select, update
from sqlalchemy.orm import selectinload

from backend.app.api.deps import get_current_owner
from backend.app.api.v1.booking import BookingSettingsInput, PRIVATE_HEADERS, PrivateBookingRoute
from backend.app.core.config import settings
from backend.app.core.database import get_db
from backend.app.models.booking import ListingCollection, ListingCollectionMember, ListingSettings
from backend.app.models.models import Organization, Property
from backend.app.services.direct_booking import arrival_cutoff, utc_now, eligible_unit
from backend.app.services.ical_service import PROPERTY_TIMEZONE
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
    property_ids: list[PropertyId] | None = Field(default=None, min_length=2, max_length=50)
    all_active_digest: str | None = Field(default=None, pattern=r"^[0-9a-f]{64}$")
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
    # For an entire portfolio the client sends a fingerprint of the reviewed IDs.
    # Re-read under the owner's scope so a stale list cannot publish an unseen home.
    ids = data.property_ids
    scope = [Property.organization_id == host.organization_id]
    if data.all_active_digest is not None:
        if ids is not None or not data.publish_selected:
            raise HTTPException(422, "Confirm publication of all active homes")
        scope.append(Property.status == "active")
    else:
        if ids is None or len(set(ids)) != len(ids):
            raise HTTPException(422, "Choose each property once")
        scope.append(Property.id.in_(ids))
    if db.get_bind().dialect.name == "sqlite":
        db.execute(update(Property).where(*scope).values(updated_at=Property.updated_at))
    properties = db.scalars(
        select(Property).where(*scope).order_by(Property.id).with_for_update()
        .options(selectinload(Property.units)).execution_options(populate_existing=True)
    ).all()
    if ids is None:
        ids = [prop.id for prop in properties]
        digest = hashlib.sha256("\n".join(ids).encode()).hexdigest()
        if not ids or digest != data.all_active_digest:
            raise HTTPException(409, "Your active homes changed. Reload and confirm the list again.")
        ids = [prop.id for prop in sorted(properties, key=lambda item: item.name.casefold())]
    elif len(properties) != len(ids):
        raise HTTPException(404, "Property not found")
    records = {row.property_id: row for row in db.scalars(
        select(ListingSettings).where(ListingSettings.property_id.in_(ids))
    )}
    for prop in properties:
        record = records.get(prop.id)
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
               for index, property_id in enumerate(ids))
    base = settings.PUBLIC_LISTING_BASE_URL or settings.PUBLIC_API_BASE_URL
    result = {"id": collection.id, "url": f"{base}/host/{token}"}
    db.commit()
    return result


@router.get("/listing-collections")
def list_collections(db=Depends(get_db), host=Depends(get_current_owner)):
    collections = db.scalars(select(ListingCollection).where(
        ListingCollection.organization_id == host.organization_id,
        ListingCollection.revoked_at.is_(None),
    ).order_by(ListingCollection.created_at.desc())).all()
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


def _storefront(db, token, *, city="", guests=1, budget=None, arrival=None, departure=None):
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
        .options(selectinload(Property.units))
    )
    properties = db.scalars(query).all()
    if not properties:
        raise HTTPException(404, "Storefront not found")
    listings = []
    for prop in properties:
        details = public_details(db, prop)
        if city.strip().casefold() not in details["location"].casefold() or guests > details["max_guests"]:
            continue
        if budget is not None and prop.default_nightly_rate > budget:
            continue
        if arrival:
            try:
                eligible_unit(db, prop, arrival, departure, guests)
            except HTTPException as exc:
                if exc.status_code != 409:
                    raise
                continue
        card = {key: details[key] for key in ("name", "location", "description", "photos", "max_guests",
                                              "currency", "nightly_rate", "bedrooms", "bathrooms")}
        listings.append({**card, "url": listing_url(prop.id)})
    org = properties[0].organization
    color = org.brand_color or ""
    return {"name": org.name, "listings": listings,
            "color": color if re.fullmatch("#[0-9a-fA-F]{6}", color) else "#12543e"}


@router.get("/listing-collections/public/{token}")
def public_collection(token: str, db=Depends(get_db)):
    return _storefront(db, token)


@web_router.get("/host/{token}", response_class=HTMLResponse)
def storefront_page(token: str, city: str = Query("", max_length=80), guests: int = Query(1, ge=1, le=1000),
                    budget: str = Query("", max_length=14), check_in: str = Query("", max_length=10),
                    check_out: str = Query("", max_length=10), db=Depends(get_db)):
    today = datetime.now(PROPERTY_TIMEZONE).date()
    warning = ""
    arrival = departure = maximum = None
    try:
        if check_in or check_out:
            arrival, departure = date.fromisoformat(check_in), date.fromisoformat(check_out)
            if arrival < today or not 1 <= (departure - arrival).days <= 365 or arrival_cutoff(arrival) <= utc_now():
                raise ValueError
        if budget:
            if not re.fullmatch(r"[0-9]{1,10}(?:\.[0-9]{1,2})?", budget):
                raise ValueError
            maximum = Decimal(budget)
    except ValueError:
        warning = "Choose both dates for a future stay of 1–365 nights and a valid nightly budget."
        arrival = departure = None
    data = _storefront(db, token, city=city, guests=guests, budget=maximum, arrival=arrival, departure=departure)
    title = escape(data["name"])
    cover_meta = ""
    cards = []
    for item in ([] if warning else data["listings"]):
        name, location = escape(item["name"]), escape(item["location"])
        description, url = escape(item["description"]), escape(item["url"], quote=True)
        if arrival and departure:
            url += f"?from=storefront&amp;check_in={arrival}&amp;check_out={departure}&amp;guests={guests}"
        image = ""
        if item["photos"]:
            photo = item["photos"][0]
            source = escape(photo, quote=True)
            if not cover_meta:
                cover = settings.PUBLIC_LISTING_BASE_URL + photo if photo.startswith("/stay-media/") else photo
                if cover.startswith("https://"):
                    cover_meta = f'<meta property="og:image" content="{escape(cover, quote=True)}">'
            image = f'<img src="{source}" alt="" loading="lazy" referrerpolicy="no-referrer">'
        if not image:
            image = '<div class="placeholder" aria-hidden="true">⌂</div>'
        rate = f'{escape(item["currency"])} {Decimal(item["nightly_rate"]):,.2f}'
        cards.append(f'''<article>{image}<div><small>{location}</small><h2><a href="{url}">{name}</a></h2>
          <p>Up to {item["max_guests"]} guests · {item["bedrooms"] or 0} bedrooms · {item["bathrooms"] or 0} baths</p>
          <p>{description}</p><strong>{rate}</strong> / night</div></article>''')
    empty = warning or "No homes match these filters. Try other dates or a wider budget."
    content = "".join(cards) or f'<p role="status">{empty}</p>'
    return HTMLResponse(
        f"""<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport"
        content="width=device-width,initial-scale=1"><meta name="robots" content="noindex,nofollow">
        {cover_meta}<title>{title} · Find a stay</title><meta property="og:title" content="{title} · Find a stay">
        <meta name="referrer" content="no-referrer"><style>
        *{{box-sizing:border-box}} body{{margin:0;background:#f4f5ef;color:#20332a;font:1rem/1.5 system-ui,sans-serif}}
        main{{max-width:70rem;margin:auto;padding:clamp(1rem,4vw,3rem)}}
        h1{{font:600 clamp(2rem,6vw,4rem)/1.05 Georgia,serif;margin:.5em 0}}
        section{{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,19rem),1fr));gap:1.25rem}}
        article{{min-width:0;overflow:hidden;border-radius:.75rem;background:white;border:1px solid #dbe3d9}}
        article div{{padding:1.25rem}} article h2{{font-size:1.25rem;margin:0}}
        article p{{overflow-wrap:anywhere}} img{{width:100%;aspect-ratio:3/2;object-fit:cover;display:block}}
        a{{color:#1b543c}} a:focus-visible{{outline:3px solid #896831;outline-offset:.25rem}}
        main{{border-top:8px solid {data["color"]};overflow-wrap:anywhere}}
        form{{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,9rem),1fr));gap:.8rem;align-items:end}}
        input,button{{font:inherit;padding:.65rem;border:1px solid #8b9b91;border-radius:.65rem;width:100%;min-width:0;background:white;color:inherit}}
        button,.placeholder{{background:#114333;color:white}}button{{cursor:pointer}}
        .placeholder{{font:4rem Georgia;text-align:center;padding:2rem}}
        article{{position:relative}}h2 a:after{{content:"";position:absolute;inset:0}}
        article:focus-within{{outline:3px solid #896831}}small{{color:#456551}}
        </style></head><body><main><h1>{title}</h1>
        <form method="get">
        <label>Location<input name="city" maxlength="80" value="{escape(city)}" placeholder="All locations"></label>
        <label>Arrival<input type="date" name="check_in" min="{today}" value="{escape(check_in)}"></label>
        <label>Departure<input type="date" name="check_out" min="{today}" value="{escape(check_out)}"></label>
        <label>Guests<input name="guests" type="number" min="1" max="1000" required value="{guests}"></label>
        <label>Max per night<input name="budget" type="number" min="0" step="0.01" value="{escape(budget)}" placeholder="Any price"></label>
        <button>Find homes</button></form>
        <p><a href="?">Clear filters</a> · Nightly rates exclude fees and taxes. Confirm dates on the listing.</p>
        <section aria-label="Homes">{content}</section></main></body></html>""",
        headers={**PRIVATE_HEADERS, "Content-Security-Policy": (
            "default-src 'none'; img-src 'self' https:; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'"
        )},
    )
