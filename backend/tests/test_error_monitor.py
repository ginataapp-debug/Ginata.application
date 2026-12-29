from fastapi import FastAPI, Response
from fastapi.testclient import TestClient
import pytest
from backend.app.services.error_monitor import configure


def test_off_by_default(monkeypatch):
    monkeypatch.delenv("GINATA_ENABLE_SENTRY", raising=False)
    app = FastAPI()
    configure(app)
    assert not app.user_middleware


def test_synthetic_errors_only(monkeypatch):
    sdk = pytest.importorskip("sentry_sdk")
    captured = []

    class Sink(sdk.transport.Transport):
        def capture_envelope(self, envelope):
            captured.append(envelope.get_event())

    build = sdk.Client
    monkeypatch.setattr(sdk, "Client", lambda **kw: build(transport=Sink(), **kw))
    monkeypatch.setenv("GINATA_SENTRY_DSN", "https://abcd@o123.ingest.sentry.io/45")
    monkeypatch.setenv("GINATA_ENABLE_SENTRY", "true")
    app = FastAPI()
    configure(app)

    @app.get("/{status}")
    def example(status: int):
        if status == 500:
            raise RuntimeError("private details")
        return Response(status_code=status)

    with TestClient(app, raise_server_exceptions=False) as client:
        for status in [200, 401, 503, 500]:
            assert client.get(f"/{status}?secret=private").status_code == status
    assert [e["message"] for e in captured] == ["Backend server error", "Backend exception"]
    for event in captured:
        assert set(event) == {"event_id", "timestamp", "level", "message", "platform"}
        assert "private" not in str(event)
