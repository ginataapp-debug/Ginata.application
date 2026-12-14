from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.testclient import TestClient

from backend.app.core.config import get_cors_origins, get_cors_regex


def test_custom_login_origin(monkeypatch):
    monkeypatch.setenv("ENVIRONMENT", "production")
    app = FastAPI()
    app.add_middleware(CORSMiddleware, allow_origins=get_cors_origins(),
                       allow_origin_regex=get_cors_regex(), allow_methods=["POST"],
                       allow_headers=["content-type"])
    with TestClient(app) as client:
        for origin, allowed in [
            ("https://ginata.co.ke", True),
            ("https://ginata-application.pages.dev", True),
            ("http://ginata.co.ke", False),
            ("https://staging.ginata.co.ke", False),
            ("https://ginata.co.ke.example.org", False),
        ]:
            result = client.options("/api/v1/auth/login", headers={
                "Origin": origin, "Access-Control-Request-Method": "POST",
                "Access-Control-Request-Headers": "content-type",
            })
            assert result.status_code == (200 if allowed else 400)
            assert result.headers.get("access-control-allow-origin") == (origin if allowed else None)
    monkeypatch.setenv("ENVIRONMENT", "staging")
    assert "https://ginata.co.ke" not in get_cors_origins()


def test_primary_links_and_google_callback(monkeypatch):
    from backend.app.core.config import Settings
    monkeypatch.setenv("ENVIRONMENT", "production")
    monkeypatch.setenv("ADMIN_API_KEY", "local-test")
    monkeypatch.setenv("APP_URL", "https://ginata-application.pages.dev/")
    monkeypatch.setenv("PUBLIC_LISTING_BASE_URL", "https://ginata-application.pages.dev")
    monkeypatch.setenv("AUTH_REDIRECT_URLS", "com.ginata.app://login-callback")
    config = Settings()
    assert config.APP_URL == config.PUBLIC_LISTING_BASE_URL == "https://ginata.co.ke"
    assert "https://ginata.co.ke/app/" in config.AUTH_REDIRECT_URLS
    assert "com.ginata.app://login-callback" in config.AUTH_REDIRECT_URLS
    monkeypatch.delenv("PUBLIC_LISTING_BASE_URL")
    assert Settings().PUBLIC_LISTING_BASE_URL == ""
    monkeypatch.setenv("ENVIRONMENT", "staging")
    assert "https://ginata.co.ke/app/" not in Settings().AUTH_REDIRECT_URLS


def test_render_without_environment(monkeypatch):
    monkeypatch.delenv("ENVIRONMENT", raising=False)
    monkeypatch.setenv("RENDER_EXTERNAL_HOSTNAME", "ginata-backend.onrender.com")
    assert "https://ginata.co.ke" in get_cors_origins()
    monkeypatch.setenv("RENDER_EXTERNAL_HOSTNAME", "ginata-staging-api.onrender.com")
    assert "https://ginata.co.ke" not in get_cors_origins()
