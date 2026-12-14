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
    monkeypatch.setattr(main.settings, "CALENDAR_POLL_SECONDS", None)

    async def exercise():
        for _ in range(2):
            await main.on_startup()
            worker = main.app.state.calendar_poller
            assert not worker.done()
            await main.on_shutdown()
            assert worker.cancelled()

    asyncio.run(exercise())


def test_postgres_timeouts_do_not_change_sqlite():
    from backend.app.core.database import connection_options
    for scheme in ("postgresql", "postgresql+psycopg", "postgresql+psycopg2"):
        options = connection_options(scheme + "://localhost/test")
        assert options["connect_args"]["connect_timeout"] == 8
        assert options["pool_timeout"] == 10
    assert connection_options("sqlite://") == {"connect_args": {"check_same_thread": False}}
