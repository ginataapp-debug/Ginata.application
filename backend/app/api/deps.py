from datetime import datetime, timezone
from typing import Callable, Optional
from fastapi import HTTPException, status, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.orm import Session
from sqlalchemy import select

from backend.app.core.database import get_db
from backend.app.core.config import settings
from backend.app.core.security import hash_auth_token
from backend.app.models.models import HostUser, HostSession, Organization

bearer_scheme = HTTPBearer(auto_error=False)


def get_current_host(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(bearer_scheme),
    db: Session = Depends(get_db),
) -> HostUser:
    """
    Validates the host session token issued at sign-in.
    Every org-scoped endpoint resolves its tenant from the authenticated host,
    never from a client-supplied organization header.
    """
    if credentials is None or not credentials.credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Sign in required. Please log in to your host account.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    host = db.execute(
        select(HostUser).join(HostSession, HostSession.host_id == HostUser.id).where(
            HostSession.token_hash == hash_auth_token(credentials.credentials),
            HostSession.expires_at > datetime.now(timezone.utc).replace(tzinfo=None),
            HostUser.is_active.is_(True),
        )
    ).scalar_one_or_none()
    if host is None or (not host.is_verified and settings.requires_email_verification(host.created_at)):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Your session has expired or is invalid. Please sign in again.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    org = db.get(Organization, host.organization_id)
    if org is None or not org.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This organisation account is currently suspended. Contact Ginata support.",
        )
    return host


def get_current_owner(host: HostUser = Depends(get_current_host)) -> HostUser:
    if (host.role or "owner").lower() != "owner":
        raise HTTPException(403, "Only the organisation owner can access this workspace.")
    return host


def get_current_org_id(
    host: HostUser = Depends(get_current_owner),
) -> str:
    """Enforces tenant isolation: the organization always comes from the signed-in host."""
    return host.organization_id


def require_permission(permission: str) -> Callable[[HostUser], HostUser]:
    """Enforces granular staff permission; organisation owners hold all permissions."""
    def _dependency(host: HostUser = Depends(get_current_host)) -> HostUser:
        if (host.role or "owner").lower() == "owner":
            return host
        granted = host.permissions if isinstance(host.permissions, list) else []
        if permission not in granted:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Permission '{permission}' is required for this action.",
            )
        return host
    return _dependency


def get_current_super_admin(
    host: HostUser = Depends(get_current_host),
) -> HostUser:
    """
    Validates that the authenticated host is a server-verified Super Admin.
    Never trusts client-supplied metadata or headers.
    """
    if not host.is_super_admin or (host.admin_role and host.admin_role != "super_admin"):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Super Admin access required.",
        )
    if settings.GINATA_SUPER_ADMIN_EMAIL and host.email.strip().lower() != settings.GINATA_SUPER_ADMIN_EMAIL.strip().lower():
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Super Admin identity mismatch.",
        )
    if settings.GINATA_SUPER_ADMIN_SUPABASE_ID and host.supabase_user_id != settings.GINATA_SUPER_ADMIN_SUPABASE_ID:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Super Admin account binding mismatch.",
        )
    return host


def require_admin_role(*allowed_roles: str) -> Callable[[HostUser], HostUser]:
    """Allows Super Admin or explicitly granted future admin roles (support_admin, finance_admin, operations_admin)."""
    def _dependency(host: HostUser = Depends(get_current_host)) -> HostUser:
        if host.is_super_admin and (not host.admin_role or host.admin_role == "super_admin"):
            return get_current_super_admin(host)
        if host.admin_role and host.admin_role in allowed_roles:
            return host
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Administrator access required.",
        )
    return _dependency


def get_current_host_or_super_admin(
    host: HostUser = Depends(get_current_host),
) -> HostUser:
    return host
