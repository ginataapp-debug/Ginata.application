import html
import re
from datetime import datetime, timedelta, timezone
from typing import List, Optional

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.app.api.deps import get_current_host, get_current_org_id
from backend.app.core.config import settings
from backend.app.core.database import get_db
from backend.app.core.security import generate_auth_token, hash_auth_token
from backend.app.models.models import HostSession, HostUser, Organization, StaffInvite, StorageAsset
from backend.app.schemas.schemas import (
    OrganizationResponse,
    OrganizationUpdate,
    StaffInviteCreate,
    StaffInviteResponse,
    StaffMemberResponse,
    StaffMemberUpdate,
)
from backend.app.services.audit_service import log_audit_event
from backend.app.services.email_service import send_email
from backend.app.services.staff_service import release_staff_work
from backend.app.services.storage_service import MAX_IMAGE_BYTES, delete_image, store_image
from backend.app.services.subscription_service import (
    can_organizations_manage_staff,
    can_organizations_upload_logo,
    can_organizations_use_custom_branding,
    check_storage_limit,
    get_plan_config,
    get_subscription,
)

router = APIRouter(prefix="/organization", tags=["Organization"])

PRESET_BRAND_COLORS = (
    "#003329",
    "#1F3A5F",
    "#5B3A29",
    "#6B1D2A",
    "#2F4F4F",
    "#4A3B6B",
    "#7A4E2D",
    "#111827",
)
HEX_COLOR = re.compile(r"^#[0-9A-Fa-f]{6}$")
INVITE_TTL_DAYS = 7


def _now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _get_org(db: Session, org_id: str) -> Organization:
    org = db.get(Organization, org_id)
    if not org:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Organization not found")
    return org


def _branding_state(db: Session, org_id: str) -> dict:
    sub, effective_plan = get_subscription(db, org_id)
    cfg = get_plan_config(db, effective_plan)
    org = _get_org(db, org_id)
    return {
        "plan": effective_plan,
        "plan_name": cfg["name"],
        "entitlements": {
            "standard_branding": bool(cfg["features"].get("standard_branding", True)),
            "logo_upload": bool(cfg["features"].get("logo_upload", False)),
            "custom_branding": bool(cfg["features"].get("custom_branding", False)),
            "custom_documents": bool(cfg["features"].get("custom_documents", False)),
        },
        "preset_colors": list(PRESET_BRAND_COLORS),
        "brand_color": org.brand_color or "#003329",
        "avatar_initials": org.avatar_initials or _initials(org.name),
        "logo_url": org.logo_url,
    }


def _initials(name: str) -> str:
    parts = [part for part in (name or "").split() if part]
    if not parts:
        return "G"
    if len(parts) == 1:
        return parts[0][:2].upper()
    return (parts[0][0] + parts[1][0]).upper()


def _invite_response(invite: StaffInvite, invite_url: Optional[str] = None) -> StaffInviteResponse:
    return StaffInviteResponse(
        id=invite.id,
        email=invite.email,
        full_name=invite.full_name,
        role=invite.role,
        permissions=list(invite.permissions or []),
        status=invite.status,
        expires_at=invite.expires_at,
        accepted_at=invite.accepted_at,
        created_at=invite.created_at,
        invite_url=invite_url,
    )


@router.get("", response_model=OrganizationResponse)
def get_current_organization(
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    return _get_org(db, org_id)


@router.patch("", response_model=OrganizationResponse)
def update_current_organization(
    update_in: OrganizationUpdate,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    org = _get_org(db, org_id)

    if update_in.brand_color is not None:
        color = update_in.brand_color.strip()
        if not HEX_COLOR.fullmatch(color):
            raise HTTPException(status_code=422, detail="Brand colour must be a six-digit hex value such as #003329.")
        changing_color = color.lower() != (org.brand_color or "").lower()
        if changing_color and color.upper() not in PRESET_BRAND_COLORS:
            if not can_organizations_use_custom_branding(db, org_id):
                raise HTTPException(
                    status_code=403,
                    detail={
                        "code": "plan_required",
                        "feature": "custom_branding",
                        "message": "Custom brand colours require the Pro or Premium plan. Starter hosts can choose a preset colour.",
                        "preset_colors": list(PRESET_BRAND_COLORS),
                    },
                )
        org.brand_color = color

    if update_in.logo_url is not None:
        new_logo = update_in.logo_url.strip() or None
        if new_logo and new_logo != org.logo_url and not can_organizations_upload_logo(db, org_id):
            raise HTTPException(
                status_code=403,
                detail={
                    "code": "plan_required",
                    "feature": "logo_upload",
                    "message": "Logo upload requires the Pro or Premium plan.",
                },
            )
        org.logo_url = new_logo

    if update_in.name is not None:
        org.name = update_in.name.strip()
    if update_in.currency is not None:
        org.currency = update_in.currency
    if update_in.tax_id is not None:
        org.tax_id = update_in.tax_id
    if update_in.phone is not None:
        org.phone = update_in.phone
    if update_in.email is not None:
        org.email = update_in.email
    if update_in.address is not None:
        org.address = update_in.address
    if update_in.city is not None:
        org.city = update_in.city
    if update_in.country is not None:
        org.country = update_in.country
    if update_in.owner_name is not None:
        org.owner_name = update_in.owner_name
    if update_in.description is not None:
        org.description = update_in.description
    if update_in.payment_details is not None:
        org.payment_details = update_in.payment_details
    if update_in.document_preferences is not None:
        org.document_preferences = update_in.document_preferences
    if update_in.avatar_initials is not None:
        initials = update_in.avatar_initials.strip().upper()
        if len(initials) > 3:
            raise HTTPException(status_code=422, detail="Avatar initials can be up to three characters.")
        org.avatar_initials = initials or _initials(org.name)

    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="organization",
        entity_id=org.id,
        action="updated_organization_profile",
        actor_name="Host",
        details={"name": org.name, "email": org.email, "city": org.city},
    )
    db.commit()
    db.refresh(org)
    return org


@router.get("/branding")
def get_branding(
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Current branding and the entitlements that govern which options are editable."""
    return _branding_state(db, org_id)


@router.post("/logo", status_code=status.HTTP_201_CREATED)
def upload_organization_logo(
    file: UploadFile = File(...),
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Upload a host logo (Pro/Premium). Existing logos are preserved on downgrade."""
    if not can_organizations_upload_logo(db, org_id):
        raise HTTPException(
            status_code=403,
            detail={
                "code": "plan_required",
                "feature": "logo_upload",
                "message": "Logo upload requires the Pro or Premium plan.",
            },
        )
    org = _get_org(db, org_id)
    try:
        data = file.file.read(MAX_IMAGE_BYTES + 1)
    finally:
        file.file.close()
    check_storage_limit(db, org_id, len(data))
    key, url = store_image(data, org_id)
    db.add(
        StorageAsset(
            key=key,
            organization_id=org_id,
            asset_kind="org_logo",
            size_bytes=len(data),
            is_public=True,
        )
    )
    previous = org.logo_url
    org.logo_url = url
    if previous and previous != url:
        old_key = previous.split("?")[0].rstrip("/").rsplit("/", 1)[-1]
        asset = db.get(StorageAsset, old_key)
        if asset is not None and asset.organization_id == org_id:
            db.delete(asset)
            delete_image(old_key)
    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="organization",
        entity_id=org_id,
        action="uploaded_logo",
        actor_name="Host",
        details={"filename": key},
    )
    db.commit()
    return {"success": True, "logo_url": url, "filename": key}


@router.delete("/logo")
def remove_organization_logo(
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    org = _get_org(db, org_id)
    previous = org.logo_url
    org.logo_url = None
    if previous:
        key = previous.split("?")[0].rstrip("/").rsplit("/", 1)[-1]
        asset = db.get(StorageAsset, key)
        if asset is not None and asset.organization_id == org_id:
            db.delete(asset)
            delete_image(key)
    db.commit()
    return {"success": True, "logo_url": None}


# --- Staff accounts and permissions (Premium) ---
def _require_owner(host: HostUser) -> None:
    if (host.role or "owner").lower() != "owner":
        raise HTTPException(status_code=403, detail="Only the organisation owner can manage staff.")


def _require_staff_plan(db: Session, org_id: str) -> None:
    if not can_organizations_manage_staff(db, org_id):
        raise HTTPException(
            status_code=403,
            detail={
                "code": "plan_required",
                "feature": "staff_accounts",
                "message": "Staff accounts and permissions require the Premium plan.",
            },
        )


@router.get("/staff")
def list_staff(
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    """Only the owner may view member details and invitation history."""
    _require_owner(host)
    org_id = host.organization_id
    members = db.execute(
        select(HostUser)
        .where(HostUser.organization_id == org_id)
        .order_by(HostUser.created_at.asc())
    ).scalars().all()
    invites = db.execute(
        select(StaffInvite)
        .where(StaffInvite.organization_id == org_id)
        .order_by(StaffInvite.created_at.desc())
    ).scalars().all()
    return {
        "members": [
            StaffMemberResponse(
                id=member.id,
                email=member.email,
                full_name=member.full_name,
                phone=member.phone,
                role=member.role or "owner",
                permissions=list(member.permissions or []),
                is_active=bool(member.is_active),
                is_verified=bool(member.is_verified),
                last_login_at=member.last_login_at,
                created_at=member.created_at,
            )
            for member in members
        ],
        "invites": [_invite_response(invite) for invite in invites],
        "entitlements": {
            "staff_accounts": can_organizations_manage_staff(db, org_id),
            "permissions": [
                "properties",
                "reservations",
                "guests",
                "finances",
                "reports",
                "messages",
                "documents",
                "settings",
            ],
        },
    }


@router.post("/staff/invite", response_model=StaffInviteResponse, status_code=status.HTTP_201_CREATED)
def invite_staff_member(
    req: StaffInviteCreate,
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    _require_owner(host)
    _require_staff_plan(db, host.organization_id)
    email = str(req.email).strip().lower()

    # Serialize concurrent owner submissions before checking for a pending invite.
    org = db.execute(
        select(Organization).where(Organization.id == host.organization_id).with_for_update()
    ).scalar_one()
    existing_user = db.execute(select(HostUser).where(HostUser.email == email)).scalar_one_or_none()
    if existing_user is not None:
        raise HTTPException(status_code=409, detail="A host account with this email already exists.")
    pending = db.scalars(
        select(StaffInvite).where(
            StaffInvite.organization_id == host.organization_id,
            StaffInvite.email == email,
            StaffInvite.status == "pending",
        ).with_for_update()
    ).all()
    now = _now()
    for previous in pending:
        if previous.expires_at > now:
            raise HTTPException(status_code=409, detail="An invitation is already pending for this email address.")
        previous.status = "expired"

    token = generate_auth_token()
    invite = StaffInvite(
        organization_id=host.organization_id,
        invited_by_host_id=host.id,
        email=email,
        full_name=req.full_name.strip(),
        role=req.role,
        permissions=list(req.permissions),
        token_hash=hash_auth_token(token),
        status="pending",
        expires_at=_now() + timedelta(days=INVITE_TTL_DAYS),
    )
    db.add(invite)
    db.flush()

    invite_url = f"{settings.APP_URL.rstrip('/')}/app/?invite={token}"
    org_name = " ".join(org.name.splitlines())
    inviter = host.full_name or "Your host"
    response = _invite_response(invite, invite_url)
    log_audit_event(
        db=db,
        organization_id=host.organization_id,
        entity_type="staff_invite",
        entity_id=invite.id,
        action="invited_staff",
        actor_name=host.full_name,
        details={"email": email, "role": req.role, "permissions": req.permissions},
    )
    db.commit()
    # Commit the invitation before delivery so the link works immediately and
    # slow mail requests do not hold the organisation lock or database connection.
    email_sent = send_email(
        email,
        f"You have been invited to {org_name} on Ginata",
        "Join your team on Ginata",
        (
            f"<p>{html.escape(inviter)} invited you to manage {html.escape(org_name)} on Ginata as "
            f"<strong>{req.role}</strong>.</p><p>This invitation expires in {INVITE_TTL_DAYS} days. "
            "Create your account using this email address to accept.</p>"
        ),
        action_url=invite_url,
        action_label="Accept invitation",
        plain_text=(
            f"{inviter} invited you to join {org_name} on Ginata as {req.role}.\n\n"
            f"Accept within {INVITE_TTL_DAYS} days using the invited email address.\n{invite_url}"
        ),
    )
    return response.model_copy(update={"email_sent": email_sent})


@router.patch("/staff/{host_id}", response_model=StaffMemberResponse)
def update_staff_member(
    host_id: str,
    req: StaffMemberUpdate,
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    _require_owner(host)
    _require_staff_plan(db, host.organization_id)
    if host_id == host.id:
        raise HTTPException(status_code=400, detail="You cannot change your own owner permissions.")
    member = db.execute(
        select(HostUser).where(
            HostUser.id == host_id,
            HostUser.organization_id == host.organization_id,
        ).with_for_update()
    ).scalar_one_or_none()
    if member is None:
        raise HTTPException(status_code=404, detail="Staff member not found")
    if (member.role or "owner").lower() == "owner":
        raise HTTPException(status_code=400, detail="The organisation owner cannot be modified.")

    if req.role is not None:
        member.role = req.role
    if req.permissions is not None:
        member.permissions = list(req.permissions)
    if req.is_active is not None:
        member.is_active = req.is_active
        if not req.is_active:
            db.query(HostSession).filter(HostSession.host_id == member.id).delete()
    if req.is_active is False or req.role == "viewer":
        release_staff_work(db, member, remove_properties=req.is_active is False)

    log_audit_event(
        db=db,
        organization_id=host.organization_id,
        entity_type="host_user",
        entity_id=member.id,
        action="updated_staff_permissions",
        actor_name=host.full_name,
        details={"role": member.role, "permissions": member.permissions, "is_active": member.is_active},
    )
    db.commit()
    db.refresh(member)
    return StaffMemberResponse(
        id=member.id,
        email=member.email,
        full_name=member.full_name,
        phone=member.phone,
        role=member.role or "staff",
        permissions=list(member.permissions or []),
        is_active=bool(member.is_active),
        is_verified=bool(member.is_verified),
        last_login_at=member.last_login_at,
        created_at=member.created_at,
    )


@router.delete("/staff/{host_id}")
def deactivate_staff_member(
    host_id: str,
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    _require_owner(host)
    _require_staff_plan(db, host.organization_id)
    if host_id == host.id:
        raise HTTPException(status_code=400, detail="You cannot deactivate your own owner account.")
    member = db.execute(
        select(HostUser).where(
            HostUser.id == host_id,
            HostUser.organization_id == host.organization_id,
        ).with_for_update()
    ).scalar_one_or_none()
    if member is None:
        raise HTTPException(status_code=404, detail="Staff member not found")
    if (member.role or "owner").lower() == "owner":
        raise HTTPException(status_code=400, detail="The organisation owner cannot be deactivated.")
    member.is_active = False
    db.query(HostSession).filter(HostSession.host_id == member.id).delete()
    release_staff_work(db, member, remove_properties=True)
    log_audit_event(
        db=db,
        organization_id=host.organization_id,
        entity_type="host_user",
        entity_id=member.id,
        action="deactivated_staff",
        actor_name=host.full_name,
        details={"email": member.email},
    )
    db.commit()
    return {"success": True, "message": "Staff member deactivated. Their session has been revoked."}


@router.delete("/staff/invites/{invite_id}")
def revoke_staff_invite(
    invite_id: str,
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    _require_owner(host)
    invite = db.execute(
        select(StaffInvite).where(
            StaffInvite.id == invite_id,
            StaffInvite.organization_id == host.organization_id,
        ).with_for_update()
    ).scalar_one_or_none()
    if invite is None:
        raise HTTPException(status_code=404, detail="Invitation not found")
    if invite.status != "pending":
        raise HTTPException(status_code=409, detail="Only pending invitations can be revoked.")
    invite.status = "revoked"
    db.commit()
    return {"success": True, "message": "Invitation revoked."}
