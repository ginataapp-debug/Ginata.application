import logging
import secrets
from datetime import timedelta
from urllib.parse import urlencode, urlsplit
from uuid import UUID

import httpx
from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from fastapi.security import HTTPAuthorizationCredentials
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from backend.app.api.deps import get_current_host, get_current_super_admin, bearer_scheme
from backend.app.api.v1.auth import _now, _issue_session, _response, _create_default_template, _require_smtp, _send_verification_email
from backend.app.core.config import _normalize_redirect_url, settings
from backend.app.core.database import Base, get_db
from backend.app.core.rate_limit import limit_auth_requests
from backend.app.core.security import hash_password, verify_password, hash_auth_token
from backend.app.models.models import HostUser, Organization, HostSession, StorageAsset
from backend.app.schemas.schemas import HostAuthResponse, HostUserResponse
from backend.app.services.email_service import send_welcome_email
from backend.app.services.storage_service import MAX_IMAGE_BYTES, delete_image, store_image
from backend.app.services.subscription_service import check_storage_limit, start_trial

router = APIRouter(prefix="/auth", tags=["Accounts"], dependencies=[Depends(limit_auth_requests)])
logger = logging.getLogger("uvicorn.error")


class GoogleAuthorize(BaseModel):
    redirect_to: str = Field(max_length=2048)
    code_challenge: str = Field(pattern=r"^[A-Za-z0-9_-]{43}$")


class GoogleExchange(BaseModel):
    code: str = Field(min_length=1, max_length=2048)
    code_verifier: str = Field(pattern=r"^[A-Za-z0-9._~-]{43,128}$")


class GoogleSignIn(GoogleExchange):
    admin_console: bool = False


def google_user(req):
    if not settings.SUPABASE_URL or not settings.SUPABASE_ANON_KEY:
        raise HTTPException(503, "Google sign-in is not configured yet")
    try:
        response = httpx.post(f"{settings.SUPABASE_URL}/auth/v1/token?grant_type=pkce", json={"auth_code": req.code, "code_verifier": req.code_verifier}, headers={"apikey": settings.SUPABASE_ANON_KEY}, timeout=30)
        if response.status_code >= 400:
            raise HTTPException(400, "Google sign-in expired or was rejected. Please try again.")
        user = response.json()["user"]
        UUID(user["id"])
        if not user.get("email_confirmed_at") or not user.get("email") or not any(i.get("provider") == "google" for i in user.get("identities", [])):
            raise HTTPException(400, "A verified Google email is required")
        return user
    except (httpx.HTTPError, KeyError, ValueError, TypeError) as exc:
        raise HTTPException(503, "Google sign-in is unavailable. Please try again.") from exc


def conflict(code, message):
    raise HTTPException(409, {"code": code, "message": message})


@router.get("/config")
def auth_config():
    return {"google_sign_in_enabled": bool(settings.SUPABASE_URL and settings.SUPABASE_ANON_KEY)}


@router.post("/google/authorize-url")
def authorize_google(req: GoogleAuthorize):
    if not settings.SUPABASE_URL or not settings.SUPABASE_ANON_KEY:
        raise HTTPException(503, "Google sign-in is not configured yet")
    try:
        redirect_to = _normalize_redirect_url(req.redirect_to)
        parsed = urlsplit(redirect_to)
    except ValueError as exc:
        raise HTTPException(400, "This sign-in redirect is not allowed") from exc
    # Ignore legacy preview entries: PKCE storage is tied to the production origin.
    preview = (parsed.hostname or "").rstrip(".").endswith(".ginata-application.pages.dev")
    if preview or parsed.query or parsed.fragment or redirect_to not in settings.AUTH_REDIRECT_URLS:
        raise HTTPException(400, "This sign-in redirect is not allowed")
    return {"url": f"{settings.SUPABASE_URL}/auth/v1/authorize?" + urlencode({"provider": "google", "redirect_to": redirect_to, "code_challenge": req.code_challenge, "code_challenge_method": "s256"})}


def _google_host(db: Session, user_id: str, email: str):
    """Resolve an already verified upstream identity without trusting email alone."""
    host = db.scalar(select(HostUser).where(HostUser.supabase_user_id == user_id).with_for_update())
    if host is None:
        host = db.scalar(select(HostUser).where(HostUser.email == email).with_for_update())
        if host and host.supabase_user_id and host.supabase_user_id != user_id:
            conflict("google_account_conflict", "This Ginata account is linked to another Google identity.")
        if host and not host.is_verified:
            conflict("link_required", "Sign in with your password first, then link Google from Account settings.")
    if host:
        if not host.is_active:
            raise HTTPException(403, "This account has been deactivated")
        if host.email.strip().lower() == email:
            host.is_verified = True
        if settings.REQUIRE_EMAIL_VERIFICATION and not host.is_verified:
            raise HTTPException(403, {
                "code": "verification_required", "verification_required": True,
                "message": "Confirm your Ginata account email before signing in.",
            })
        host.supabase_user_id, host.google_email = user_id, email
    return host


def _google_identity_collision(exc: IntegrityError) -> bool:
    # Only retry the identity uniqueness constraints, not unrelated DB failures.
    original = exc.orig
    if getattr(original, "sqlstate", None) == "23505" or getattr(original, "pgcode", None) == "23505":
        return getattr(getattr(original, "diag", None), "constraint_name", None) in {
            "ix_host_users_email", "host_users_email_key",
            "host_users_supabase_user_id_key", "uq_host_supabase_id",
        }
    return str(original) in {
        "UNIQUE constraint failed: host_users.email",
        "UNIQUE constraint failed: host_users.supabase_user_id",
    }


@router.post("/google", response_model=HostAuthResponse)
def sign_in_google(req: GoogleSignIn, db: Session = Depends(get_db)):
    user = google_user(req)
    email = user["email"].strip().lower()
    if req.admin_console:
        host = db.scalar(select(HostUser).where(HostUser.supabase_user_id == user["id"]))
        org = db.get(Organization, host.organization_id) if host else None
        if host is None or not host.is_active or not host.is_verified or org is None or not org.is_active:
            raise HTTPException(403, "Choose your linked Super Admin Google account.")
        get_current_super_admin(host)
    else:
        host = _google_host(db, user["id"], email)
    created = False
    trial_sub = None
    if host is None:
        name = str((user.get("user_metadata") or {}).get("full_name") or email.split("@")[0])[:200]
        org = Organization(name=f"{name}'s Estates", email=email, country="Kenya", currency="KES")
        db.add(org)
        db.flush()
        _create_default_template(db, org)
        trial_sub = start_trial(db, org.id)
        host = HostUser(organization_id=org.id, email=email, full_name=name, password_hash="", salt="", is_active=True, is_verified=True, supabase_user_id=user["id"], google_email=email)
        db.add(host)
        try:
            db.flush()
            created = True
        except IntegrityError as exc:
            # Roll back provisioning; the single-use PKCE code cannot be exchanged again.
            db.rollback()
            if not _google_identity_collision(exc):
                raise
            host = _google_host(db, user["id"], email)
            if host is None:
                raise
    db.flush()
    token = _issue_session(db, host)
    db.commit()
    if created and trial_sub is not None:
        send_welcome_email(host.email, host.full_name, trial_ends_at=trial_sub.trial_ends_at)
    response = _response(host, token, "Signed in securely with Google")
    response.account_created = created
    return response


@router.post("/google/link")
def link_google(req: GoogleExchange, host: HostUser = Depends(get_current_host), db: Session = Depends(get_db)):
    user = google_user(req)
    host_id = host.id
    host = db.scalar(
        select(HostUser).where(HostUser.id == host_id).with_for_update()
        .execution_options(populate_existing=True)
    )
    if host is None or not host.is_active:
        raise HTTPException(401, "Sign in again before linking Google.")
    other = db.scalar(select(HostUser.id).where(
        HostUser.supabase_user_id == user["id"], HostUser.id != host.id
    ))
    if other or (host.supabase_user_id and host.supabase_user_id != user["id"]):
        conflict("google_account_conflict", "This Google identity is already linked to another account")
    google_email = user["email"].strip().lower()
    host.supabase_user_id, host.google_email = user["id"], google_email
    if google_email == host.email.strip().lower():
        host.is_verified = True
    try:
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        if not _google_identity_collision(exc):
            raise
        conflict("google_account_conflict", "This Google identity is already linked to another account")
    return {"success": True, "google_email": google_email}


@router.delete("/google/link")
def unlink_google(host: HostUser = Depends(get_current_host), db: Session = Depends(get_db)):
    if not host.has_password:
        raise HTTPException(400, "Set a password before unlinking Google")
    host.supabase_user_id, host.google_email = None, None
    db.execute(delete(HostSession).where(HostSession.host_id == host.id))
    db.commit()
    return {"success": True, "message": "Google unlinked. Sign in again with your password."}


class ForgotPassword(BaseModel):
    email: EmailStr


class ResetPassword(ForgotPassword):
    code: str = Field(pattern=r"^[0-9]{6}$")
    new_password: str = Field(min_length=10, max_length=1024)


class ChangePassword(BaseModel):
    current_password: str | None = Field(default=None, max_length=1024)
    new_password: str = Field(min_length=10, max_length=1024)


@router.post("/password/forgot")
def forgot_password(req: ForgotPassword, db: Session = Depends(get_db)):
    _require_smtp()
    host = db.scalar(select(HostUser).where(HostUser.email == str(req.email).lower(), HostUser.is_active.is_(True)).with_for_update())
    if host:
        code = f"{secrets.randbelow(1_000_000):06d}"
        host.reset_code_hash, host.reset_code_salt = hash_password(code)
        host.reset_expires_at, host.reset_attempts = _now() + timedelta(minutes=30), 0
        try:
            _send_verification_email(host.email, code, purpose="reset")
            db.commit()
        except HTTPException:
            db.rollback()
            logger.warning("Password recovery email could not be delivered")
    return {"success": True, "message": "If an account exists for that email, a reset code has been sent."}


@router.post("/password/reset")
def reset_password(req: ResetPassword, db: Session = Depends(get_db)):
    host = db.scalar(select(HostUser).where(HostUser.email == str(req.email).lower()).with_for_update())
    invalid = "Reset code is invalid or expired. Request a new code."
    if not host or not host.is_active or not host.reset_expires_at or host.reset_expires_at <= _now() or host.reset_attempts >= 5:
        raise HTTPException(400, invalid)
    if not verify_password(req.code, host.reset_code_salt, host.reset_code_hash):
        host.reset_attempts += 1
        db.commit()
        raise HTTPException(400, invalid)
    host.password_hash, host.salt = hash_password(req.new_password)
    host.reset_code_hash, host.reset_code_salt, host.reset_expires_at = None, None, None
    db.execute(delete(HostSession).where(HostSession.host_id == host.id))
    db.commit()
    return {"success": True, "message": "Password updated. Sign in with your new password."}


def require_password(host, password):
    if host.has_password and (not password or not verify_password(password, host.salt, host.password_hash)):
        raise HTTPException(400, "Your current password is incorrect")


@router.post("/password/change")
def change_password(req: ChangePassword, host: HostUser = Depends(get_current_host), credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme), db: Session = Depends(get_db)):
    require_password(host, req.current_password)
    host.password_hash, host.salt = hash_password(req.new_password)
    host.reset_code_hash, host.reset_code_salt, host.reset_expires_at = None, None, None
    db.execute(delete(HostSession).where(HostSession.host_id == host.id, HostSession.token_hash != hash_auth_token(credentials.credentials)))
    db.commit()
    return {"success": True, "message": "Password updated. Other device sessions have been revoked."}


@router.post("/logout-all")
def logout_all(host: HostUser = Depends(get_current_host), db: Session = Depends(get_db)):
    db.execute(delete(HostSession).where(HostSession.host_id == host.id))
    db.commit()
    return {"success": True}


@router.post("/avatar", response_model=HostUserResponse)
def upload_avatar(file: UploadFile = File(...), host: HostUser = Depends(get_current_host), db: Session = Depends(get_db)):
    try:
        data = file.file.read(MAX_IMAGE_BYTES + 1)
        check_storage_limit(db, host.organization_id, len(data))
        key, url = store_image(data, host.organization_id)
        previous = host.avatar_url
        host.avatar_url = url
        db.add(
            StorageAsset(
                key=key,
                organization_id=host.organization_id,
                asset_kind="host_avatar",
                size_bytes=len(data),
                is_public=True,
            )
        )
        if previous and previous != url:
            old_key = previous.split("?")[0].rstrip("/").rsplit("/", 1)[-1]
            asset = db.get(StorageAsset, old_key)
            if asset is not None and asset.organization_id == host.organization_id:
                db.delete(asset)
                delete_image(old_key)
        db.commit()
        return host
    finally:
        file.file.close()


@router.delete("/avatar", response_model=HostUserResponse)
def remove_avatar(host: HostUser = Depends(get_current_host), db: Session = Depends(get_db)):
    host.avatar_url = None
    db.commit()
    return host


class DeleteAccount(BaseModel):
    confirm: str
    password: str | None = Field(default=None, max_length=1024)


@router.post("/account/delete")
def delete_account(req: DeleteAccount, host: HostUser = Depends(get_current_host), credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme), db: Session = Depends(get_db)):
    if req.confirm != "DELETE":
        raise HTTPException(400, "Type DELETE to confirm permanent account deletion")
    require_password(host, req.password)
    session = db.scalar(select(HostSession).where(HostSession.token_hash == hash_auth_token(credentials.credentials)))
    if not host.has_password and session.created_at < _now() - timedelta(minutes=10):
        raise HTTPException(400, "Sign out and sign in with Google again before deleting your account")
    db.scalar(select(Organization).where(Organization.id == host.organization_id).with_for_update())
    last_host = db.scalar(select(HostUser.id).where(HostUser.organization_id == host.organization_id, HostUser.id != host.id)) is None
    scopes = {}
    for table in Base.metadata.sorted_tables:
        if table.name == "organizations":
            scopes[table.name] = table.c.id == host.organization_id if last_host else None
        elif "organization_id" in table.c:
            scopes[table.name] = table.c.organization_id == host.organization_id if last_host else (table.c.id == host.id if table.name == "host_users" else None)
        else:
            conditions = []
            for fk in table.foreign_keys:
                parent = fk.column.table
                condition = scopes.get(parent.name)
                if condition is not None:
                    conditions.append(fk.parent.in_(select(fk.column).where(condition)))
            if conditions:
                from sqlalchemy import or_
                scopes[table.name] = or_(*conditions)
    if host.supabase_user_id:
        if not settings.SUPABASE_SERVICE_ROLE_KEY:
            raise HTTPException(503, "Account deletion requires server-side Supabase configuration")
        try:
            response = httpx.delete(f"{settings.SUPABASE_URL}/auth/v1/admin/users/{host.supabase_user_id}", headers={"Authorization": f"Bearer {settings.SUPABASE_SERVICE_ROLE_KEY}", "apikey": settings.SUPABASE_SERVICE_ROLE_KEY}, timeout=30)
            if response.status_code not in (200, 204, 404):
                raise HTTPException(503, "Account deletion could not be completed. Please try again.")
        except httpx.HTTPError as exc:
            raise HTTPException(503, "Account deletion is unavailable") from exc
    for table in reversed(Base.metadata.sorted_tables):
        condition = scopes.get(table.name)
        if condition is not None:
            db.execute(delete(table).where(condition))
    db.commit()
    return {"success": True, "deleted_organization": last_host}
