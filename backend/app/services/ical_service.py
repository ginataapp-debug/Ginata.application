import http.client
import ipaddress
import socket
import ssl
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo
from urllib.parse import urlsplit

from sqlalchemy import select, or_
from backend.app.core.config import settings
from backend.app.models.models import ExternalCalendarBlock, Property
from backend.app.services.inventory_lock import lock_property
from backend.app.services.subscription_service import get_subscription, PLANS

PROPERTY_TIMEZONE = ZoneInfo("Africa/Nairobi")

MAX_FEED_BYTES = 2 * 1024 * 1024


def validate_feed_url(url):
    parsed = urlsplit(url)
    host = (parsed.hostname or "").lower()
    if parsed.scheme != "https" or parsed.username or parsed.password or parsed.fragment or parsed.port not in (None, 443):
        raise ValueError("Calendar feeds must use HTTPS without credentials")
    if not any(host == domain or host.endswith("." + domain) for domain in ("airbnb.com", "booking.com", "calendar.google.com")):
        raise ValueError("Use a calendar export URL from Airbnb, Booking.com or Google Calendar")
    # SSRF protection: resolve hostname and verify it's not a private/internal IP
    try:
        addresses = list(dict.fromkeys(info[4][0] for info in socket.getaddrinfo(parsed.hostname, 443, type=socket.SOCK_STREAM)))
        if not addresses:
            raise ValueError("Calendar host could not be resolved")
        for ip in addresses:
            ip_obj = ipaddress.ip_address(ip)
            # Block private, loopback, link-local, and reserved addresses
            if (ip_obj.is_private or ip_obj.is_loopback or ip_obj.is_link_local or
                ip_obj.is_reserved or ip_obj.is_multicast or ip_obj.is_unspecified):
                raise ValueError("Calendar host must resolve to a public, global IP address (not private/internal)")
    except (ValueError, OSError):
        raise ValueError("Calendar host could not be resolved or is not a valid public address")
    return parsed


def download_feed(url):
    parsed = validate_feed_url(url)
    addresses = list(dict.fromkeys(info[4][0] for info in socket.getaddrinfo(parsed.hostname, 443, type=socket.SOCK_STREAM)))
    if not addresses or any(not ipaddress.ip_address(ip).is_global for ip in addresses):
        raise ValueError("Calendar host must resolve to a public address")
    connection = http.client.HTTPSConnection(parsed.hostname, timeout=10, context=ssl.create_default_context())
    try:
        sock = socket.create_connection((addresses[0], 443), timeout=8)
        try:
            connection.sock = connection._context.wrap_socket(sock, server_hostname=parsed.hostname)
        except Exception:
            sock.close()
            raise
        connection.request("GET", (parsed.path or "/") + ("?" + parsed.query if parsed.query else ""), headers={"Accept": "text/calendar", "User-Agent": "Ginata Calendar Sync"})
        response = connection.getresponse()
        if response.status != 200:
            raise ValueError(f"Calendar provider returned HTTP {response.status}")
        data = response.read(MAX_FEED_BYTES + 1)
        if len(data) > MAX_FEED_BYTES:
            raise ValueError("Calendar feed exceeds 2MB")
        return data
    finally:
        connection.close()


def parse_feed(data):
    from icalendar import Calendar
    if b"BEGIN:VCALENDAR" not in data or b"END:VCALENDAR" not in data:
        raise ValueError("Provider did not return an iCalendar feed")
    calendar = Calendar.from_ical(data)
    events = {}
    for event in calendar.walk("VEVENT"):
        if str(event.get("STATUS", "")).upper() == "CANCELLED":
            continue
        if event.get("RRULE") or event.get("RDATE"):
            raise ValueError("Recurring calendar events are not supported. Use a booking export feed.")
        uid = str(event.get("UID", ""))
        if not uid or len(uid) > 500 or not event.get("DTSTART"):
            raise ValueError("Calendar event is missing a valid UID or start date")
        start = event.decoded("DTSTART")
        end = event.decoded("DTEND") if event.get("DTEND") else start + timedelta(days=1)
        if isinstance(start, datetime):
            start = (start.astimezone(PROPERTY_TIMEZONE) if start.tzinfo else start).date()
        if isinstance(end, datetime):
            end = (end.astimezone(PROPERTY_TIMEZONE) if end.tzinfo else end).date()
        if not isinstance(start, date) or not isinstance(end, date) or end <= start:
            raise ValueError("Calendar event dates are invalid")
        events[uid] = (start, end, str(event.get("SUMMARY", "Reserved"))[:255])
        if len(events) > 5000:
            raise ValueError("Calendar contains too many events")
    return events


def block_response(block):
    return {
        **{name: getattr(block, name) for name in ("id", "property_id", "source", "start_date", "end_date", "summary")},
        "can_release_partially": settings.booking_schema_ready and block.source == "manual",
    }


def sync_property(db, prop):
    property_id, org_id = prop.id, prop.organization_id
    snapshot = (prop.airbnb_ical_url, prop.booking_com_ical_url, prop.last_synced_at)
    result = {"success": True, "imported": 0, "updated": 0, "removed": 0, "errors": [], "last_synced_at": snapshot[2]}
    # A slow calendar provider should not occupy a pooled database connection.
    # Re-lock and compare the snapshot below before applying external changes.
    if not (db.new or db.dirty or db.deleted):
        db.rollback()
    feeds = {}
    for source, url in zip(("airbnb", "booking_com"), snapshot[:2]):
        try:
            feeds[source] = parse_feed(download_feed(url)) if url else {}
        except (ValueError, OSError, http.client.HTTPException) as exc:
            result["success"] = False
            result["errors"].append({"source": source, "message": str(exc) if isinstance(exc, ValueError) else "Calendar provider could not be reached"})
    prop = lock_property(db, org_id, property_id)
    if prop is None or snapshot != (prop.airbnb_ical_url, prop.booking_com_ical_url, prop.last_synced_at):
        db.rollback()
        result["success"] = False
        result["errors"].append({"source": "calendar", "message": "Calendar changed during sync. Try again."})
        return result

    for source, events in feeds.items():
        current = {b.uid: b for b in db.scalars(select(ExternalCalendarBlock).where(
            ExternalCalendarBlock.organization_id == org_id,
            ExternalCalendarBlock.property_id == property_id,
            ExternalCalendarBlock.source == source,
        ))}
        for uid, (start, end, summary) in events.items():
            block = current.pop(uid, None)
            if block is None:
                db.add(ExternalCalendarBlock(organization_id=prop.organization_id, property_id=prop.id, source=source, uid=uid, start_date=start, end_date=end, summary=summary))
                result["imported"] += 1
            elif (block.start_date, block.end_date, block.summary) != (start, end, summary):
                block.start_date, block.end_date, block.summary = start, end, summary
                result["updated"] += 1
        for block in current.values():
            db.delete(block)
            result["removed"] += 1
    if result["success"]:
        prop.last_synced_at = datetime.now(timezone.utc).replace(tzinfo=None)
        result["last_synced_at"] = prop.last_synced_at
    db.commit()
    return result


def run_due_calendar_syncs(factory):
    from datetime import timezone
    with factory() as db:
        due = db.scalars(select(Property).where(or_(Property.airbnb_ical_url.is_not(None), Property.booking_com_ical_url.is_not(None)), or_(Property.last_synced_at.is_(None), Property.last_synced_at < datetime.now(timezone.utc).replace(tzinfo=None) - timedelta(minutes=15)))).all()
        for prop in due:
            _, plan = get_subscription(db, prop.organization_id)
            if PLANS[plan]["ical_sync"]:
                sync_property(db, prop)
