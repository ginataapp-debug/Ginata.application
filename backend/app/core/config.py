import os
import secrets
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Literal
from urllib.parse import urlsplit

from pydantic import AwareDatetime, BaseModel, Field, model_validator

BASE_DIR = Path(__file__).resolve().parent.parent.parent

# Cache for the generated SECRET_KEY to ensure consistency across the session
_cached_secret_key: str | None = None


def _get_cached_secret_key() -> str:
    """Get or generate a persistent SECRET_KEY for this session."""
    global _cached_secret_key
    if _cached_secret_key is not None:
        return _cached_secret_key
    key = os.getenv("SECRET_KEY")
    if key:
        _cached_secret_key = key
        return key

    env = os.getenv("ENVIRONMENT", "development").lower()
    if env in ("production", "staging"):
        raise RuntimeError(
            "SECRET_KEY environment variable must be set in production/staging!"
        )

    # Generate a secure random key for development/testing
    _cached_secret_key = secrets.token_urlsafe(32)
    print(
        "WARNING: SECRET_KEY not set in environment. Generated temporary key for this session. "
        "Set SECRET_KEY environment variable in production!",
        file=sys.stderr
    )
    return _cached_secret_key


def _normalize_redirect_url(value: str) -> str:
    value = value.strip()
    if not value:
        return value
    parsed = urlsplit(value)
    if parsed.scheme in ("http", "https") and parsed.netloc and parsed.path in ("", "/", "/app", "/app/"):
        path = "/app/" if parsed.path.startswith("/app") else "/"
        return parsed._replace(path=path).geturl()
    return value


def _generate_secret_key() -> str:
    """Generate a secure random secret key if not provided via environment variable."""
    key = secrets.token_urlsafe(32)
    print(f"WARNING: SECRET_KEY not set in environment. Generated temporary key for this session. "
          f"Set SECRET_KEY environment variable in production!", file=sys.stderr)
    return key


def _production_web() -> bool:
    # Legacy Render deployments can omit ENVIRONMENT. Never infer from a request.
    env = os.getenv("ENVIRONMENT", "").strip().lower()
    if env:
        return env == "production"
    return os.getenv("RENDER_EXTERNAL_HOSTNAME") == "ginata-backend.onrender.com"


def _get_default_cors_origins() -> str:
    """Get default CORS origins based on environment."""
    env = os.getenv("ENVIRONMENT", "development").lower()
    if _production_web():
        # Production: only specific domains
        return "https://ginata-application.pages.dev,https://ginata-backend.onrender.com,https://ginata.co.ke"
    elif env == "staging":
        # Staging: limited local access for testing
        return "https://ginata-staging.pages.dev,https://localhost:3000"
    else:
        # Development/testing: localhost access
        return "https://ginata-application.pages.dev,http://localhost:3000,http://127.0.0.1:3000,http://localhost:8080,http://127.0.0.1:8080"


def _get_default_cors_regex() -> str:
    """Get default CORS origin regex based on environment."""
    env = os.getenv("ENVIRONMENT", "development").lower()
    if _production_web():
        # Production: only ginata domains
        return r"^https://(ginata-application\.pages\.dev|ginata-backend\.onrender\.com)$"
    elif env == "staging":
        # Staging: ginata domains and localhost for testing
        return r"^https?://(ginata-application\.pages\.dev|ginata-backend\.onrender\.com|localhost|127\.0\.0\.1)(:\d+)?$"
    else:
        # Development/testing: more permissive for local development
        return r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$"


def get_cors_origins() -> list[str]:
    """Get CORS origins based on environment."""
    return [
        origin.strip().rstrip("/")
        for origin in _get_default_cors_origins().split(",") if origin.strip() and origin.strip() != "*"
    ]


def get_cors_regex() -> str:
    """Get CORS regex based on environment."""
    return _get_default_cors_regex()


def _web_url(name: str, default: str) -> str:
    url = os.getenv(name, default).rstrip("/")
    if _production_web():
        if url == "https://ginata-application.pages.dev" or (
            name == "APP_URL" and url in ("", "http://localhost:8000")
        ):
            return "https://ginata.co.ke"
    return url


class Settings(BaseModel):
    model_config = {"validate_assignment": True}

    PROJECT_NAME: str = "Ginata Property Management"
    API_V1_STR: str = "/api/v1"
    DATABASE_URL: str = os.getenv("DATABASE_URL", f"sqlite:///{BASE_DIR}/ginata.db")
    DEFAULT_CURRENCY: str = "KES"
    STORAGE_DIR: Path = BASE_DIR / "storage"
    DOCUMENTS_DIR: Path = BASE_DIR / "storage" / "documents"
    UPLOADS_DIR: Path = BASE_DIR / "storage" / "uploads"
    STATIC_DIR: Path = BASE_DIR / "app" / "static"
    DEFAULT_ORG_ID: str = "org-ginata-prime"
    APP_URL: str = Field(default_factory=lambda: _web_url("APP_URL", "http://localhost:8000"))
    PUBLIC_LISTING_BASE_URL: str = Field(default_factory=lambda: _web_url("PUBLIC_LISTING_BASE_URL", ""))
    AUTH_SESSION_TTL_HOURS: int = Field(default=int(os.getenv("AUTH_SESSION_TTL_HOURS", "168")), validate_default=True, ge=1, le=8760)
    REQUIRE_EMAIL_VERIFICATION: bool = os.getenv("REQUIRE_EMAIL_VERIFICATION", "false").lower() == "true"
    SIGNUP_EMAIL_VERIFICATION_FROM: AwareDatetime | None = Field(
        default_factory=lambda: os.getenv("SIGNUP_EMAIL_VERIFICATION_FROM") or None,
        validate_default=True,
    )

    EMAIL_OTP_TTL_MINUTES: int = Field(default=int(os.getenv("EMAIL_OTP_TTL_MINUTES", "10")), validate_default=True, ge=1, le=60)
    EMAIL_OTP_MAX_ATTEMPTS: int = Field(default=int(os.getenv("EMAIL_OTP_MAX_ATTEMPTS", "5")), validate_default=True, ge=1, le=10)
    EMAIL_OTP_RESEND_SECONDS: int = Field(default=int(os.getenv("EMAIL_OTP_RESEND_SECONDS", "60")), validate_default=True, ge=1)
    EMAIL_PROVIDER: Literal["smtp", "gmail", "brevo"] = Field(
        default=os.getenv("EMAIL_PROVIDER", "smtp").strip().lower(), validate_default=True,
    )
    GMAIL_CLIENT_ID: str = os.getenv("GMAIL_CLIENT_ID", "").strip()
    GMAIL_CLIENT_SECRET: str = os.getenv("GMAIL_CLIENT_SECRET", "").strip()
    GMAIL_REFRESH_TOKEN: str = os.getenv("GMAIL_REFRESH_TOKEN", "").strip()
    GMAIL_FROM_EMAIL: str = os.getenv("GMAIL_FROM_EMAIL", "").strip()
    # Set only after the startup schema check.
    booking_schema_ready: bool = False
    STOREFRONT_SHARING: bool = os.getenv("STOREFRONT_SHARING", "false").lower() == "true"
    DIRECT_BOOKING_ENABLED: bool = os.getenv("DIRECT_BOOKING_ENABLED", "false").lower() == "true"
    BOOKING_MAIL_ENABLED: bool = os.getenv("BOOKING_MAIL_ENABLED", "false").lower() == "true"
    BOOKING_EMAIL_PROVIDER: Literal["gmail", "brevo"] = Field(
        default=os.getenv("BOOKING_EMAIL_PROVIDER", "gmail").strip().lower(), validate_default=True,
    )
    BREVO_API_KEY: str = os.getenv("BREVO_API_KEY", "").strip()
    BREVO_FROM_EMAIL: str = os.getenv("BREVO_FROM_EMAIL", "").strip()
    SMTP_HOST: str = os.getenv("SMTP_HOST", "")
    SMTP_PORT: int = Field(default=int(os.getenv("SMTP_PORT", "587")), validate_default=True, ge=1, le=65535)
    SMTP_USERNAME: str = os.getenv("SMTP_USERNAME", "")
    SMTP_PASSWORD: str = os.getenv("SMTP_PASSWORD", "")
    SMTP_FROM_EMAIL: str = os.getenv("SMTP_FROM_EMAIL", "")
    SMTP_FROM_NAME: str = os.getenv("SMTP_FROM_NAME", "Ginata Property Management")
    SMTP_USE_SSL: bool = os.getenv("SMTP_USE_SSL", "false").lower() == "true"
    SMTP_STARTTLS: bool = os.getenv("SMTP_STARTTLS", "true").lower() == "true"
    SKIP_DATABASE_INITIALIZATION: bool = os.getenv("SKIP_DATABASE_INITIALIZATION", "false").lower() == "true"
    SEED_DEMO_HOST: bool = os.getenv("SEED_DEMO_HOST", "false").lower() == "true"
    SUPABASE_URL: str = os.getenv("SUPABASE_URL", "").rstrip("/")
    SUPABASE_ANON_KEY: str = os.getenv("SUPABASE_ANON_KEY", "")
    SUPABASE_SERVICE_ROLE_KEY: str = os.getenv("SUPABASE_SERVICE_ROLE_KEY", "")
    SUPABASE_STORAGE_BUCKET: str = os.getenv("SUPABASE_STORAGE_BUCKET", "ginata-media")
    ADMIN_API_KEY: str = Field(default_factory=lambda: os.getenv("ADMIN_API_KEY", ""))
    GINATA_SUPER_ADMIN_EMAIL: str = os.getenv("GINATA_SUPER_ADMIN_EMAIL", "")
    SUBSCRIPTION_GRANDFATHER_BEFORE: str = os.getenv("SUBSCRIPTION_GRANDFATHER_BEFORE", "2026-11-13")
    PUBLIC_API_BASE_URL: str = os.getenv("PUBLIC_API_BASE_URL", "https://ginata-backend.onrender.com").rstrip("/")
    AUTH_REDIRECT_URLS: list[str] = Field(default_factory=lambda: [
        _normalize_redirect_url(value)
        for value in os.getenv(
            "AUTH_REDIRECT_URLS",
            "com.ginata.app://login-callback,https://ginata-application.pages.dev/,https://ginata-application.pages.dev/app/,http://localhost:3000/app/,http://127.0.0.1:3000/app/",
        ).split(",")
        if value.strip()
    ] + (["https://ginata.co.ke/app/"] if _production_web() else []))
    RATE_LIMIT_ENABLED: bool = os.getenv("RATE_LIMIT_ENABLED", "true").lower() == "true"
    TRIAL_DAYS: int = Field(default=int(os.getenv("TRIAL_DAYS", "7")), ge=1, le=90)
    GOOGLE_CLIENT_ID: str = os.getenv("GOOGLE_CLIENT_ID", "")
    GOOGLE_CLIENT_SECRET: str = os.getenv("GOOGLE_CLIENT_SECRET", "")
    GOOGLE_REDIRECT_URI: str = os.getenv(
        "GOOGLE_REDIRECT_URI", "https://ginata-backend.onrender.com/api/v1/integrations/google/callback"
    )
    GOOGLE_TOKEN_ENCRYPTION_KEY: str = os.getenv("GOOGLE_TOKEN_ENCRYPTION_KEY", "")
    GOOGLE_OAUTH_STATE_SECRET: str = os.getenv("GOOGLE_OAUTH_STATE_SECRET", "")
    GOOGLE_OAUTH_STATE_TTL_MINUTES: int = Field(
        default=int(os.getenv("GOOGLE_OAUTH_STATE_TTL_MINUTES", "10")), validate_default=True, ge=1, le=30
    )
    CALENDAR_POLL_SECONDS: int | None = Field(
        default=os.getenv("CALENDAR_POLL_SECONDS"), validate_default=True, ge=0, le=86400
    )
    GOOGLE_FORMS_POLL_SECONDS: int = Field(
        default=int(os.getenv("GOOGLE_FORMS_POLL_SECONDS", "60")), validate_default=True, ge=0, le=3600
    )
    # Daraja M-Pesa configuration
    DARAJA_CONSUMER_KEY: str = os.getenv("DARAJA_CONSUMER_KEY", "")
    DARAJA_CONSUMER_SECRET: str = os.getenv("DARAJA_CONSUMER_SECRET", "")
    DARAJA_SHORTCODE: str = os.getenv("DARAJA_SHORTCODE", "")
    DARAJA_PASSKEY: str = os.getenv("DARAJA_PASSKEY", "")
    DARAJA_ENVIRONMENT: str = os.getenv("DARAJA_ENVIRONMENT", "sandbox")
    DARAJA_TRANSACTION_TYPE: str = os.getenv("DARAJA_TRANSACTION_TYPE", "CustomerPayBillOnline")
    DARAJA_CALLBACK_URL: str = os.getenv("DARAJA_CALLBACK_URL", "")
    DARAJA_CALLBACK_SECRET: str = os.getenv("DARAJA_CALLBACK_SECRET", "")
    SUBSCRIPTION_GRACE_DAYS: int = Field(default=int(os.getenv("SUBSCRIPTION_GRACE_DAYS", "3")), validate_default=True, ge=0, le=30)
    GINATA_SUPER_ADMIN_SUPABASE_ID: str = os.getenv("GINATA_SUPER_ADMIN_SUPABASE_ID", "")
    GOOGLE_FORMS_PUBSUB_TOPIC: str = os.getenv("GOOGLE_FORMS_PUBSUB_TOPIC", "")
    GOOGLE_FORMS_PUSH_TOKEN: str = os.getenv("GOOGLE_FORMS_PUSH_TOKEN", "")
    CORS_ALLOWED_ORIGINS: list[str] = Field(default_factory=get_cors_origins)
    CORS_ALLOWED_ORIGIN_REGEX: str = Field(default_factory=get_cors_regex)

    def requires_email_verification(self, created_at: datetime) -> bool:
        if self.REQUIRE_EMAIL_VERIFICATION:
            return True
        cutoff = self.SIGNUP_EMAIL_VERIFICATION_FROM
        if cutoff is None:
            return False
        if created_at.tzinfo is None:
            created_at = created_at.replace(tzinfo=timezone.utc)
        return created_at >= cutoff

    @model_validator(mode="after")
    def validate_admin_api_key_in_production(self) -> "Settings":
        """Validate ADMIN_API_KEY - raise error in production if empty."""
        env = os.getenv("ENVIRONMENT", "development").lower()
        if self.ADMIN_API_KEY == "" and env in ("production", "staging"):
            raise ValueError(
                "ADMIN_API_KEY environment variable must be set in production/staging! "
                "Super Admin endpoints require this key for security."
            )
        return self

    @property
    def SECRET_KEY(self) -> str:
        """Get SECRET_KEY from environment or generate a secure random key."""
        return _get_cached_secret_key()


# Create settings instance
settings = Settings()
