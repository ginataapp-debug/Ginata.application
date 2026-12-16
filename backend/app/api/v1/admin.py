import csv
import hmac
import io
from hashlib import sha256
from datetime import date, datetime, time, timedelta, timezone
from decimal import Decimal
from typing import Annotated, Any, Literal, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status, Header
from fastapi.responses import Response
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import select, func, or_, update
from sqlalchemy.orm import Session

from backend.app.api.deps import get_current_super_admin, require_admin_role
from backend.app.core.config import settings
from backend.app.core.database import get_db
from backend.app.models.models import (
    HostUser,
    HostSession,
    Organization,
    Subscription,
    SubscriptionPayment,
    SubscriptionPlanConfig,
    ManualPaymentVerification,
    SystemSetting,
    StaffInvite,
    AuditLog,
    Property,
    Payment,
    Invoice,
    Expense,
    Reservation,
)
from backend.app.services.audit_service import log_audit_event
from backend.app.services.daraja_service import verify_manual_payment
from backend.app.services.notification_service import notify_org, notify_subscription_changed
from backend.app.services.subscription_service import (
    get_plan_config,
    list_plan_configs,
    subscription_response,
)

router = APIRouter(prefix="/admin", tags=["Super Admin"])


def _now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


class SuperAdminResponse(BaseModel):
    success: bool
    message: str
    admin_email: str


class AdminOrganization(BaseModel):
    id: str
    name: str
    email: str
    phone: Optional[str] = None
    city: Optional[str] = None
    country: Optional[str] = None
    currency: str
    logo_url: Optional[str] = None
    created_at: datetime
    is_active: bool
    subscription_plan: str
    subscription_status: str
    property_count: int
    staff_count: int
    trial_ends_at: Optional[datetime] = None


class AdminMetric(BaseModel):
    total_hosts: int
    total_organizations: int
    active_organizations: int
    suspended_organizations: int
    total_users: int
    total_properties: int
    active_properties: int
    total_subscriptions: int
    active_starter_subscriptions: int
    active_pro_subscriptions: int
    active_premium_subscriptions: int
    active_trials: int
    trials_expiring_soon: int = 0
    expired_trials: int
    pending_payments: int
    successful_payments: int
    failed_payments: int
    verified_revenue: float
    projected_monthly_recurring_revenue: float = 0.0
    monthly_collections: float
    annual_collections: float


class AdminUser(BaseModel):
    id: str
    email: str
    full_name: str
    phone: Optional[str] = None
    role: str = "owner"
    admin_role: Optional[str] = None
    permissions: Optional[list[str]] = None
    is_active: bool
    is_verified: bool
    is_super_admin: bool
    organization_id: str
    organization_name: str
    created_at: datetime
    last_login_at: Optional[datetime] = None


class AdminSubscription(BaseModel):
    id: str
    organization_id: str
    organization_name: str
    plan: str
    status: str
    trial_ends_at: Optional[datetime] = None
    current_period_end: Optional[datetime] = None
    note: Optional[str] = None
    billing_cycle: Optional[str] = None
    auto_renew: bool = False
    property_count: int


class AdminPayment(BaseModel):
    id: str
    organization_id: str
    organization_name: str
    host_id: Optional[str] = None
    host_email: str
    plan: str
    billing_period: str
    amount: float
    currency: str
    phone_number: Optional[str] = None
    provider: str
    status: str
    callback_status: str
    activation_status: str
    subscription_activated: bool
    mpesa_receipt_number: Optional[str] = None
    submitted_receipt_reference: Optional[str] = None
    failure_reason: Optional[str] = None
    transaction_date: Optional[datetime] = None
    created_at: datetime


class ManualPaymentDecision(BaseModel):
    decision: str = Field(pattern=r"^(approve|reject|needs_info)$")
    reason: str = Field(min_length=2, max_length=1000)
    approved_amount: Optional[Decimal] = None


class AdminPlanUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=1, max_length=100)
    description: Optional[str] = None
    monthly_price_kes: Optional[Decimal] = Field(default=None, ge=0)
    annual_price_kes: Optional[Decimal] = Field(default=None, ge=0)
    max_properties: Optional[int] = Field(default=None, ge=0, le=100000)
    storage_limit_mb: Optional[int] = Field(default=None, ge=1, le=1000000)
    features: Optional[dict] = None
    is_available: Optional[bool] = None
    sort_order: Optional[int] = Field(default=None, ge=0, le=1000)


class AdminPlanCreate(AdminPlanUpdate):
    id: str = Field(pattern=r"^[a-z][a-z0-9_]{1,29}$")
    name: str = Field(min_length=1, max_length=100)
    monthly_price_kes: Decimal = Field(default=Decimal("0.00"), ge=0)
    annual_price_kes: Decimal = Field(default=Decimal("0.00"), ge=0)
    storage_limit_mb: int = Field(default=100, ge=1, le=1000000)
    features: dict = Field(default_factory=dict)
    sort_order: int = Field(default=100, ge=0, le=1000)


class SystemSettingUpdate(BaseModel):
    value: Any
    description: Optional[str] = None


class PlanUpdate(BaseModel):
    organization_id: str
    plan: str
    status: str = "active"
    billing_cycle: Optional[str] = None
    current_period_end: Optional[datetime] = None
    reason: Optional[str] = None
    note: Optional[str] = None


class OrganizationAction(BaseModel):
    organization_id: str
    action: str  # suspend, reactivate, extend_trial, revoke_trial, change_subscription
    reason: str
    days: Optional[int] = Field(default=7, ge=1, le=90)


class AuditLogResponse(BaseModel):
    id: str
    organization_id: Optional[str] = None
    entity_type: str
    entity_id: str
    action: str
    actor_name: str
    details: Optional[dict] = None
    created_at: datetime


@router.get("/bootstrap", response_model=SuperAdminResponse)
def bootstrap_super_admin(
    x_bootstrap_key: str = Header(default=""),
    db: Session = Depends(get_db),
):
    """
    One-time Super Admin bootstrap.
    Requires GINATA_SUPER_ADMIN_EMAIL env var set and a matching bootstrap key.
    This is the ONLY way to create a Super Admin account.
    """
    super_admin_email = settings.GINATA_SUPER_ADMIN_EMAIL
    if not super_admin_email:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Super Admin bootstrap not configured. Set GINATA_SUPER_ADMIN_EMAIL.",
        )

    # Check if already bootstrapped
    existing = db.scalar(select(HostUser.id).where(HostUser.is_super_admin.is_(True)).limit(1))
    if existing:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Super Admin already provisioned.",
        )

    # Bootstrap key verification - must match ADMIN_API_KEY for security
    if not settings.ADMIN_API_KEY or not hmac.compare_digest(settings.ADMIN_API_KEY, x_bootstrap_key):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Invalid bootstrap key.",
        )

    host = db.execute(select(HostUser).where(HostUser.email == str(super_admin_email).lower())).scalar_one_or_none()
    if not host:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Host account {super_admin_email} not found. Sign in first with Google.",
        )
    if not host.is_verified:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Verify the owner email address before provisioning Super Admin access.",
        )

    host.is_super_admin = True
    host.admin_role = "super_admin"
    db.flush()

    log_audit_event(
        db=db,
        organization_id=host.organization_id,
        entity_type="host_user",
        entity_id=host.id,
        action="super_admin_provisioned",
        actor_name=host.full_name,
        details={"email": host.email},
    )
    db.commit()

    return SuperAdminResponse(
        success=True,
        message=f"Super Admin provisioned for {host.email}",
        admin_email=host.email,
    )


@router.get("/session")
def admin_session(admin: HostUser = Depends(get_current_super_admin)):
    """Verify and return the currently signed-in Super Admin identity."""
    return {
        "id": admin.id,
        "email": admin.email,
        "full_name": admin.full_name,
        "is_super_admin": bool(admin.is_super_admin),
        "admin_role": admin.admin_role or "super_admin",
    }


@router.get("/dashboard", response_model=AdminMetric)
def admin_dashboard(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    """Get real platform metrics for Super Admin dashboard."""
    total_hosts = db.scalar(select(func.count()).select_from(HostUser)) or 0
    total_orgs = db.scalar(select(func.count()).select_from(Organization)) or 0
    active_orgs = db.scalar(
        select(func.count()).select_from(Organization).where(Organization.is_active.is_(True))
    ) or 0

    total_properties = db.scalar(select(func.count()).select_from(Property)) or 0
    active_properties = db.scalar(
        select(func.count()).select_from(Property).where(Property.status == "active")
    ) or 0
    total_subs = db.scalar(select(func.count()).select_from(Subscription)) or 0

    now = _now()
    three_days = now + timedelta(days=3)
    active_trials = db.scalar(
        select(func.count()).select_from(Subscription).where(
            Subscription.status == "trialing",
            Subscription.trial_ends_at > now,
        )
    ) or 0

    trials_expiring_soon = db.scalar(
        select(func.count()).select_from(Subscription).where(
            Subscription.status == "trialing",
            Subscription.trial_ends_at > now,
            Subscription.trial_ends_at <= three_days,
        )
    ) or 0

    expired_trials = db.scalar(
        select(func.count()).select_from(Subscription).where(
            Subscription.status == "trialing",
            Subscription.trial_ends_at <= now,
        )
    ) or 0

    pending_payments = db.scalar(
        select(func.count()).select_from(SubscriptionPayment).where(
            SubscriptionPayment.status.in_(("pending", "under_review")),
        )
    ) or 0

    successful_payments = db.scalar(
        select(func.count()).select_from(SubscriptionPayment).where(
            SubscriptionPayment.status == "successful",
        )
    ) or 0

    failed_payments = db.scalar(
        select(func.count()).select_from(SubscriptionPayment).where(
            SubscriptionPayment.status.in_(("failed", "cancelled", "expired")),
        )
    ) or 0

    verified_revenue = db.scalar(
        select(func.coalesce(func.sum(SubscriptionPayment.amount), 0)).where(
            SubscriptionPayment.status == "successful",
        )
    ) or 0

    # Monthly collections (current month)
    month_start = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    monthly_collections = db.scalar(
        select(func.coalesce(func.sum(SubscriptionPayment.amount), 0)).where(
            SubscriptionPayment.status == "successful",
            func.coalesce(SubscriptionPayment.transaction_date, SubscriptionPayment.created_at) >= month_start,
        )
    ) or 0

    # Annual collections
    year_start = now.replace(month=1, day=1, hour=0, minute=0, second=0, microsecond=0)
    annual_collections = db.scalar(
        select(func.coalesce(func.sum(SubscriptionPayment.amount), 0)).where(
            SubscriptionPayment.status == "successful",
            func.coalesce(SubscriptionPayment.transaction_date, SubscriptionPayment.created_at) >= year_start,
        )
    ) or 0

    # Plan counts
    active_starter = db.scalar(
        select(func.count()).select_from(Subscription).where(Subscription.plan == "starter", Subscription.status == "active")
    ) or 0
    active_pro = db.scalar(
        select(func.count()).select_from(Subscription).where(Subscription.plan == "pro", Subscription.status == "active")
    ) or 0
    active_premium = db.scalar(
        select(func.count()).select_from(Subscription).where(Subscription.plan == "premium", Subscription.status == "active")
    ) or 0

    # Projected MRR strictly from active paid subscriptions (kept separate from verified collected revenue)
    pro_cfg = get_plan_config(db, "pro")
    premium_cfg = get_plan_config(db, "premium")
    paid_subs = db.execute(
        select(Subscription).where(
            Subscription.status == "active",
            Subscription.plan.in_(("pro", "premium")),
        )
    ).scalars().all()
    projected_mrr = 0.0
    for s in paid_subs:
        cfg = pro_cfg if s.plan == "pro" else premium_cfg
        if (s.billing_cycle or "monthly") == "annual":
            projected_mrr += float(cfg["annual_price_kes"]) / 12.0
        else:
            projected_mrr += float(cfg["monthly_price_kes"])

    return AdminMetric(
        total_hosts=total_hosts,
        total_organizations=total_orgs,
        active_organizations=active_orgs,
        suspended_organizations=total_orgs - active_orgs,
        total_users=total_hosts,
        total_properties=total_properties,
        active_properties=active_properties,
        total_subscriptions=total_subs,
        active_starter_subscriptions=active_starter,
        active_pro_subscriptions=active_pro,
        active_premium_subscriptions=active_premium,
        active_trials=active_trials,
        trials_expiring_soon=trials_expiring_soon,
        expired_trials=expired_trials,
        pending_payments=pending_payments,
        successful_payments=successful_payments,
        failed_payments=failed_payments,
        verified_revenue=float(verified_revenue),
        projected_monthly_recurring_revenue=round(projected_mrr, 2),
        monthly_collections=float(monthly_collections),
        annual_collections=float(annual_collections),
    )


def _counts_by_org(model):
    # Aggregate before joining so homes and members cannot multiply each other's counts.
    return select(model.organization_id, func.count().label("total")).group_by(model.organization_id).subquery()


@router.get("/organizations", response_model=list[AdminOrganization])
def admin_organizations(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
    search: Annotated[Optional[str], Query(max_length=160)] = None,
    state: Literal["active", "suspended", "trial", "ending"] | None = None,
    limit: Annotated[Optional[int], Query(ge=1, le=250)] = None,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    """List all organizations with subscription and property counts."""
    properties = _counts_by_org(Property)
    members = _counts_by_org(HostUser)
    query = (
        select(Organization, Subscription, func.coalesce(properties.c.total, 0),
               func.coalesce(members.c.total, 0))
        .outerjoin(Subscription, Subscription.organization_id == Organization.id)
        .outerjoin(properties, properties.c.organization_id == Organization.id)
        .outerjoin(members, members.c.organization_id == Organization.id)
    )
    if search:
        query = query.where(or_(Organization.name.icontains(search, autoescape=True),
                                Organization.email.icontains(search, autoescape=True)))
    if state in ("active", "suspended"):
        query = query.where(Organization.is_active.is_(state == "active"))
    if state in ("trial", "ending"):
        query = query.where(Subscription.status == "trialing")
        if state == "ending":
            stamp = _now()
            query = query.where(Subscription.trial_ends_at.between(stamp, stamp + timedelta(days=3)))
    query = query.offset(offset).limit(limit)
    result = []
    for org, sub, prop_count, staff_count in db.execute(query.order_by(Organization.created_at.desc(), Organization.id)):
        result.append(AdminOrganization(
            id=org.id,
            name=org.name,
            email=org.email or "",
            phone=org.phone,
            city=org.city,
            country=org.country,
            currency=org.currency,
            logo_url=org.logo_url,
            created_at=org.created_at,
            is_active=bool(org.is_active),
            subscription_plan=sub.plan if sub else "starter",
            subscription_status=sub.status if sub else "active",
            property_count=prop_count,
            staff_count=staff_count,
            trial_ends_at=sub.trial_ends_at if sub else None,
        ))

    return result


@router.get("/organizations/{org_id}", response_model=AdminOrganization)
def admin_organization_detail(
    org_id: str,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    """Get organization details for Super Admin."""
    org = db.get(Organization, org_id)
    if not org:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Organization not found")

    prop_count = db.scalar(
        select(func.count()).select_from(Property).where(Property.organization_id == org.id)
    ) or 0
    staff_count = db.scalar(
        select(func.count()).select_from(HostUser).where(HostUser.organization_id == org.id)
    ) or 0
    sub = db.get(Subscription, org.id)

    return AdminOrganization(
        id=org.id,
        name=org.name,
        email=org.email or "",
        phone=org.phone,
        city=org.city,
        country=org.country,
        currency=org.currency,
        logo_url=org.logo_url,
        created_at=org.created_at,
        is_active=bool(org.is_active),
        subscription_plan=sub.plan if sub else "starter",
        subscription_status=sub.status if sub else "active",
        property_count=prop_count,
        staff_count=staff_count,
        trial_ends_at=sub.trial_ends_at if sub else None,
    )


@router.get("/users", response_model=list[AdminUser])
def admin_users(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
    org_id: Optional[str] = None,
    search: Annotated[Optional[str], Query(max_length=160)] = None,
    limit: Annotated[Optional[int], Query(ge=1, le=250)] = None,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    """List all users across all organizations, optionally filtered by org."""
    query = select(HostUser, Organization.name).outerjoin(
        Organization, Organization.id == HostUser.organization_id
    )
    if org_id:
        query = query.where(HostUser.organization_id == org_id)
    if search:
        query = query.where(or_(HostUser.email.icontains(search, autoescape=True),
                                HostUser.full_name.icontains(search, autoescape=True),
                                Organization.name.icontains(search, autoescape=True)))
    query = query.order_by(HostUser.created_at.desc(), HostUser.id).offset(offset).limit(limit)

    result = []
    for user, org_name in db.execute(query):
        result.append(AdminUser(
            id=user.id,
            email=user.email,
            full_name=user.full_name,
            phone=user.phone,
            role=user.role or "owner",
            admin_role=user.admin_role,
            permissions=list(user.permissions or []),
            is_active=user.is_active,
            is_verified=user.is_verified,
            is_super_admin=user.is_super_admin,
            organization_id=user.organization_id,
            organization_name=org_name or "",
            created_at=user.created_at,
            last_login_at=user.last_login_at,
        ))

    return result


@router.get("/subscriptions", response_model=list[AdminSubscription])
def admin_subscriptions(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
    plan: Optional[str] = None,
    status: Optional[str] = None,
    search: Annotated[Optional[str], Query(max_length=160)] = None,
    limit: Annotated[Optional[int], Query(ge=1, le=250)] = None,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    """Return the legacy full list unless the caller requests a page."""
    properties = _counts_by_org(Property)
    query = (
        select(Subscription, Organization.name, func.coalesce(properties.c.total, 0))
        .outerjoin(Organization, Organization.id == Subscription.organization_id)
        .outerjoin(properties, properties.c.organization_id == Subscription.organization_id)
    )
    if search and search.strip():
        query = query.where(Organization.name.icontains(search.strip(), autoescape=True))
    if plan:
        query = query.where(Subscription.plan == plan)
    if status:
        query = query.where(Subscription.status == status)

    query = query.order_by(Subscription.created_at.desc(), Subscription.organization_id).offset(offset)
    if limit is not None:
        query = query.limit(limit)
    result = []
    for sub, org_name, prop_count in db.execute(query):
        result.append(AdminSubscription(
            id=sub.organization_id,
            organization_id=sub.organization_id,
            organization_name=org_name or "",
            plan=sub.plan,
            status=sub.status,
            trial_ends_at=sub.trial_ends_at,
            current_period_end=sub.current_period_end,
            note=sub.note,
            billing_cycle=sub.billing_cycle,
            auto_renew=bool(sub.auto_renew),
            property_count=prop_count,
        ))

    return result


@router.put("/subscriptions", response_model=AdminSubscription)
def admin_update_subscription(
    req: PlanUpdate,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    """Change an organization's subscription plan with confirmation."""
    org = db.scalar(select(Organization).where(Organization.id == req.organization_id).with_for_update())
    if not org:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Organization not found")

    plan = (req.plan or "").strip().lower()
    if plan not in ("starter", "pro", "premium"):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Invalid plan.")
    allowed_statuses = {"active", "trialing", "past_due", "cancelled", "canceled", "expired"}
    if req.status not in allowed_statuses:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Invalid subscription status.")

    sub = db.scalar(select(Subscription).where(Subscription.organization_id == req.organization_id).with_for_update())
    if not sub:
        sub = Subscription(
            organization_id=req.organization_id,
            plan=plan,
            status=req.status,
            current_period_end=req.current_period_end if isinstance(req.current_period_end, datetime) else None,
        )
        db.add(sub)
    else:
        sub.plan = plan
        sub.status = req.status
        if isinstance(req.current_period_end, datetime):
            sub.current_period_end = req.current_period_end
        if req.note is not None:
            sub.note = req.note
        if req.billing_cycle in ("monthly", "annual"):
            sub.billing_cycle = req.billing_cycle
        if req.status == "trialing" and sub.trial_ends_at is None:
            sub.trial_ends_at = _now() + timedelta(days=7)
            sub.trial_started_at = sub.trial_started_at or _now()
        if req.status == "active" and sub.grace_period_ends_at is not None:
            sub.grace_period_ends_at = None

    db.flush()
    log_audit_event(
        db=db,
        organization_id=sub.organization_id,
        entity_type="subscription",
        entity_id=sub.organization_id,
        action="subscription_changed",
        actor_name=admin.full_name,
        details={
            "plan": plan,
            "status": req.status,
            "reason": req.reason,
            "changed_by": admin.email,
        },
    )
    db.commit()
    notify_subscription_changed(db, organization_id=sub.organization_id, plan=sub.plan, status=sub.status)
    db.commit()

    prop_count = db.scalar(
        select(func.count()).select_from(Property).where(Property.organization_id == sub.organization_id)
    ) or 0
    return AdminSubscription(
        id=sub.organization_id,
        organization_id=sub.organization_id,
        organization_name=org.name,
        plan=sub.plan,
        status=sub.status,
        trial_ends_at=sub.trial_ends_at,
        current_period_end=sub.current_period_end,
        note=sub.note,
        billing_cycle=sub.billing_cycle,
        auto_renew=bool(sub.auto_renew),
        property_count=prop_count,
    )


class BillingAction(BaseModel):
    action: Literal["grant_access", "stop_renewal", "cancel_now"]
    revision: str = Field(pattern=r"^[a-f0-9]{64}$")
    reason: str = Field(min_length=3, max_length=1000, pattern=r"\S")
    plan: Literal["pro", "premium"] | None = None
    days: Literal[30, 90, 365] | None = None


def _billing_snapshot(sub: Subscription | None) -> dict:
    return {
        "plan": sub.plan if sub else "starter",
        "status": sub.status if sub else "active",
        "billing_cycle": sub.billing_cycle if sub else None,
        "auto_renew": bool(sub and sub.auto_renew),
        "current_period_end": sub.current_period_end.isoformat() + "Z" if sub and sub.current_period_end else None,
        "trial_ends_at": sub.trial_ends_at.isoformat() + "Z" if sub and sub.trial_ends_at else None,
        "grace_period_ends_at": sub.grace_period_ends_at.isoformat() + "Z" if sub and sub.grace_period_ends_at else None,
    }


def _billing_revision(org_id: str, snapshot: dict) -> str:
    return sha256(repr((org_id, snapshot)).encode()).hexdigest()


def _billing_workspace(db: Session, org: Organization, sub: Subscription | None) -> dict:
    snapshot = _billing_snapshot(sub)
    history = db.scalars(select(AuditLog).where(
        AuditLog.organization_id == org.id,
        AuditLog.entity_type == "subscription",
    ).order_by(AuditLog.created_at.desc(), AuditLog.id.desc()).limit(10)).all()
    now = _now()
    paid = bool(sub and sub.plan in ("pro", "premium") and sub.status not in (
        "trialing", "cancelled", "canceled", "expired",
    ))
    return {
        "organization_id": org.id,
        "organization_name": org.name,
        "subscription": snapshot,
        "revision": _billing_revision(org.id, snapshot),
        "can_cancel_now": paid,
        "can_stop_renewal": bool(paid and sub.auto_renew and sub.current_period_end and sub.current_period_end > now),
        "history": [
            {"id": event.id, "action": event.action, "actor_name": event.actor_name,
             "reason": (event.details or {}).get("reason"), "created_at": event.created_at}
            for event in history
        ],
    }


@router.get("/organizations/{org_id}/billing")
def admin_billing_workspace(
    org_id: str,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    org = db.get(Organization, org_id)
    if org is None:
        raise HTTPException(404, "Organization not found")
    return _billing_workspace(db, org, db.get(Subscription, org_id))


@router.post("/organizations/{org_id}/billing")
def admin_billing_action(
    org_id: str,
    req: BillingAction,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    reason = req.reason.strip()
    if len(reason) < 3:
        raise HTTPException(422, "Enter a reason of at least three characters.")
    org = db.scalar(select(Organization).where(Organization.id == org_id).with_for_update())
    if org is None:
        raise HTTPException(404, "Organization not found")
    sub = db.scalar(select(Subscription).where(Subscription.organization_id == org_id).with_for_update())
    before = _billing_snapshot(sub)
    if req.revision != _billing_revision(org_id, before):
        raise HTTPException(409, "This subscription changed. Refresh billing before submitting again.")

    now = _now()
    paid = bool(sub and sub.plan in ("pro", "premium") and sub.status not in (
        "trialing", "cancelled", "canceled", "expired",
    ))
    if req.action == "grant_access":
        if req.plan is None or req.days is None:
            raise HTTPException(422, "Choose a plan and an access duration.")
        if sub is None:
            sub = Subscription(organization_id=org_id, plan=req.plan)
            db.add(sub)
        paid_until = sub.current_period_end if paid and sub.current_period_end and sub.current_period_end > now else now
        end = paid_until + timedelta(days=req.days) if paid and sub.plan == req.plan else max(
            paid_until, now + timedelta(days=req.days),
        )
        sub.plan, sub.status, sub.current_period_end = req.plan, "active", end
        sub.billing_cycle = "annual" if req.days == 365 else "monthly" if req.days == 30 else None
        sub.auto_renew = False
        sub.grace_period_ends_at = None
        if before["status"] == "trialing":
            sub.trial_revoked_at = now
    elif not paid:
        raise HTTPException(409, "There is no paid plan to cancel.")
    elif req.action == "stop_renewal":
        if not sub.current_period_end or sub.current_period_end <= now:
            raise HTTPException(409, "This plan has no future billing end date.")
        if not sub.auto_renew:
            return _billing_workspace(db, org, sub)
        sub.auto_renew = False
    else:
        sub.plan, sub.status, sub.current_period_end = "starter", "cancelled", now
        sub.billing_cycle, sub.grace_period_ends_at = None, None
        sub.auto_renew = False

    after = _billing_snapshot(sub)
    log_audit_event(
        db, org_id, "subscription", org_id, f"admin_{req.action}", admin.full_name,
        {"reason": reason, "changed_by": admin.email, "before": before, "after": after},
    )
    notify_org(
        db, organization_id=org_id, kind="subscription_changed",
        title="Your subscription was updated",
        body={
            "grant_access": f"Your organisation has {sub.plan.title()} access through {sub.current_period_end:%Y-%m-%d}.",
            "stop_renewal": f"Automatic renewal is off. Paid access ends {sub.current_period_end:%Y-%m-%d}.",
            "cancel_now": "Your paid access ended and your organisation moved to Starter.",
        }[req.action],
        entity_type="subscription", entity_id=org_id, email=False,
    )
    db.commit()
    return _billing_workspace(db, org, sub)


def _payment_directory(*, fallback_owner=False):
    payment = SubscriptionPayment
    email = HostUser.email
    if fallback_owner:
        owner = (select(HostUser.email)
                 .where(HostUser.organization_id == payment.organization_id, HostUser.role == "owner")
                 .order_by(HostUser.created_at, HostUser.id)
                 .limit(1).correlate(payment).scalar_subquery())
        email = func.coalesce(email, owner)
    return (select(payment, Organization.name, email)
            .outerjoin(Organization, Organization.id == payment.organization_id)
            .outerjoin(HostUser, (HostUser.id == payment.host_id) &
                       (HostUser.organization_id == payment.organization_id)))


@router.get("/payments", response_model=list[AdminPayment])
def admin_payments(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
    status: Optional[str] = None,
    org_id: Optional[str] = None,
    search: Annotated[Optional[str], Query(max_length=160)] = None,
    limit: Annotated[Optional[int], Query(ge=1, le=250)] = None,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    """List subscription payments with optional status and organisation filters."""
    query = _payment_directory(fallback_owner=True)
    if status:
        query = query.where(SubscriptionPayment.status == status)
    if org_id:
        query = query.where(SubscriptionPayment.organization_id == org_id)

    if search:
        query = query.where(or_(Organization.name.icontains(search, autoescape=True),
                                SubscriptionPayment.submitted_receipt_reference.icontains(search, autoescape=True),
                                SubscriptionPayment.mpesa_receipt_number.icontains(search, autoescape=True)))
    query = query.offset(offset).limit(limit)
    result = []
    for pay, org_name, email in db.execute(query.order_by(SubscriptionPayment.created_at.desc(), SubscriptionPayment.id)):
        result.append(AdminPayment(
            id=pay.id,
            organization_id=pay.organization_id,
            organization_name=org_name or "",
            host_id=pay.host_id,
            host_email=email or "",
            plan=pay.plan,
            billing_period=pay.billing_period,
            amount=float(pay.amount),
            currency=pay.currency,
            phone_number=pay.phone_number,
            provider=pay.provider,
            status=pay.status,
            callback_status=pay.callback_status,
            activation_status=pay.activation_status,
            subscription_activated=bool(pay.subscription_activated),
            mpesa_receipt_number=pay.mpesa_receipt_number,
            submitted_receipt_reference=pay.submitted_receipt_reference,
            failure_reason=pay.failure_reason,
            transaction_date=pay.transaction_date,
            created_at=pay.created_at,
        ))

    return result


@router.get("/audit-logs", response_model=list[AuditLogResponse])
def admin_audit_logs(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
    limit: Annotated[int, Query(ge=1, le=500)] = 100,
    org_id: Optional[str] = None,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    """List recent audit history for Super Admin actions."""
    query = select(AuditLog)
    if org_id:
        query = query.where(AuditLog.organization_id == org_id)
    logs = db.scalars(query.order_by(AuditLog.created_at.desc(), AuditLog.id.desc())
                      .offset(offset).limit(limit)).all()
    return [
        AuditLogResponse(
            id=log.id,
            organization_id=log.organization_id,
            entity_type=log.entity_type,
            entity_id=log.entity_id,
            action=log.action,
            actor_name=log.actor_name,
            details=log.details,
            created_at=log.created_at,
        )
        for log in logs
    ]


@router.post("/organizations/{org_id}/action")
def admin_organization_action(
    org_id: str,
    req: OrganizationAction,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    """Perform sensitive actions on an organization: suspend, reactivate, etc."""
    org = db.scalar(select(Organization).where(Organization.id == org_id).with_for_update())
    if not org:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Organization not found")

    if req.organization_id != org_id:
        raise HTTPException(422, "Workspace selection changed. Review the selected organisation.")
    if len(req.reason.strip()) < 3 or len(req.reason) > 1000:
        raise HTTPException(422, "Enter a reason of 3 to 1000 characters.")
    action = req.action.lower()

    if action == "suspend":
        if org_id == admin.organization_id:
            raise HTTPException(409, "You cannot suspend your own organisation.")
        if not org.is_active:
            return {"success": True, "message": "Organization is already suspended."}
        org.is_active = False
        org.suspended_at = _now()
        org.suspended_reason = req.reason
        db.execute(
            update(HostSession)
            .where(HostSession.host_id.in_(select(HostUser.id).where(HostUser.organization_id == org_id)))
            .values(expires_at=_now())
        )
    elif action == "reactivate":
        if org.is_active:
            return {"success": True, "message": "Organization is already active."}
        suspension = db.scalars(select(AuditLog).where(
            AuditLog.organization_id == org_id,
            AuditLog.entity_type == "organization",
            AuditLog.entity_id == org_id,
            AuditLog.action == "organization_suspend",
        ).order_by(AuditLog.created_at.desc(), AuditLog.id.desc()).limit(1)).first()
        if not suspension or not (suspension.details or {}).get("preserved_member_access"):
            raise HTTPException(409, "Legacy suspension requires a manual review of member access before reactivation.")
        org.is_active = True
        org.suspended_at = None
        org.suspended_reason = None
    elif action == "extend_trial":
        sub = db.scalar(select(Subscription).where(Subscription.organization_id == org_id).with_for_update())
        if not sub or sub.status != "trialing":
            raise HTTPException(409, "Only an existing trial can be extended.")
        now = _now()
        base = sub.trial_ends_at if sub.trial_ends_at and sub.trial_ends_at > now else now
        sub.plan = "pro"
        sub.status = "trialing"
        sub.trial_started_at = sub.trial_started_at or now
        sub.trial_ends_at = base + timedelta(days=req.days or 7)
        sub.trial_revoked_at = None
        org.trial_used = True
        notify_subscription_changed(db, organization_id=org_id, plan="pro", status="trialing")
    elif action == "revoke_trial":
        sub = db.scalar(select(Subscription).where(Subscription.organization_id == org_id).with_for_update())
        if sub is None or sub.status != "trialing":
            raise HTTPException(409, "This organisation is not on a trial.")
        sub.trial_revoked_at = _now()
        sub.plan = "starter"
        sub.status = "active"
        notify_subscription_changed(db, organization_id=org_id, plan="starter", status="active")
    elif action == "change_subscription":
        # Handled by PUT /subscriptions
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Use PUT /admin/subscriptions for subscription changes")
    else:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Unknown action")

    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="organization",
        entity_id=org_id,
        action=f"organization_{action}",
        actor_name=admin.full_name,
        details={
            "reason": req.reason, "changed_by": admin.email,
            **({"preserved_member_access": True} if action == "suspend" else {}),
        },
    )
    db.commit()

    return {"success": True, "message": f"Organization {action} completed."}




# --- Platform properties ---
@router.get("/properties")
def admin_properties(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
    org_id: Optional[str] = None,
    status_filter: Optional[str] = Query(default=None, alias="status"),
    search: Annotated[Optional[str], Query(max_length=160)] = None,
    limit: Annotated[Optional[int], Query(ge=1, le=250)] = None,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    """List every property across organisations for support and oversight."""
    query = select(Property, Organization.name).outerjoin(
        Organization, Organization.id == Property.organization_id
    )
    if org_id:
        query = query.where(Property.organization_id == org_id)
    if status_filter:
        query = query.where(Property.status == status_filter)
    if search:
        query = query.where(or_(Property.name.icontains(search, autoescape=True),
                                Property.city.icontains(search, autoescape=True),
                                Organization.name.icontains(search, autoescape=True)))
    query = query.offset(offset).limit(limit)
    result = []
    for prop, org_name in db.execute(query.order_by(Property.created_at.desc(), Property.id)):
        result.append({
            "id": prop.id,
            "organization_id": prop.organization_id,
            "organization_name": org_name or "",
            "name": prop.name,
            "city": prop.city,
            "country": prop.country,
            "property_type": prop.property_type,
            "status": prop.status,
            "bedrooms": prop.bedrooms,
            "bathrooms": prop.bathrooms,
            "max_guests": prop.max_guests,
            "default_nightly_rate": float(prop.default_nightly_rate or 0),
            "currency": prop.currency,
            "cover_image": prop.image_url,
            "gallery_count": len(prop.gallery_urls or []),
            "created_at": prop.created_at,
        })
    return result


# --- Revenue reporting ---
def _revenue_payments(db: Session, start: Optional[date], end: Optional[date], *, include_org=False):
    if start and end and start > end:
        raise HTTPException(422, "The start date must not follow the end date.")
    query = select(SubscriptionPayment).where(SubscriptionPayment.status == "successful")
    if start:
        query = query.where(
            func.coalesce(SubscriptionPayment.transaction_date, SubscriptionPayment.created_at)
            >= datetime.combine(start, time.min)
        )
    if end and end != date.max:
        query = query.where(
            func.coalesce(SubscriptionPayment.transaction_date, SubscriptionPayment.created_at)
            < datetime.combine(end + timedelta(days=1), time.min)
        )
    query = query.order_by(SubscriptionPayment.created_at.asc(), SubscriptionPayment.id)
    if include_org:
        return db.execute(query.add_columns(Organization.name).outerjoin(
            Organization, Organization.id == SubscriptionPayment.organization_id
        )).all()
    return db.execute(query).scalars().all()


@router.get("/revenue")
def admin_revenue(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
):
    """Subscription revenue totals grouped by plan, billing period and month."""
    payments = _revenue_payments(db, start_date, end_date)
    by_plan: dict = {}
    by_period: dict = {}
    by_month: dict = {}
    for pay in payments:
        amount = float(pay.amount or 0)
        plan_row = by_plan.setdefault(pay.plan, {"plan": pay.plan, "count": 0, "amount": 0.0})
        plan_row["count"] += 1
        plan_row["amount"] += amount
        period_row = by_period.setdefault(
            pay.billing_period, {"billing_period": pay.billing_period, "count": 0, "amount": 0.0}
        )
        period_row["count"] += 1
        period_row["amount"] += amount
        effective = pay.transaction_date or pay.created_at
        month = effective.strftime("%Y-%m") if effective else "unknown"
        month_row = by_month.setdefault(month, {"month": month, "count": 0, "amount": 0.0})
        month_row["count"] += 1
        month_row["amount"] += amount

    total = sum(float(pay.amount or 0) for pay in payments)
    return {
        "currency": "KES",
        "start_date": start_date.isoformat() if start_date else None,
        "end_date": end_date.isoformat() if end_date else None,
        "total_revenue": round(total, 2),
        "payment_count": len(payments),
        "average_payment": round(total / len(payments), 2) if payments else 0.0,
        "by_plan": sorted(by_plan.values(), key=lambda row: row["amount"], reverse=True),
        "by_billing_period": sorted(by_period.values(), key=lambda row: row["amount"], reverse=True),
        "by_month": sorted(by_month.values(), key=lambda row: row["month"]),
    }


def _csv_text(value: str | None) -> str:
    text = value or ""
    return "'" + text if text.lstrip().startswith(("=", "+", "-", "@")) else text


@router.get("/revenue/export")
def admin_revenue_export(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
):
    payments = _revenue_payments(db, start_date, end_date, include_org=True)
    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow(["Ginata Subscription Revenue"])
    writer.writerow(["From", start_date.isoformat() if start_date else "All time"])
    writer.writerow(["To", end_date.isoformat() if end_date else "All time"])
    writer.writerow([])
    writer.writerow([
        "Payment ID", "Date", "Organisation", "Plan", "Billing Period", "Amount (KES)",
        "Phone", "M-Pesa Receipt", "Provider", "Status",
    ])
    for pay, org_name in payments:
        effective = pay.transaction_date or pay.created_at
        writer.writerow([
            pay.id,
            effective.isoformat() if effective else "",
            _csv_text(org_name or pay.organization_id),
            pay.plan,
            pay.billing_period,
            f"{float(pay.amount or 0):.2f}",
            _csv_text(pay.phone_number),
            _csv_text(pay.mpesa_receipt_number or pay.submitted_receipt_reference),
            pay.provider,
            pay.status,
        ])
    return Response(
        content=output.getvalue(),
        media_type="text/csv",
        headers={"Content-Disposition": f"attachment; filename=ginata_revenue_{date.today().isoformat()}.csv"},
    )


# --- Subscription plan configuration ---
@router.get("/plans")
def admin_plans(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    return list_plan_configs(db, include_unavailable=True)


@router.post("/plans", status_code=status.HTTP_201_CREATED)
def admin_create_plan(
    req: AdminPlanCreate,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    plan_id = req.id.strip().lower()
    if db.get(SubscriptionPlanConfig, plan_id) is not None:
        raise HTTPException(status_code=409, detail="A plan with this id already exists.")
    plan = SubscriptionPlanConfig(
        id=plan_id,
        name=req.name.strip(),
        description=req.description,
        monthly_price_kes=req.monthly_price_kes,
        annual_price_kes=req.annual_price_kes,
        max_properties=req.max_properties,
        storage_limit_mb=req.storage_limit_mb,
        features=dict(req.features or {}),
        is_available=req.is_available if req.is_available is not None else True,
        sort_order=req.sort_order,
    )
    db.add(plan)
    log_audit_event(
        db=db,
        organization_id=admin.organization_id,
        entity_type="subscription_plan",
        entity_id=plan_id,
        action="created_plan",
        actor_name=admin.full_name,
        details={"name": plan.name, "monthly_price_kes": str(plan.monthly_price_kes)},
    )
    db.commit()
    return get_plan_config(db, plan_id)


@router.put("/plans/{plan_id}")
def admin_update_plan(
    plan_id: str,
    req: AdminPlanUpdate,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    plan = db.get(SubscriptionPlanConfig, plan_id.strip().lower())
    if plan is None:
        raise HTTPException(status_code=404, detail="Plan not found")
    if req.name is not None:
        plan.name = req.name.strip()
    if req.description is not None:
        plan.description = req.description
    if req.monthly_price_kes is not None:
        plan.monthly_price_kes = req.monthly_price_kes
    if req.annual_price_kes is not None:
        plan.annual_price_kes = req.annual_price_kes
    if req.max_properties is not None:
        plan.max_properties = req.max_properties
    if req.storage_limit_mb is not None:
        plan.storage_limit_mb = req.storage_limit_mb
    if req.features is not None:
        plan.features = dict(req.features)
    if req.is_available is not None:
        plan.is_available = req.is_available
    if req.sort_order is not None:
        plan.sort_order = req.sort_order
    log_audit_event(
        db=db,
        organization_id=admin.organization_id,
        entity_type="subscription_plan",
        entity_id=plan.id,
        action="updated_plan",
        actor_name=admin.full_name,
        details={"name": plan.name, "monthly_price_kes": str(plan.monthly_price_kes)},
    )
    db.commit()
    return get_plan_config(db, plan.id)


@router.delete("/plans/{plan_id}")
def admin_delete_plan(
    plan_id: str,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    plan_id = plan_id.strip().lower()
    if plan_id == "starter":
        raise HTTPException(status_code=409, detail="The Starter fallback plan cannot be deleted.")
    plan = db.get(SubscriptionPlanConfig, plan_id)
    if plan is None:
        raise HTTPException(status_code=404, detail="Plan not found")
    in_use = db.scalar(
        select(func.count()).select_from(Subscription).where(Subscription.plan == plan_id)
    ) or 0
    if in_use:
        raise HTTPException(
            status_code=409,
            detail=f"{in_use} organisation(s) still use this plan. Make it unavailable instead of deleting it.",
        )
    db.delete(plan)
    log_audit_event(
        db=db,
        organization_id=admin.organization_id,
        entity_type="subscription_plan",
        entity_id=plan_id,
        action="deleted_plan",
        actor_name=admin.full_name,
        details={"name": plan.name},
    )
    db.commit()
    return {"success": True, "message": "Plan deleted."}


# --- Platform settings ---
@router.get("/settings")
def admin_settings(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    rows = db.execute(select(SystemSetting).order_by(SystemSetting.key.asc())).scalars().all()
    return [
        {
            "key": row.key,
            "value": row.value,
            "description": row.description,
            "updated_by": row.updated_by,
            "updated_at": row.updated_at,
        }
        for row in rows
    ]


@router.put("/settings/{key}")
def admin_update_setting(
    key: str,
    req: SystemSettingUpdate,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    setting = db.get(SystemSetting, key)
    if setting is None:
        setting = SystemSetting(key=key, value=req.value, description=req.description, updated_by=admin.email)
        db.add(setting)
    else:
        setting.value = req.value
        if req.description is not None:
            setting.description = req.description
        setting.updated_by = admin.email
    log_audit_event(
        db=db,
        organization_id=admin.organization_id,
        entity_type="system_setting",
        entity_id=key,
        action="updated_system_setting",
        actor_name=admin.full_name,
        details={"key": key, "value": req.value},
    )
    db.commit()
    return {
        "key": setting.key,
        "value": setting.value,
        "description": setting.description,
        "updated_by": setting.updated_by,
        "updated_at": setting.updated_at,
    }


@router.delete("/settings/{key}")
def admin_delete_setting(
    key: str,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    setting = db.get(SystemSetting, key)
    if setting is None:
        raise HTTPException(status_code=404, detail="Setting not found")
    db.delete(setting)
    log_audit_event(
        db=db,
        organization_id=admin.organization_id,
        entity_type="system_setting",
        entity_id=key,
        action="deleted_system_setting",
        actor_name=admin.full_name,
        details={"key": key},
    )
    db.commit()
    return {"success": True, "message": "Setting deleted."}


# --- Platform report ---
@router.get("/reports")
def admin_reports(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    now = _now()
    thirty_days_ago = now - timedelta(days=30)
    seven_days = now + timedelta(days=7)
    three_days = now + timedelta(days=3)

    revenue_30d = db.scalar(
        select(func.coalesce(func.sum(SubscriptionPayment.amount), 0)).where(
            SubscriptionPayment.status == "successful",
            func.coalesce(SubscriptionPayment.transaction_date, SubscriptionPayment.created_at) >= thirty_days_ago,
        )
    ) or 0
    new_orgs_30d = db.scalar(
        select(func.count()).select_from(Organization).where(Organization.created_at >= thirty_days_ago)
    ) or 0
    trials_ending_soon = db.scalar(
        select(func.count()).select_from(Subscription).where(
            Subscription.status == "trialing",
            Subscription.trial_ends_at >= now,
            Subscription.trial_ends_at <= three_days,
        )
    ) or 0
    subscriptions_expiring = db.scalar(
        select(func.count()).select_from(Subscription).where(
            Subscription.status == "active",
            Subscription.plan.in_(("pro", "premium")),
            Subscription.current_period_end.is_not(None),
            Subscription.current_period_end >= now,
            Subscription.current_period_end <= seven_days,
        )
    ) or 0
    manual_pending = db.scalar(
        select(func.count()).select_from(SubscriptionPayment).where(
            SubscriptionPayment.provider == "mpesa_manual",
            SubscriptionPayment.status.in_(("pending", "under_review")),
        )
    ) or 0

    subs_by_plan = db.execute(
        select(Subscription.plan, Subscription.status, func.count())
        .group_by(Subscription.plan, Subscription.status)
    ).all()
    properties_by_status = db.execute(
        select(Property.status, func.count()).group_by(Property.status)
    ).all()

    return {
        "generated_at": now,
        "revenue_last_30_days": float(revenue_30d),
        "new_organisations_last_30_days": new_orgs_30d,
        "trials_ending_in_3_days": trials_ending_soon,
        "subscriptions_expiring_in_7_days": subscriptions_expiring,
        "manual_payments_awaiting_review": manual_pending,
        "subscriptions_by_plan": [
            {"plan": plan, "status": status_value, "count": count}
            for plan, status_value, count in subs_by_plan
        ],
        "properties_by_status": [
            {"status": status_value, "count": count} for status_value, count in properties_by_status
        ],
    }


# --- Manual M-Pesa verification ---
@router.get("/payments/manual")
def admin_manual_payments(
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    search: Annotated[Optional[str], Query(max_length=160)] = None,
    limit: Annotated[Optional[int], Query(ge=1, le=250)] = None,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    query = _payment_directory().where(SubscriptionPayment.provider == "mpesa_manual")
    if status_filter:
        query = query.where(SubscriptionPayment.status == status_filter)
    else:
        query = query.where(SubscriptionPayment.status.in_(("pending", "under_review")))
    if search:
        query = query.where(or_(Organization.name.icontains(search, autoescape=True),
                                SubscriptionPayment.submitted_receipt_reference.icontains(search, autoescape=True),
                                SubscriptionPayment.mpesa_receipt_number.icontains(search, autoescape=True)))
    query = query.offset(offset).limit(limit)
    result = []
    for pay, org_name, email in db.execute(query.order_by(SubscriptionPayment.created_at.asc(), SubscriptionPayment.id)):
        result.append({
            "id": pay.id,
            "organization_id": pay.organization_id,
            "organization_name": org_name or "",
            "host_email": email or "",
            "plan": pay.plan,
            "billing_period": pay.billing_period,
            "amount": float(pay.amount),
            "phone_number": pay.phone_number,
            "submitted_receipt_reference": pay.submitted_receipt_reference,
            "status": pay.status,
            "failure_reason": pay.failure_reason,
            "created_at": pay.created_at,
        })
    return result


@router.post("/payments/{payment_id}/verify")
def admin_verify_manual_payment(
    payment_id: str,
    req: ManualPaymentDecision,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    payment = verify_manual_payment(
        db,
        payment_id=payment_id,
        reviewer=admin,
        decision=req.decision,
        reason=req.reason,
        approved_amount=req.approved_amount,
    )
    log_audit_event(
        db=db,
        organization_id=payment.organization_id,
        entity_type="subscription_payment",
        entity_id=payment.id,
        action=f"manual_payment_{req.decision}",
        actor_name=admin.full_name,
        details={"reason": req.reason, "amount": str(payment.amount), "status": payment.status},
    )
    db.commit()
    return {
        "success": True,
        "payment_id": payment.id,
        "status": payment.status,
        "activation_status": payment.activation_status,
        "message": f"Payment {req.decision.replace('_', ' ')} recorded.",
    }


# --- Trial administration ---
@router.post("/subscriptions/{org_id}/trial/extend")
def admin_extend_trial(
    org_id: str,
    days: int = Query(default=7, ge=1, le=90),
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    org = db.scalar(select(Organization).where(Organization.id == org_id).with_for_update())
    if org is None:
        raise HTTPException(status_code=404, detail="Organization not found")
    sub = db.scalar(select(Subscription).where(Subscription.organization_id == org_id).with_for_update())
    if not sub or sub.status != "trialing":
        raise HTTPException(409, "Only an existing trial can be extended.")
    now = _now()
    base = sub.trial_ends_at if sub.trial_ends_at and sub.trial_ends_at > now else now
    sub.plan = "pro"
    sub.status = "trialing"
    sub.trial_started_at = sub.trial_started_at or now
    sub.trial_ends_at = base + timedelta(days=days)
    sub.trial_revoked_at = None
    org.trial_used = True
    notify_subscription_changed(db, organization_id=org_id, plan="pro", status="trialing")
    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="subscription",
        entity_id=org_id,
        action="extended_trial",
        actor_name=admin.full_name,
        details={"days": days, "trial_ends_at": sub.trial_ends_at.isoformat()},
    )
    db.commit()
    return {"success": True, "trial_ends_at": sub.trial_ends_at, "message": f"Trial extended by {days} days."}


@router.post("/subscriptions/{org_id}/trial/revoke")
def admin_revoke_trial(
    org_id: str,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    org = db.scalar(select(Organization).where(Organization.id == org_id).with_for_update())
    if org is None:
        raise HTTPException(status_code=404, detail="Organization not found")
    sub = db.scalar(select(Subscription).where(Subscription.organization_id == org_id).with_for_update())
    if sub is None or sub.status != "trialing":
        raise HTTPException(status_code=409, detail="This organisation is not on a trial.")
    sub.trial_revoked_at = _now()
    sub.plan = "starter"
    sub.status = "active"
    notify_subscription_changed(db, organization_id=org_id, plan="starter", status="active")
    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="subscription",
        entity_id=org_id,
        action="revoked_trial",
        actor_name=admin.full_name,
        details={"revoked_by": admin.email},
    )
    db.commit()
    return {"success": True, "message": "Trial revoked. The organisation is now on Starter; data is preserved."}


# --- Organisation data export ---
@router.get("/organizations/{org_id}/export")
def admin_export_organization(
    org_id: str,
    admin: HostUser = Depends(get_current_super_admin),
    db: Session = Depends(get_db),
):
    """Export an organisation's core records as a multi-section CSV."""
    org = db.get(Organization, org_id)
    if org is None:
        raise HTTPException(status_code=404, detail="Organization not found")

    output = io.StringIO()
    writer = csv.writer(output)

    def write_row(values):
        writer.writerow([_csv_text(value) if isinstance(value, str) else value for value in values])

    write_row(["Ginata Organisation Export"])
    write_row(["Organisation", org.name])
    write_row(["Email", org.email or ""])
    write_row(["Phone", org.phone or ""])
    write_row(["City", org.city or ""])
    write_row(["Country", org.country or ""])
    write_row(["Currency", org.currency])
    write_row(["Created", org.created_at.isoformat() if org.created_at else ""])
    write_row([])

    write_row(["Properties"])
    write_row(["ID", "Name", "Type", "Status", "City", "Bedrooms", "Bathrooms", "Max Guests", "Nightly Rate"])
    properties = db.execute(select(Property).where(Property.organization_id == org_id)).scalars().all()
    for prop in properties:
        write_row([
            prop.id, prop.name, prop.property_type, prop.status, prop.city or "",
            prop.bedrooms or "", prop.bathrooms or "", prop.max_guests or "",
            f"{float(prop.default_nightly_rate or 0):.2f}",
        ])
    write_row([])

    write_row(["Reservations"])
    write_row(["ID", "Reference", "Property", "Status", "Check In", "Check Out", "Total", "Paid", "Balance"])
    reservations = db.execute(
        select(Reservation).where(Reservation.organization_id == org_id).order_by(Reservation.check_in_date.desc())
    ).scalars().all()
    property_names = {prop.id: prop.name for prop in properties}
    for res in reservations:
        write_row([
            res.id, res.booking_reference or "", property_names.get(res.property_id, ""),
            res.reservation_status, str(res.check_in_date), str(res.check_out_date),
            f"{float(res.total_amount or 0):.2f}", f"{float(res.amount_paid or 0):.2f}",
            f"{float(res.balance_due or 0):.2f}",
        ])
    write_row([])

    write_row(["Subscription Payments"])
    write_row(["ID", "Plan", "Billing Period", "Amount", "Status", "Receipt", "Created"])
    payments = db.execute(
        select(SubscriptionPayment).where(SubscriptionPayment.organization_id == org_id)
    ).scalars().all()
    for pay in payments:
        write_row([
            pay.id, pay.plan, pay.billing_period, f"{float(pay.amount or 0):.2f}", pay.status,
            pay.mpesa_receipt_number or pay.submitted_receipt_reference or "",
            pay.created_at.isoformat() if pay.created_at else "",
        ])

    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="organization",
        entity_id=org_id,
        action="exported_organization_data",
        actor_name=admin.full_name,
        details={"exported_by": admin.email},
    )
    db.commit()
    return Response(
        content=output.getvalue(),
        media_type="text/csv",
        headers={"Content-Disposition": f"attachment; filename=ginata_org_{org_id}_{date.today().isoformat()}.csv"},
    )
