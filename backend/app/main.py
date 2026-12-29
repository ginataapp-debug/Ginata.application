import asyncio
import logging
import os
import re
from contextlib import suppress
from datetime import timezone, datetime, date, timedelta
from decimal import Decimal
import secrets
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from sqlalchemy import inspect as inspect_database
from backend.app.models import booking as booking_models
from backend.app.core.config import settings
from backend.app.services.error_monitor import configure as configure_error_monitor
from backend.app.core.database import engine, Base, SessionLocal
from backend.app.models.models import (
    Organization, Property, PropertyUnit, Guest, Reservation,
    GuestForm, GuestFormSubmission, Invoice, InvoiceLineItem,
    Payment, Receipt, DocumentTemplate
)
from backend.app.api.v1 import (
    auth, properties, reservations, guest_forms, invoices, payments,
    documents, templates, audit, organization, finances, messages, uploads, google_oauth, notifications, account, subscription, operations, daraja, admin, staff
)
from backend.app.api.v1 import booking, listing_collections
from backend.app.services.google_forms_sync_service import run_due_syncs
from backend.app.services import web_push

logger = logging.getLogger("uvicorn.error")

class _PrivateAccessPathFilter(logging.Filter):
    def filter(self, record):
        if isinstance(record.args, tuple) and len(record.args) == 5:
            client, method, path, version, status = record.args
            if isinstance(path, str):
                # Query strings include feed credentials and OAuth codes.
                path = path.partition("?")[0]
                path = re.sub(r"(/(?:public/forms|public/documents|guest-forms/tokens)/)[^/]+",
                              r"\1[redacted]", path)
                path = re.sub(r"(/properties/[^/]+/listing/)[^/?]+(?:\?.*)?", r"\1[redacted]", path)
                path = re.sub(r"(/(?:listing-collections/public|host)/)[^/?]+(?:\?.*)?", r"\1[redacted]", path)
                record.args = (client, method, path, version, status)
        return True


logging.getLogger("uvicorn.access").addFilter(_PrivateAccessPathFilter())


# Initialize FastAPI App
app = FastAPI(
    title=settings.PROJECT_NAME,
    version="1.0.0",
    description="Ginata Property Management Backend - Source of Truth for Confirmed Bookings, Invoices, and Guest Information"
)

configure_error_monitor(app)

# Enable CORS for the production Flutter Web app and local development.
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ALLOWED_ORIGINS,
    allow_origin_regex=settings.CORS_ALLOWED_ORIGIN_REGEX or None,
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Accept", "Authorization", "Content-Type", "Idempotency-Key"],
)

# Ensure uploads directory exists before mounting StaticFiles
settings.UPLOADS_DIR.mkdir(parents=True, exist_ok=True)

# Static and Uploads mounts
app.mount("/static", StaticFiles(directory=str(settings.STATIC_DIR)), name="static")
app.mount("/uploads", StaticFiles(directory=str(settings.UPLOADS_DIR)), name="uploads")

# Include Routers under API v1
api_v1_prefix = settings.API_V1_STR
app.include_router(auth.router, prefix=api_v1_prefix)
app.include_router(account.router, prefix=api_v1_prefix)
app.include_router(subscription.router, prefix=api_v1_prefix)
app.include_router(operations.router, prefix=api_v1_prefix)
app.include_router(staff.router, prefix=api_v1_prefix)
app.include_router(organization.router, prefix=api_v1_prefix)
app.include_router(properties.router, prefix=api_v1_prefix)
app.include_router(booking.router, prefix=api_v1_prefix)
app.include_router(listing_collections.router, prefix=api_v1_prefix)
app.include_router(listing_collections.web_router)
app.include_router(reservations.router, prefix=api_v1_prefix)
app.include_router(google_oauth.router, prefix=api_v1_prefix)
app.include_router(guest_forms.router, prefix=api_v1_prefix)
app.include_router(invoices.router, prefix=api_v1_prefix)
app.include_router(payments.router, prefix=api_v1_prefix)
app.include_router(documents.router, prefix=api_v1_prefix)
app.include_router(templates.router, prefix=api_v1_prefix)
app.include_router(audit.router, prefix=api_v1_prefix)
app.include_router(finances.router, prefix=api_v1_prefix)
app.include_router(messages.router, prefix=api_v1_prefix)
app.include_router(uploads.router, prefix=api_v1_prefix)
app.include_router(notifications.router, prefix=api_v1_prefix)
app.include_router(web_push.router, prefix=api_v1_prefix)
app.include_router(daraja.router, prefix=api_v1_prefix)
app.include_router(admin.router, prefix=api_v1_prefix)


BOOKING_TABLES = frozenset(
    model.__table__ for model in (
        booking_models.CalendarBlockRelease, booking_models.ListingSettings,
        booking_models.BookingQuote, booking_models.BookingRequest,
        booking_models.BookingMailEvent, booking_models.ListingCollection,
        booking_models.ListingCollectionMember,
    )
)


def booking_schema_available(bind):
    if not (settings.DIRECT_BOOKING_ENABLED or settings.STOREFRONT_SHARING or settings.BOOKING_MAIL_ENABLED):
        return False
    try:
        schema = inspect_database(bind)
        for table in BOOKING_TABLES:
            if not schema.has_table(table.name) or not set(table.columns.keys()).issubset(
                column["name"] for column in schema.get_columns(table.name)
            ):
                logger.warning("Booking schema incomplete. Booking features disabled.")
                return False
        return True
    except Exception as exc:
        logger.warning("Booking schema check failed (%s). Booking features disabled.", type(exc).__name__)
        return False


def seed_database():
    """Initializes tables and sets up standard organization and document templates."""
    # The optional booking tables require the reviewed SQL migration, including its permissions.
    Base.metadata.create_all(bind=engine, tables=[t for t in Base.metadata.sorted_tables if t not in BOOKING_TABLES])
    from backend.app.core.migrations import run_migrations
    run_migrations(engine)
    db = SessionLocal()
    try:
        org = db.query(Organization).filter(Organization.id == settings.DEFAULT_ORG_ID).first()
        from backend.app.services.subscription_service import ensure_default_plans
        ensure_default_plans(db)
        db.commit()
        if not org:
            org = Organization(
                id=settings.DEFAULT_ORG_ID,
                name="Ginata Host",
                currency="KES",
                tax_id=None,
                phone="",
                email="",
                address="",
                city="Nairobi",
                country="Kenya",
                logo_url="/static/logo.png"
            )
            db.add(org)
            db.commit()

        # Seed default document template if none exists
        tpl = db.query(DocumentTemplate).filter(DocumentTemplate.organization_id == org.id).first()
        if not tpl:
            tpl = DocumentTemplate(
                organization_id=org.id,
                name="Standard Minimalist Luxury",
                layout_style="minimalist_luxury",
                primary_color="#003329",
                secondary_color="#466557",
                font_family="Plus Jakarta Sans",
                logo_url="/static/logo.png",
                header_text="Ginata Luxury Accommodations",
                footer_text="Thank you for staying with us.",
                payment_instructions="Contact host for payment details",
                tax_notes="Tax amounts are itemized where applicable.",
                is_default=True
            )
            db.add(tpl)
            db.commit()

        # Published demo credentials are opt-in for local testing only.
        from backend.app.models.models import HostUser
        from backend.app.core.security import hash_password
        host = db.query(HostUser).first() if settings.SEED_DEMO_HOST else None
        if settings.SEED_DEMO_HOST and not host:
            pwd_hash, salt = hash_password("host123456")
            host = HostUser(
                organization_id=org.id,
                email="host@ginata.ke",
                password_hash=pwd_hash,
                salt=salt,
                full_name="Host",
                phone="+254 700 000 000",
                is_active=True,
                is_verified=True
            )
            db.add(host)
            db.commit()
    finally:
        db.close()


_poller_status = {"running": False, "cycles": 0, "last_cycle_at": None, "last_cycle_ok": None}


async def _google_forms_poller():
    interval = settings.GOOGLE_FORMS_POLL_SECONDS
    _poller_status["running"] = True
    logger.info("Google Forms sync worker started (polling every %ss)", interval)
    try:
        while True:
            await asyncio.sleep(interval)
            try:
                processed = await asyncio.to_thread(run_due_syncs, SessionLocal)
                _poller_status["last_cycle_ok"] = True
                if processed:
                    logger.info("Google Forms sync cycle processed %s form(s)", processed)
            except Exception as exc:
                _poller_status["last_cycle_ok"] = False
                logger.warning("Google Forms sync failed (%s)", type(exc).__name__)
            _poller_status["cycles"] += 1
            _poller_status["last_cycle_at"] = datetime.now(timezone.utc).isoformat()
    finally:
        _poller_status["running"] = False


async def _calendar_poller(interval):
    from backend.app.services.ical_service import run_due_calendar_syncs

    # The service checks the 15-minute minimum age of each feed itself.
    delay = min(60, interval)
    while True:
        await asyncio.sleep(delay)
        delay = interval
        try:
            await asyncio.to_thread(run_due_calendar_syncs, SessionLocal)
        except Exception as exc:
            logger.warning("Calendar sync failed (%s)", type(exc).__name__)


async def _staff_alert_poller():
    from backend.app.services.staff_alert_service import deliver_staff_alerts

    logger.info("Staff assignment email worker started")
    while True:
        await asyncio.sleep(60)
        try:
            await asyncio.to_thread(deliver_staff_alerts, SessionLocal)
        except Exception as exc:
            logger.warning("Staff assignment email polling failed (%s)", type(exc).__name__)


async def _booking_mail_check():
    run_id = os.getenv("BOOKING_MAIL_CHECK_ID", "").strip()
    if run_id and not settings.BOOKING_MAIL_ENABLED:
        from backend.app.services.booking_mail_check import check_booking_sender
        try:
            await asyncio.to_thread(
                check_booking_sender, SessionLocal, run_id, os.getenv("BOOKING_MAIL_CHECK_INBOX", ""),
            )
        except Exception as exc:
            logger.warning("Booking delivery test stopped (%s).", type(exc).__name__)


async def _booking_mail_poller():
    from backend.app.services.booking_mail import deliver_booking_mail

    while True:
        await asyncio.sleep(30)
        try:
            await asyncio.to_thread(deliver_booking_mail, SessionLocal)
        except Exception as exc:
            logger.warning("Booking mail polling cycle failed (%s).", type(exc).__name__)


@app.on_event("startup")
async def on_startup():
    if settings.SKIP_DATABASE_INITIALIZATION:
        logger.info("Startup database initialization is disabled.")
    else:
        seed_database()
    settings.booking_schema_ready = await asyncio.to_thread(booking_schema_available, engine)
    # Ensure required directories exist
    settings.DOCUMENTS_DIR.mkdir(parents=True, exist_ok=True)
    settings.UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    settings.STATIC_DIR.mkdir(parents=True, exist_ok=True)
    if settings.GOOGLE_FORMS_POLL_SECONDS > 0:
        app.state.google_forms_poller = asyncio.create_task(_google_forms_poller())
    interval = settings.CALENDAR_POLL_SECONDS
    if interval is None:
        interval = 900  # Calendar feeds run independently of Google Forms.
    if interval:
        app.state.calendar_poller = asyncio.create_task(_calendar_poller(interval))
    app.state.staff_alert_poller = asyncio.create_task(_staff_alert_poller())
    if await asyncio.to_thread(lambda: inspect_database(engine).has_table("web_push_devices")):
        app.state.browser_push = asyncio.create_task(web_push.run_worker())
    if os.getenv("BOOKING_MAIL_CHECK_ID", "").strip() and not settings.BOOKING_MAIL_ENABLED:
        app.state.booking_mail_check = asyncio.create_task(_booking_mail_check())
    if settings.booking_schema_ready and settings.BOOKING_MAIL_ENABLED:
        app.state.booking_mail_poller = asyncio.create_task(_booking_mail_poller())


@app.on_event("shutdown")
async def on_shutdown():
    for name in ("google_forms_poller", "calendar_poller", "staff_alert_poller", "booking_mail_poller", "browser_push"):
        task = getattr(app.state, name, None)
        if task is not None:
            task.cancel()
            with suppress(asyncio.CancelledError):
                await task


@app.get("/")
def root_index():
    return {
        "platform": "Ginata Property Management",
        "currency": "KES",
        "status": "operational",
        "revision": os.getenv("RENDER_GIT_COMMIT", ""),
        "api_v1": "/api/v1",
        "docs": "/docs",
        "design_system": "Forest Green & Warm Cream",
        "google_forms_sync": {
            "polling_seconds": settings.GOOGLE_FORMS_POLL_SECONDS,
            "push_enabled": bool(settings.GOOGLE_FORMS_PUBSUB_TOPIC),
            **_poller_status,
        },
    }
