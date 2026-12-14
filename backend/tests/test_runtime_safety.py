import asyncio
import logging

from backend.app import main


def test_document_download_is_private():
    response = main.documents._doc_response(b"receipt", "test.pdf", "application/pdf")
    assert "no-store" in response.headers["cache-control"]
    assert response.headers["referrer-policy"] == "no-referrer"
    assert "noindex" in response.headers["x-robots-tag"]


def test_private_access_log():
    for path in ("public/forms/private123/fill", "guest-forms/tokens/private123/revoke",
                 "public/documents/private123/download", "properties/id/feed.ics?token=private123",
                 "integrations/google/callback?code=private123", "host/private123"):
        record = logging.LogRecord("uvicorn.access", 20, "", 0, "%s %s %s %s %s",
                                   ("client", "GET", "/api/v1/" + path, "1.1", 200), None)
        assert main._PrivateAccessPathFilter().filter(record)
        assert "private123" not in record.getMessage()


def test_calendar_worker_without_google(monkeypatch):
    monkeypatch.setattr(main.settings, "SKIP_DATABASE_INITIALIZATION", True)
    monkeypatch.setattr(main.settings, "GOOGLE_FORMS_POLL_SECONDS", 0)
    monkeypatch.setattr(main.settings, "CALENDAR_POLL_SECONDS", 900)
    monkeypatch.setattr(main.settings, "BOOKING_MAIL_ENABLED", False)

    async def exercise():
        for _ in range(2):
            async with main.app.router.lifespan_context(main.app):
                worker = main.app.state.calendar_poller
                assert not worker.done()
            assert worker.cancelled()

    asyncio.run(exercise())


def test_existing_mail_queue_upgrade_is_additive():
    from sqlalchemy import create_engine, inspect, text
    from backend.app.core.database import Base
    from backend.app.core.migrations import run_migrations

    engine = create_engine("sqlite://")
    try:
        with engine.begin() as conn:
            conn.execute(text("CREATE TABLE booking_mail_events (id VARCHAR(36) PRIMARY KEY, kind VARCHAR(24))"))
            conn.execute(text("INSERT INTO booking_mail_events VALUES ('existing', 'guest_accepted')"))
        Base.metadata.create_all(engine)
        run_migrations(engine)
        run_migrations(engine)
        with engine.connect() as conn:
            assert conn.execute(text("SELECT kind, guest_form_id FROM booking_mail_events")).one() == (
                "guest_accepted", None,
            )
            fk, = inspect(conn).get_foreign_keys("booking_mail_events")
            assert fk["referred_table"] == "guest_form_submissions"
    finally:
        engine.dispose()
