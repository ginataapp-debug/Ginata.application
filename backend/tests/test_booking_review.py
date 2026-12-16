from concurrent.futures import ThreadPoolExecutor
from datetime import date, timedelta
from hashlib import sha256
from pathlib import Path
import os
from threading import Barrier
from uuid import uuid4

import httpx
import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from icalendar import Calendar
from sqlalchemy import create_engine, event, func, select, text
from sqlalchemy.engine import make_url
from sqlalchemy.orm import sessionmaker

from backend.app.api.v1 import auth, booking, listing_collections, properties, reservations
from backend.app.core.config import settings
from backend.app.core.database import Base, get_db
from backend.app.models.booking import BookingMailEvent, BookingRequest, ListingCollection
from backend.app.models.models import ExternalCalendarBlock, Guest, GuestFormSubmission, HostUser, OperationalTask, Property, Reservation
from backend.app.services import booking_mail, direct_booking
from backend.app.services.public_listing import listing_signature
from backend.tests.test_auth import headers, signup


@pytest.fixture(params=["sqlite", "postgresql"])
def api(request, tmp_path, monkeypatch):
    from backend.app.services import web_push  # Register the browser device model for isolated schemas.
    schema = None
    if request.param == "sqlite":
        engine = create_engine(f"sqlite:///{tmp_path / 'review.sqlite'}", connect_args={"check_same_thread": False})

        @event.listens_for(engine, "connect")
        def sqlite_setup(connection, _):
            connection.execute("PRAGMA foreign_keys=ON")
            connection.execute("PRAGMA journal_mode=WAL")
    else:
        config = os.getenv("GINATA_TEST_POSTGRES_URL")
        if not config:
            pytest.skip("Set GINATA_TEST_POSTGRES_URL for a disposable PostgreSQL server")
        url = make_url(config)
        if url.host not in ("localhost", "127.0.0.1", "::1") or url.database != "ginata_test":
            pytest.fail("Only a local disposable PostgreSQL database named ginata_test is supported")
        schema = "booking_test_" + uuid4().hex
        admin = create_engine(url)
        with admin.begin() as connection:
            connection.execute(text(f"CREATE SCHEMA {schema}"))
        engine = create_engine(url, connect_args={"options": f"-c search_path={schema}"}, hide_parameters=True)

    if schema:
        from backend.app.main import BOOKING_TABLES
        Base.metadata.create_all(engine, tables=[t for t in Base.metadata.sorted_tables if t not in BOOKING_TABLES])
        sql = (Path(__file__).parents[1] / "migrations/20261213_booking_calendar_storefront.sql").read_text()
        # Limit every qualified name, including REVOKE, to this test's random schema.
        with engine.connect().execution_options(isolation_level="AUTOCOMMIT") as connection:
            connection.exec_driver_sql(sql.replace("public.", schema + ".").replace("%", "%%"))
    else:
        Base.metadata.create_all(engine)
    factory = sessionmaker(bind=engine, autoflush=False)
    app = FastAPI()
    for module in (auth, properties, reservations, booking, listing_collections):
        app.include_router(module.router, prefix="/api/v1")
    app.include_router(listing_collections.web_router)

    def db_for_test():
        with factory() as db:
            yield db

    app.dependency_overrides[get_db] = db_for_test
    monkeypatch.setattr(settings, "DIRECT_BOOKING_ENABLED", True)
    from backend.app.main import booking_schema_available
    assert booking_schema_available(engine)
    monkeypatch.setattr(settings, "booking_schema_ready", True)
    monkeypatch.setattr(settings, "SIGNUP_EMAIL_VERIFICATION_FROM", None)
    monkeypatch.setattr(settings, "REQUIRE_EMAIL_VERIFICATION", False)
    monkeypatch.setattr(settings, "RATE_LIMIT_ENABLED", False)
    monkeypatch.setattr(settings, "EMAIL_PROVIDER", "smtp")
    monkeypatch.setattr(settings, "SMTP_HOST", "")
    monkeypatch.setattr(settings, "PUBLIC_LISTING_BASE_URL", "https://preview.example.com")

    try:
        with TestClient(app) as client:
            yield client, factory
    finally:
        engine.dispose()
        if schema:
            with admin.begin() as connection:
                connection.execute(text(f"DROP SCHEMA {schema} CASCADE"))
            admin.dispose()


def owner(c, suffix="one"):
    response = signup(c, email=f"owner-{suffix}@example.com")
    assert response.status_code == 201, response.text
    return headers(response.json()["token"])


def home(c, host, **fields):
    data = {"name": "Garden House", "city": "Nairobi", "max_guests": 4, "default_nightly_rate": "8500.00",
            "cleaning_fee": "1500.00", "address": "Private address", **fields}
    response = c.post("/api/v1/properties", headers=host, json=data)
    assert response.status_code == 201, response.text
    return f"/api/v1/properties/{response.json()['id']}"


def calendar_dates(start=None, nights=3):
    start = start or date.today() + timedelta(days=45)
    return {"start_date": start.isoformat(), "end_date": (start + timedelta(days=nights)).isoformat()}


def stay_dates(start=None, nights=3, guests=2):
    dates = calendar_dates(start, nights)
    return {"check_in": dates["start_date"], "check_out": dates["end_date"], "guests": guests}


def listing(c, host, path, *, opt_in=True):
    if opt_in:
        response = c.patch(path + "/booking-settings", headers=host, json={"enabled": True})
        assert response.status_code == 200, response.text
    return f"{path}/listing/{listing_signature(path.split('/')[-1])}"


def request_quote(c, public, *, dates=None, key="guest-retry", email="visitor@ginata.example"):
    quote = c.post(public + "/quote", json=dates or stay_dates())
    assert quote.status_code == 200, quote.text
    values = {"quote_id": quote.json()["quote_id"], "idempotency_key": key,
              "name": "Sample Guest", "email": email, "phone": "+254700000000"}
    request = c.post(public + "/requests", json=values)
    assert request.status_code == 201, request.text
    return quote.json(), values, request.json()


def race(*calls):
    barrier = Barrier(len(calls))

    def compete(call):
        barrier.wait(timeout=10)
        return call()

    with ThreadPoolExecutor(max_workers=len(calls)) as pool:
        jobs = [pool.submit(compete, call) for call in calls]
        return [job.result(timeout=20) for job in jobs]


def test_listing_gallery_only_reuses_owned_public_property_assets(api):
    from backend.app.models.models import StorageAsset

    c, factory = api
    host, outsider = owner(c), owner(c, "elsewhere")
    path = home(c, host)
    foreign = home(c, outsider)
    cover, second, private, unrelated, document = [letter * 32 + ".webp" for letter in "abcde"]
    with factory.begin() as db:
        prop = db.get(Property, path.split("/")[-1])
        other = db.get(Property, foreign.split("/")[-1])
        for key in (cover, second, private, unrelated, document):
            db.add(StorageAsset(key=key, organization_id=(other if key == unrelated else prop).organization_id,
                                is_public=key != private, asset_kind="receipt" if key == document else "property_image"))
        prop.image_url = "/uploads/" + cover
        prop.gallery_urls = ["/api/v1/media/" + key for key in (cover, second, private, unrelated, document)]
        prop.house_rules = "Quiet <after> 10"
        prop.amenities = ["Pool & garden"]
    public = listing(c, host, path)
    assert c.get(public + "/details").json()["photos"] == ["/stay-media/" + key for key in (cover, second)]
    page = c.get(public)
    assert page.status_code == 200 and "Quiet &lt;after&gt; 10" in page.text and "Pool &amp; garden" in page.text
    assert all(key in page.text for key in (cover, second))
    assert all(key not in page.text for key in (private, unrelated, document))


def test_signed_booking_to_cleaner(api, monkeypatch):
    from backend.app.api.v1 import finances, guest_forms, operations, organization, payments, staff
    from backend.app.models.models import Subscription
    from backend.tests.test_auth import PASSWORD
    from backend.tests.test_staff_workspace import invite

    c, factory = api
    for module in (finances, guest_forms, operations, organization, payments, staff):
        c.app.include_router(module.router, prefix="/api/v1")
    monkeypatch.setattr(settings, "STOREFRONT_SHARING", True)

    def login(email):
        response = c.post("/api/v1/auth/login", json={"email": email, "password": PASSWORD})
        assert response.status_code == 200
        return headers(response.json()["token"])

    owner(c)
    with factory.begin() as db:
        plan = db.scalars(select(Subscription)).one()
        plan.plan, plan.status = "premium", "active"
    host = login("owner-one@example.com")
    path = home(c, host)
    other = home(c, host, name="Lake House")
    prop = path.split("/")[-1]
    member, _ = invite(c, host, "cleaner@example.com")
    cleaner = login("cleaner@example.com")
    assert c.put("/api/v1/team/properties/" + prop, headers=host, json={
        "staff_ids": [member], "default_cleaner_id": member,
    }).status_code == 200
    public = listing(c, host, path)
    collection = c.post("/api/v1/listing-collections", headers=host, json={
        "property_ids": [prop, other.split("/")[-1]], "publish_selected": True,
    })
    assert collection.status_code == 201
    storefront = "/host/" + collection.json()["url"].split("/")[-1]
    dates = stay_dates()
    assert "Garden House" in c.get(storefront, params=dates).text
    request_quote(c, public, dates=dates)
    summary = "/api/v1/finances/summary"
    period = {"property_id": prop, "start_date": (date.today() - timedelta(days=1)).isoformat(),
              "end_date": dates["check_out"]}
    assert c.get(summary, headers=cleaner, params=period).status_code == 403
    assert c.get(summary, headers=host, params=period).json()["gross_booked_revenue"] == 0
    inbox = "/api/v1/booking-requests"
    assert c.get(inbox, headers=cleaner).status_code == 403
    pending, = c.get(inbox, headers=host).json()
    for _ in range(2):
        assert c.post(inbox + "/" + pending["id"] + "/accept", headers=host, json={}).status_code == 200
    filtered = c.get(storefront, params=dates).text
    assert "Garden House" not in filtered and "Lake House" in filtered
    assert f"?from=storefront&amp;check_in={dates['check_in']}&amp;check_out={dates['check_out']}&amp;guests=2" in filtered
    with factory() as db:
        reservation = "/api/v1/reservations/" + db.scalars(select(Reservation.id)).one()
        token = db.scalars(select(GuestFormSubmission.token)).one()
    assert c.post(reservation + "/guest-form", headers=host).json()["token"] == token
    payment = c.post("/api/v1/payments", headers=host, json={
        "reservation_id": reservation.split("/")[-1], "amount": "10000.00", "currency": "KES",
        "payment_method": "cash", "is_verified": True, "transaction_reference": "LOCAL-SYNTHETIC",
    })
    assert payment.status_code == 201, payment.text
    assert payment.json()["receipt"]["amount_received"] == "10000.00"
    expense = c.post("/api/v1/finances/expenses", headers=host, json={
        "property_id": prop, "title": "Linen", "category": "Cleaning", "amount": "500.25",
    })
    assert expense.status_code == 201, expense.text
    amounts = c.get(summary, headers=host, params=period).json()
    assert amounts["gross_booked_revenue"] == 27000 and amounts["collected_revenue"] == 10000
    assert amounts["pending_balance"] == 17000 and amounts["verified_net_profit"] == 9499.75
    submit = "/api/v1/public/forms/" + token + "/submit"
    assert c.post(submit, json={"guest_name": "Sample Guest", "eta": "16:00"}).status_code == 200
    assert c.get("/api/v1/guest-forms/submissions", headers=cleaner).status_code == 403
    for action in ("check-in", "check-out"):
        assert c.post(reservation + "/" + action, headers=host).status_code == 200
    board = "/api/v1/team/my-work"
    work = c.get(board, headers=cleaner).json()
    assert work["properties"] == [{"id": prop, "name": "Garden House"}]
    task, = work["tasks"]
    assert token not in str(work) and "Sample Guest" not in str(work)
    job = board + "/" + task["id"]
    assert c.patch(job, headers=cleaner, json={"status": "in_progress"}).status_code == 200
    for item in task["checklist"]:
        assert c.patch(job, headers=cleaner, json={"check_item": item, "checked": True}).status_code == 200
    assert c.patch(job, headers=cleaner, json={"status": "done"}).status_code == 200
    assert c.delete("/api/v1/organization/staff/" + member, headers=host).status_code == 200
    assert c.get(board, headers=cleaner).status_code == 401


def test_partial_release_retries_ical_and_permissions(api):
    c, factory = api
    host, outsider = owner(c), owner(c, "other")
    path = home(c, host)
    whole = calendar_dates()
    block = c.post(path + "/blocks", json=whole, headers=host)
    assert block.status_code == 201, block.text
    property_id = path.split("/")[-1]
    with factory() as db:
        prop = db.get(Property, property_id)
        feed_url = f"{path}/feed.ics?token={prop.ical_feed_token}"
        original_id = block.json()["id"]
    original = Calendar.from_ical(c.get(feed_url).content).walk("VEVENT")
    assert len(original) == 1
    middle = calendar_dates(date.fromisoformat(whole["start_date"]) + timedelta(days=1), 1)
    payload = {**middle, **{f"expected_{key}": value for key, value in whole.items()}}
    url = f"{path}/blocks/{original_id}/release"
    assert c.post(url, json=payload, headers={**outsider, "Idempotency-Key": "cut"}).status_code == 404

    result = c.post(url, json=payload, headers={**host, "Idempotency-Key": "cut"})
    assert result.status_code == 200, result.text
    left, right = result.json()["remaining_blocks"]
    assert left["id"] == original_id and right["id"] != original_id
    assert left["end_date"] == middle["start_date"] and right["start_date"] == middle["end_date"]
    assert c.post(url, json=payload, headers={**host, "Idempotency-Key": "cut"}).json() == result.json()
    assert c.post(url, json=payload, headers={**host, "Idempotency-Key": "different"}).status_code == 409
    assert c.post(url, json={**payload, **whole}, headers={**host, "Idempotency-Key": "cut"}).status_code == 409
    assert c.post(url, json={**payload, "start_date": "1900-01-01"}, headers={**host, "Idempotency-Key": "invalid"}).status_code == 422

    events = sorted(Calendar.from_ical(c.get(feed_url).content).walk("VEVENT"), key=lambda event: event.decoded("DTSTART"))
    assert len(events) == 2
    assert events[0]["UID"] == original[0]["UID"] and events[1]["UID"] != original[0]["UID"]
    assert str(events[0]["SUMMARY"]) == "Unavailable"
    assert c.post("/api/v1/reservations", headers=host, json={
        "property_id": property_id, "check_in_date": middle["start_date"], "check_out_date": middle["end_date"],
    }).status_code == 201
    with factory.begin() as db:
        prop = db.get(Property, property_id)
        imported = ExternalCalendarBlock(property_id=property_id, organization_id=prop.organization_id,
            source="airbnb", uid="test-import", start_date=date.fromisoformat(whole["start_date"]),
            end_date=date.fromisoformat(whole["end_date"]))
        db.add(imported)
        db.flush()
        import_url = f"{path}/blocks/{imported.id}"
        staff = db.scalar(select(HostUser).where(HostUser.organization_id == prop.organization_id))
        staff.role = "cleaner"
    assert c.post(url, json=payload, headers={**host, "Idempotency-Key": "staff"}).status_code == 403
    assert c.delete(import_url, headers=outsider).status_code == 404


def test_booking_browser_delivery_only_after_commit(api, monkeypatch):
    from backend.app.services import web_push
    from backend.app.models.models import HostSession

    c, factory = api
    host = owner(c)
    public = listing(c, host, home(c, host))
    sent = []
    monkeypatch.setattr(web_push, "send_device", lambda sub: sent.append(sub) or 202)
    with factory.begin() as db:
        session = db.scalar(select(HostSession))
        db.add(web_push.WebPushDevice(id="fixture", session_id=session.id, subscription="device",
            delivered_at=web_push.now(), retry_at=web_push.now()))
    assert web_push.deliver_pending(factory) == 0
    _, values, receipt = request_quote(c, public)
    assert web_push.deliver_pending(factory) == 1
    assert c.post(public + "/requests", json=values).json() == receipt
    assert web_push.deliver_pending(factory) == 0
    assert sent == ["device"]


def test_booking_alert_is_private_atomic_and_once_per_request(api, monkeypatch):
    from backend.app.api.v1 import notifications

    c, factory = api
    c.app.include_router(notifications.router, prefix="/api/v1")
    host, outsider = owner(c), owner(c, "other")
    public = listing(c, host, home(c, host))
    inbox = "/api/v1/notifications"
    _, contact, receipt = request_quote(c, public)
    assert c.post(public + "/requests", json=contact).json() == receipt
    pending, = c.get("/api/v1/booking-requests", headers=host).json()
    response = c.get(inbox, headers=host)
    alerts = [item for item in response.json() if item["entity_type"] == "booking_request"]
    assert len(alerts) == 1
    alert = alerts[0]
    assert alert["entity_id"] == pending["id"]
    assert alert["body"] == "Garden House · 2 guests · 3 nights"
    for key in ("email", "phone", "name"):
        assert contact[key] not in response.text
    assert alert["id"] == c.get(inbox + "/summary", headers=host).json()["latest_id"]
    mark = inbox + "/" + alert["id"] + "/read"
    assert alert["id"] not in c.get(inbox, headers=outsider).text
    assert c.post(mark, headers=outsider).status_code == 404
    assert c.post(mark, headers=host).json()["read_at"] is not None

    # Fail at the final commit after the notification and outbox have been staged.
    quote = c.post(public + "/quote", json=stay_dates(guests=1, nights=1)).json()
    with monkeypatch.context() as fault:
        def fail_commit(self):
            raise RuntimeError("synthetic notification rollback")

        fault.setattr(factory.class_, "commit", fail_commit)
        with pytest.raises(RuntimeError, match="synthetic notification rollback"):
            c.post(public + "/requests", json={
                **contact, "quote_id": quote["quote_id"], "idempotency_key": "rollback-alert",
            })
    assert len(c.get("/api/v1/booking-requests", headers=host).json()) == 1
    unread = c.get(inbox, headers=host, params={"unread_only": True}).json()
    assert not any(item["entity_type"] == "booking_request" for item in unread)
    assert {item["id"] for item in unread} == {
        item["id"] for item in response.json() if item["id"] != alert["id"] and not item["read_at"]
    }


def test_request_contract_pricing_rollbacks_and_expiry(api, monkeypatch):
    c, factory = api
    host, outsider = owner(c), owner(c, "other")
    path = home(c, host)
    public = listing(c, host, path, opt_in=False)
    assert c.get(public + "/details").status_code == 404
    assert c.get(public).status_code == 200
    assert c.get(public[:-1] + ("a" if public[-1] != "a" else "b") + "/details").status_code == 404
    listing(c, host, path)
    details = c.get(public + "/details")
    assert details.status_code == 200 and "no-store" in details.headers["cache-control"]
    assert "Private address" not in details.text and "owner-one@" not in details.text
    quote, values, receipt = request_quote(c, public)
    assert (quote["nights"], quote["total"], quote["currency"]) == (3, "27000.00", "KES")
    assert c.post(public + "/requests", json=values).json() == receipt
    assert c.post(public + "/requests", json={**values, "phone": "+254711111111"}).status_code == 409
    assert c.post(public + "/requests", json={**values, "idempotency_key": "other-key"}).status_code == 409
    assert c.post(public + "/quote", json=stay_dates(date.today() - timedelta(days=1))).status_code == 422
    assert c.post(public + "/quote", json=stay_dates(nights=366)).status_code == 422
    assert c.post(public + "/quote", json=stay_dates(guests=6)).status_code == 409
    assert c.post(public + "/quote", content=b"x" * 4097).status_code == 413
    malformed = c.post(public + "/requests", json={**values, "email": "private-invalid"})
    assert malformed.status_code == 422 and "private-invalid" not in malformed.text

    pending = c.get("/api/v1/booking-requests", headers=host).json()
    req = "/api/v1/booking-requests/" + pending[0]["id"]
    assert pending[0]["reference"] == receipt["reference"]
    assert c.get("/api/v1/booking-requests", headers=outsider).json() == []
    assert c.post(req + "/accept", headers=outsider, json={}).status_code == 404
    with factory() as db:
        assert db.scalar(select(func.count(Reservation.id))) == 0
        assert db.scalar(select(func.count(BookingMailEvent.id))) == 2
    assert c.patch(path, headers=host, json={"default_nightly_rate": "9000"}).status_code == 200
    assert c.post(req + "/accept", headers=host, json={}).status_code == 409
    assert c.patch(path, headers=host, json={"default_nightly_rate": "8500"}).status_code == 200
    original_event = direct_booking.BookingMailEvent

    def fail_to_queue(**kwargs):
        raise RuntimeError("synthetic transaction failure")

    with monkeypatch.context() as fault:
        fault.setattr(direct_booking, "BookingMailEvent", fail_to_queue)
        with pytest.raises(RuntimeError, match="synthetic transaction"):
            c.post(req + "/accept", headers=host, json={})
    with factory() as db:
        assert db.scalar(select(func.count(Reservation.id))) == 0
        assert db.scalar(select(func.count(GuestFormSubmission.id))) == 0
        assert db.scalar(select(func.count(OperationalTask.id))) == 0
        assert db.scalar(select(func.count(original_event.id))) == 2

    approved = c.post(req + "/accept", headers=host, json={})
    assert approved.status_code == 200, approved.text
    assert c.post(req + "/accept", headers=host, json={}).json() == approved.json()
    assert c.post(req + "/decline", headers=host, json={}).status_code == 409
    new_quote, new_values, _ = request_quote(c, public, dates=stay_dates(nights=3, start=date.today() + timedelta(days=60)), key="later")
    with factory.begin() as db:
        item = db.scalar(select(BookingRequest).where(BookingRequest.quote_id == new_quote["quote_id"]))
        item.expires_at = direct_booking.utc_now() - timedelta(minutes=1)
        expired = f"/api/v1/booking-requests/{item.id}"
    assert c.get("/api/v1/booking-requests", headers=host).json() == []
    assert c.post(expired + "/decline", headers=host, json={}).status_code == 409
    assert c.patch(path + "/booking-settings", headers=host, json={"enabled": False}).status_code == 200
    assert c.post(public + "/requests", json=new_values).status_code == 201
    assert c.post(public + "/quote", json=stay_dates()).status_code == 404


def test_independent_approvals_and_manual_hold_race(api):
    c, factory = api
    host = owner(c)
    path = home(c, host)
    public = listing(c, host, path)
    request_quote(c, public, key="first")
    request_quote(c, public, key="second")
    inbox = c.get("/api/v1/booking-requests", headers=host).json()
    tasks = [lambda booking_id=item["id"]: c.post(f"/api/v1/booking-requests/{booking_id}/accept", headers=host, json={})
             for item in inbox]
    assert sorted(item.status_code for item in race(*tasks)) == [200, 409]
    with factory() as db:
        assert db.scalar(select(func.count(Reservation.id))) == 1
        assert db.scalar(select(func.count(GuestFormSubmission.id))) == 1
        assert db.scalar(select(func.count(OperationalTask.id))) == 1
        assert db.scalar(select(func.count(BookingMailEvent.id))) == 5
        stay = db.scalar(select(Reservation))
        assert stay.booking_source == "direct" and stay.amount_paid == 0 and stay.total_amount == 27000

    later = calendar_dates(date.today() + timedelta(days=80))
    result = race(
        lambda: c.post(path + "/blocks", headers=host, json=later),
        lambda: c.post("/api/v1/reservations", headers=host, json={
            "property_id": path.split("/")[-1], "check_in_date": later["start_date"], "check_out_date": later["end_date"],
        }),
    )
    assert sorted(item.status_code for item in result) == [201, 409]


def test_storefront_order_token_digest_roles_and_revocation(api, monkeypatch):
    monkeypatch.setattr(settings, "STOREFRONT_SHARING", True)
    c, factory = api
    host, other = owner(c), owner(c, "other")
    path_a, path_b = home(c, host), home(c, host, name="Lake House")
    stray = home(c, other, name="Another host")
    ids = [path_b.split("/")[-1], path_a.split("/")[-1]]
    endpoint = "/api/v1/listing-collections"
    assert c.post(endpoint, headers=host, json={"property_ids": ids}).status_code == 409
    for path in (path_a, path_b):
        assert c.put(path + "/storefront-publication", headers=host, json={"enabled": True}).status_code == 200
    assert c.post(endpoint, headers=host, json={"property_ids": [ids[0], ids[0]]}).status_code == 422
    assert c.post(endpoint, headers=host, json={"property_ids": [ids[0], stray.split("/")[-1]]}).status_code == 404
    created = c.post(endpoint, headers=host, json={"property_ids": ids})
    assert created.status_code == 201, created.text
    collection_id, token = created.json()["id"], created.json()["url"].split("/")[-1]
    with factory() as db:
        assert db.get(ListingCollection, collection_id).token_digest == sha256(token.encode()).hexdigest()
    public = f"{endpoint}/public/{token}"
    results = c.get(public)
    assert "no-store" in results.headers["cache-control"]
    assert [item["name"] for item in results.json()["listings"]] == ["Lake House", "Garden House"]
    assert "Private address" not in results.text
    assert c.get("/host/" + token).status_code == 200
    storefront = "/host/" + token
    assert "No homes match" in c.get(storefront, params={"guests": 5}).text
    assert "No homes match" in c.get(storefront, params={"budget": "2000"}).text
    assert "No homes match" in c.get(storefront, params={"city": "Paris"}).text
    assert "Choose both dates" in c.get(storefront, params={"check_in": "bad"}).text
    assert "<script>" not in c.get(storefront, params={"city": "<script>"}).text
    assert c.post(path_a + "/blocks", headers=host, json=calendar_dates()).status_code == 201
    filtered = c.get(storefront, params={**stay_dates(), "city": "nAiRoBi", "budget": "8500"})
    assert "Lake House" in filtered.text and "Garden House" not in filtered.text
    assert "Private address" not in filtered.text and "no-store" in filtered.headers["cache-control"]
    assert "KES 8,500" in filtered.text and "1 home" in filtered.text
    monkeypatch.setattr(settings, "STOREFRONT_SHARING", False)
    assert c.get(public).status_code == 404 and c.get("/host/" + token).status_code == 404
    assert c.post(endpoint, headers=host, json={"property_ids": ids, "publish_selected": True}).status_code == 404
    assert c.put(path_a + "/storefront-publication", headers=host, json={"enabled": True}).status_code == 404
    assert c.delete(f"{endpoint}/{collection_id}", headers=other).status_code == 404
    assert c.delete(f"{endpoint}/{collection_id}", headers=host).status_code == 200
    monkeypatch.setattr(settings, "STOREFRONT_SHARING", True)
    assert c.get(public).status_code == 404 and c.get("/host/" + token).status_code == 404


@pytest.mark.parametrize("missing", ["BREVO_API_KEY", "BREVO_FROM_EMAIL"])
def test_incomplete_brevo_config_preserves_queue(api, monkeypatch, missing):
    c, factory = api
    host = owner(c)
    request_quote(c, listing(c, host, home(c, host)))
    monkeypatch.setattr(settings, "BOOKING_EMAIL_PROVIDER", "brevo")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "fixture")
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "booking@ginata.example")
    monkeypatch.setattr(settings, missing, " ")
    monkeypatch.setattr(booking_mail, "send_booking_mail", lambda *args: pytest.fail("unexpected delivery"))
    booking_mail.deliver_booking_mail(factory)
    with factory() as db:
        rows = db.scalars(select(BookingMailEvent)).all()
        assert len(rows) == 2
        assert all(row.status == "queued" and row.attempts == 0 for row in rows)


def test_brevo_statuses_and_booking_mail_outbox(api, monkeypatch):
    c, factory = api
    host = owner(c)
    public = listing(c, host, home(c, host))
    request_quote(c, public)
    monkeypatch.setattr(settings, "BOOKING_EMAIL_PROVIDER", "brevo")
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "booking@ginata.example")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "test-only")
    seen = []

    def send(url, **kwargs):
        assert url == "https://api.brevo.com/v3/smtp/email"
        assert "Reference:" in kwargs["json"]["htmlContent"]
        assert "Ginata" in kwargs["json"]["htmlContent"]
        assert "Reference:" in kwargs["json"]["textContent"]
        seen.append(kwargs["json"]["tags"][0])
        assert kwargs["headers"]["api-key"] == "test-only"
        return httpx.Response(429 if len(seen) == 1 else 201)

    monkeypatch.setattr(httpx, "post", send)
    booking_mail.deliver_booking_mail(factory)
    with factory.begin() as db:
        event = db.scalar(select(BookingMailEvent).where(BookingMailEvent.kind == "guest_pending"))
        assert event.status == "retry"
        event.next_attempt_at = direct_booking.utc_now() - timedelta(seconds=1)
    booking_mail.deliver_booking_mail(factory)
    booking_mail.deliver_booking_mail(factory)
    assert len(seen) == 2 and seen[0] == seen[1]
    inbox = c.get("/api/v1/booking-requests", headers=host).json()
    assert {"kind": "guest_pending", "attempts": 2, "status": "provider_accepted"} in inbox[0]["mail_events"]
    assert "<img" not in booking_mail.booking_html("Example", "<img>")
    with factory() as db:
        assert db.scalar(select(BookingMailEvent.status).where(BookingMailEvent.id == seen[0])) == "sent"
    monkeypatch.setattr(httpx, "post", lambda *args, **kwargs: (_ for _ in ()).throw(httpx.ReadTimeout("ambiguous")))
    assert booking_mail.send_booking_mail("visitor@ginata.example", "Subject", "Body", "event") == "uncertain"


@pytest.mark.parametrize("outcome", ["confirmed", "cancelled", "checked_out"])
def test_queued_confirmation_checks_the_stay_before_sending(api, monkeypatch, outcome):
    c, factory = api
    host = owner(c)
    public = listing(c, host, home(c, host))
    request_quote(c, public)
    inbox = "/api/v1/booking-requests"
    row, = c.get(inbox, headers=host).json()
    response = c.post(f"{inbox}/{row['id']}/accept", headers=host, json={})
    assert response.status_code == 200
    monkeypatch.setattr(settings, "BOOKING_EMAIL_PROVIDER", "brevo")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "fixture")
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "booking@ginata.example")
    stay = response.json()["reservation_id"]
    if outcome == "checked_out":
        with factory.begin() as db:
            db.get(Reservation, stay).reservation_status = "checked_out"
    if outcome == "cancelled":
        assert c.post(f"/api/v1/reservations/{stay}/cancel", headers=host).status_code == 200
    sent = []

    def send(recipient, subject, text, event_id):
        sent.append(event_id)
        return "sent"

    monkeypatch.setattr(booking_mail, "send_booking_mail", send)
    booking_mail.deliver_booking_mail(factory)
    with factory() as db:
        event = db.scalar(select(BookingMailEvent).where(BookingMailEvent.kind == "guest_accepted"))
        assert sent == ([event.id] if outcome == "confirmed" else [])
        assert event.status == ("sent" if outcome == "confirmed" else "skipped")


def test_concurrent_retry_decline_and_imported_hold(api, monkeypatch):
    c, factory = api
    host = owner(c)
    path = home(c, host)
    public = listing(c, host, path)
    request_quote(c, public, key="first")
    dates = stay_dates(date.today() + timedelta(days=60))
    quote = c.post(public + "/quote", json=dates).json()
    contact = {"quote_id": quote["quote_id"], "idempotency_key": "second", "name": "Another Guest",
               "email": "another@ginata.example", "phone": "+254700000001"}
    replies = race(*[lambda: c.post(public + "/requests", json=contact)] * 2)
    assert [reply.status_code for reply in replies] == [201, 201]
    assert replies[0].json() == replies[1].json()
    prop_id = path.split("/")[-1]
    with factory.begin() as db:
        db.get(Property, prop_id).airbnb_ical_url = "https://calendar.google.com/synthetic.ics"
    imported_start = date.fromisoformat(dates["check_in"])
    imported_end = date.fromisoformat(dates["check_out"])
    from backend.app.services import ical_service

    monkeypatch.setattr(ical_service, "download_feed", lambda url: b"mock feed")
    monkeypatch.setattr(ical_service, "parse_feed", lambda feed: {
        "channel-id": (imported_start, imported_end, "private channel label"),
    })
    second = next(item for item in c.get("/api/v1/booking-requests", headers=host).json()
                  if item["reference"] == replies[0].json()["reference"])
    decision = f"/api/v1/booking-requests/{second['id']}"
    with factory() as db:
        assert ical_service.sync_property(db, db.get(Property, prop_id))["imported"] == 1
    assert c.post(public + "/quote", json=dates).status_code == 409
    assert c.post(decision + "/accept", headers=host, json={}).status_code == 409
    assert c.post(decision + "/decline", headers=host, json={}).json() == {"status": "declined"}
    assert c.post(decision + "/decline", headers=host, json={}).json() == {"status": "declined"}
    assert c.post(decision + "/accept", headers=host, json={}).status_code == 409
    with factory() as db:
        assert db.scalar(select(func.count(Reservation.id))) == 0
        assert db.scalar(select(func.count(BookingMailEvent.id))) == 5


def test_release_trim_and_remove(api):
    c, factory = api
    host = owner(c)
    path = home(c, host)
    whole = calendar_dates()
    block = c.post(path + "/blocks", json=whole, headers=host).json()
    prop_id = path.split("/")[-1]
    with factory() as db:
        uid = db.get(ExternalCalendarBlock, block["id"]).uid
    first_night = calendar_dates(date.fromisoformat(whole["start_date"]), 1)
    url = f"{path}/blocks/{block['id']}/release"
    trimmed = c.post(url, json={**first_night, **{f"expected_{k}": v for k, v in whole.items()}},
                     headers={**host, "Idempotency-Key": "trim"})
    assert trimmed.status_code == 200, trimmed.text
    [remaining] = trimmed.json()["remaining_blocks"]
    assert remaining["id"] == block["id"] and remaining["start_date"] == first_night["end_date"]
    with factory() as db:
        assert db.get(ExternalCalendarBlock, block["id"]).uid == uid
        assert db.get(Property, prop_id) is not None
    bounds = {key: remaining[key] for key in whole}
    payload = {**bounds, **{f"expected_{k}": v for k, v in bounds.items()}}
    removed = c.post(url, json=payload, headers={**host, "Idempotency-Key": "delete"})
    assert removed.json() == {"remaining_blocks": []}
    assert c.post(url, json=payload, headers={**host, "Idempotency-Key": "delete"}).json() == removed.json()
    assert c.post(url, json=payload, headers={**host, "Idempotency-Key": "stale"}).status_code == 409

def test_inbox_cursor_survives_decisions_and_is_tenant_scoped(api):
    c, factory = api
    host = owner(c)
    public = listing(c, host, home(c, host))
    for key in ("first", "second", "third"):
        request_quote(c, public, key=key)
    url = "/api/v1/booking-requests"
    with factory.begin() as db:
        for item in db.scalars(select(BookingRequest)):
            item.created_at = direct_booking.utc_now().replace(microsecond=0)
    expected = c.get(url, headers=host).json()
    first = c.get(url, headers=host, params={"limit": 2}).json()
    assert first == expected[:2]
    cursor = first[-1]["id"]
    assert c.post(f"{url}/{cursor}/decline", headers=host, json={}).status_code == 200
    assert c.get(url, headers=host, params={"before": cursor}).json() == expected[2:]
    assert c.get(url, headers=host, params={"limit": 101}).status_code == 422
    outsider = owner(c, "other")
    assert c.get(url, headers=outsider, params={"before": cursor}).status_code == 404
    with factory.begin() as db:
        db.get(BookingRequest, cursor).expires_at = direct_booking.utc_now() - timedelta(hours=1)
    assert c.get(url, headers=host, params={"status":"declined"}).json()[0]["id"] == cursor

def test_shared_contact_does_not_attach_another_guests_record(api):
    c, factory = api
    host = owner(c)
    public = listing(c, host, home(c, host))
    request_quote(c, public)
    with factory.begin() as db:
        request = db.scalar(select(BookingRequest))
        request_id = request.id
        previous = Guest(organization_id=request.organization_id, first_name="Previous",
                         last_name="Visitor", email=request.email, phone=request.phone)
        db.add(previous)
        db.flush()
        previous_id = previous.id
    response = c.post(f"/api/v1/booking-requests/{request_id}/accept", headers=host, json={})
    assert response.status_code == 200
    with factory() as db:
        stay = db.get(Reservation, response.json()["reservation_id"])
        assert stay.primary_guest_id != previous_id
        assert stay.primary_guest.first_name == "Sample"
        assert db.get(Guest, previous_id).first_name == "Previous"
        form = db.scalar(select(GuestFormSubmission).where(GuestFormSubmission.reservation_id == stay.id))
        assert form.guest_name == "Sample Guest"


def test_old_schema_preserves_host_and_listing_access(api, monkeypatch):
    from backend.app.main import booking_schema_available
    c, factory = api
    host = owner(c)
    path = home(c, host)
    public = listing(c, host, path, opt_in=False)
    bind = factory.kw["bind"]
    BookingMailEvent.__table__.drop(bind)
    assert not booking_schema_available(bind)
    monkeypatch.setattr(settings, "booking_schema_ready", False)
    assert c.get("/api/v1/booking-requests", headers=host).status_code == 404
    assert c.get("/api/v1/listing-collections", headers=host).status_code == 404
    assert c.get(path + "/booking-settings", headers=host).status_code == 404
    assert c.get("/api/v1/properties", headers=host).status_code == 200
    assert c.get(public).status_code == 200


def test_guest_estimate_uses_real_limits_and_dates(api):
    c, _ = api
    host = owner(c)
    path = home(c, host, tax_rate=0)
    public = listing(c, host, path, opt_in=False)
    assert "future arrival" in c.get(public, params=stay_dates(date.today()-timedelta(days=8))).text
    assert "unavailable for your group" in c.get(public, params=stay_dates(guests=5)).text
    result = c.get(public, params=stay_dates())
    assert "3 nights" in result.text and "27,000.00" in result.text
    assert 'max="4"' in result.text and "no-store" in result.headers["Cache-Control"]


def test_storefront_and_quotes_agree_on_available_unit_capacity(api, monkeypatch):
    from backend.app.models.models import PropertyUnit
    from backend.tests.test_property_capacity import book

    monkeypatch.setattr(settings, "STOREFRONT_SHARING", True)
    c, factory = api
    host = owner(c)
    main, second = home(c, host), home(c, host, name="Side House")
    public = listing(c, host, main)
    ids = [path.split("/")[-1] for path in (main, second)]
    collection = c.post("/api/v1/listing-collections", headers=host, json={
        "property_ids": ids, "publish_selected": True,
    })
    assert collection.status_code == 201
    url = "/host/" + collection.json()["url"].split("/")[-1]
    with factory.begin() as db:
        prop = db.get(Property, ids[0])
        large = prop.units[0].id
        db.add(PropertyUnit(property_id=prop.id, name="Studio", max_guests=2))

    start = date.today() + timedelta(days=50)
    result = book(c, host, {"id": ids[0]}, 3, start, large)
    assert result.status_code == 201
    def check(party, available, arrival=start):
        dates = stay_dates(start=arrival, nights=1, guests=party)
        page = c.get(url, params=dates)
        assert page.status_code == 200 and "Side House" in page.text
        assert ("Garden House" in page.text) == available
        assert c.post(public + "/quote", json=dates).status_code == (200 if available else 409)

    check(2, True)
    check(3, False)
    check(4, True, start + timedelta(days=1))
    with factory.begin() as db:
        db.get(Reservation, result.json()["id"]).unit_id = None
    check(2, False)
    with factory.begin() as db:
        db.get(Reservation, result.json()["id"]).reservation_status = "cancelled"
    check(4, True)


def test_all_active_storefront_snapshot_above_selection_limit(api, monkeypatch):
    monkeypatch.setattr(settings, "STOREFRONT_SHARING", True)
    c, factory = api
    host = owner(c)
    other = owner(c, "other")
    outside_id = home(c, other, name="Other workspace").split("/")[-1]
    first = home(c, host)
    with factory.begin() as db:
        prop = db.get(Property, first.split("/")[-1])
        prop.image_url = "https://example.com/garden.jpg"
        ids = [prop.id]
        for index in range(51):
            row = Property(id=str(uuid4()), organization_id=prop.organization_id,
                           name=f"Villa {index:02}", city="Nairobi", max_guests=4,
                           default_nightly_rate=8500, slug=f"villa-{index}",
                           status="active" if index < 50 else "inactive")
            db.add(row)
            row_id = row.id
            if index < 50:
                ids.append(row.id)
    endpoint = "/api/v1/listing-collections"
    payload = {"all_active_digest": sha256("\n".join(sorted(ids)).encode()).hexdigest(), "publish_selected": True}
    assert c.post(endpoint, headers=other, json=payload).status_code == 409
    assert c.post(endpoint, headers=host, json={**payload, "property_ids": ids[:2]}).status_code == 422
    result = c.post(endpoint, headers=host, json=payload)
    assert result.status_code == 201, result.text
    token = result.json()["url"].split("/")[-1]
    with factory.begin() as db:
        db.get(Property, row_id).status = "active"
    assert c.post(endpoint, headers=host, json=payload).status_code == 409
    public = endpoint + "/public/" + token
    rows = c.get(public).json()["listings"]
    assert [row["name"] for row in rows] == ["Garden House"] + [f"Villa {i:02}" for i in range(50)]
    page = c.get("/host/" + token)
    assert "Villa 49" in page.text
    assert 'property="og:image" content="https://example.com/garden.jpg"' in page.text

    # A dated portfolio search must stay bounded even when every home has uploaded photos.
    from backend.app.models.models import StorageAsset
    arrival = date.today() + timedelta(days=45)
    with factory.begin() as db:
        organization = db.get(Property, ids[0]).organization_id
        outside = db.get(Property, outside_id).organization_id
        cover, private, foreign = [uuid4().hex + ".jpg" for _ in range(3)]
        db.add_all([
            StorageAsset(organization_id=organization, key=cover),
            StorageAsset(organization_id=organization, key=private, is_public=False),
            StorageAsset(organization_id=outside, key=foreign),
        ])
        for prop in db.scalars(select(Property).where(Property.id.in_(ids))):
            prop.image_url = "/uploads/" + cover
            prop.gallery_urls = ["/uploads/" + private, "/uploads/" + foreign]
        for index, source in enumerate(("manual", "airbnb", "booking")):
            db.add(ExternalCalendarBlock(organization_id=organization, property_id=ids[index],
                source=source, uid="test-" + source, start_date=arrival - timedelta(days=1),
                end_date=arrival if index == 2 else arrival + timedelta(days=1)))

    queries = []
    def count_reads(conn, cursor, statement, params, context, many):
        if statement.lstrip().upper().startswith("SELECT"):
            queries.append(statement)

    engine = factory.kw["bind"]
    event.listen(engine, "before_cursor_execute", count_reads)
    try:
        filtered = c.get("/host/" + token, params=stay_dates(start=arrival))
    finally:
        event.remove(engine, "before_cursor_execute", count_reads)
    assert filtered.status_code == 200
    assert "Garden House" not in filtered.text and "Villa 00" not in filtered.text
    assert "Villa 01" in filtered.text and "Villa 49" in filtered.text
    assert cover in filtered.text and private not in filtered.text and foreign not in filtered.text
    assert len(queries) <= 5, len(queries)
    assert c.delete(endpoint + "/" + result.json()["id"], headers=host).status_code == 200
    assert c.get(public).status_code == 404


def test_guest_retry_and_owner_history_reflect_current_state(api):
    c, factory = api
    host = owner(c)
    public = listing(c, host, home(c, host))
    inbox = "/api/v1/booking-requests"
    for state in ("expired", "declined", "accepted"):
        _, contact, receipt = request_quote(c, public, key=state)
        row, = c.get(inbox, headers=host).json()
        if state == "expired":
            with factory.begin() as db:
                db.get(BookingRequest, row["id"]).expires_at = direct_booking.utc_now() - timedelta(seconds=1)
            assert c.post(f"{inbox}/{row['id']}/accept", headers=host, json={}).status_code == 409
        else:
            action = "accept" if state == "accepted" else "decline"
            assert c.post(f"{inbox}/{row['id']}/{action}", headers=host, json={}).status_code == 200
        assert c.get(inbox, headers=host).json() == []
        archived, = c.get(inbox, headers=host, params={"status": state}).json()
        assert archived["id"] == row["id"] and archived["status"] == state
        replay = c.post(public + "/requests", json=contact)
        assert replay.json() == {"reference": receipt["reference"], "status": state}
    outsider = owner(c, "other")
    assert c.get(inbox, headers=outsider, params={"status": "expired"}).json() == []
    with factory() as db:
        assert db.scalar(select(func.count(BookingRequest.id))) == 3
        assert db.scalar(select(func.count(Reservation.id))) == 1
        assert db.scalar(select(func.count(BookingMailEvent.id))) == 8


def test_operator_booking_mail_check_is_isolated_and_runs_once(api, monkeypatch):
    from backend.app.models.models import HostUser, AuditLog
    from backend.app.services import booking_mail_check as check

    c, factory = api
    owner(c)
    recipient = "owner-one@example.com"
    run = str(uuid4())
    monkeypatch.setattr(settings, "BOOKING_EMAIL_PROVIDER", "brevo")
    monkeypatch.setattr(settings, "BREVO_FROM_EMAIL", "booking@ginata.example")
    monkeypatch.setattr(settings, "BREVO_API_KEY", "fixture")
    monkeypatch.setattr(settings, "BOOKING_MAIL_ENABLED", False)
    calls = []
    monkeypatch.setattr(check, "send_booking_mail", lambda *args: calls.append(args) or "sent")
    check.check_booking_sender(factory, run, "unknown@example.com")
    with factory.begin() as db:
        db.scalar(select(HostUser).where(HostUser.email == recipient)).is_verified = True
    monkeypatch.setattr(settings, "BOOKING_MAIL_ENABLED", True)
    check.check_booking_sender(factory, run, recipient)
    assert not calls
    monkeypatch.setattr(settings, "BOOKING_MAIL_ENABLED", False)
    for _ in range(2):
        check.check_booking_sender(factory, run, recipient)
    assert len(calls) == 4 and len({row[3] for row in calls}) == 4
    assert all(row[0] == recipient and row[1].startswith("[Ginata test]") for row in calls)
    with factory() as db:
        assert db.get(AuditLog, run).action == "provider_accepted"
        assert db.scalar(select(func.count()).select_from(BookingMailEvent)) == 0
    monkeypatch.setattr(check, "send_booking_mail", lambda *args: calls.append(args) or "uncertain")
    check.check_booking_sender(factory, str(uuid4()), recipient)
    assert len(calls) == 5
