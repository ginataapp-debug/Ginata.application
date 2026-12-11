from datetime import datetime, timedelta, timezone
from decimal import Decimal
from typing import Any, Dict, Optional, Tuple

from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from backend.app.core.config import settings
from backend.app.models.models import (
    HostNotification,
    Organization,
    Property,
    StorageAsset,
    Subscription,
    SubscriptionPlanConfig,
)

DEFAULT_PLANS: Dict[str, Dict[str, Any]] = {
    "starter": {
        "name": "Starter",
        "description": "Free plan for independent hosts getting started with up to 2 active properties.",
        "monthly_price_kes": Decimal("0.00"),
        "annual_price_kes": Decimal("0.00"),
        "max_properties": 2,
        "storage_limit_mb": 100,
        "sort_order": 1,
        "google_forms": False,
        "ical_sync": False,
        "finance_export": False,
        "features": {
            "basic_property_management": True,
            "photo_gallery": True,
            "guest_management": True,
            "booking_management": True,
            "calendar": True,
            "basic_financial_overview": True,
            "expense_tracking": True,
            "standard_invoices": True,
            "basic_reports": True,
            "standard_branding": True,
            "google_forms": False,
            "ical_sync": False,
            "finance_export": False,
            "advanced_reporting": False,
            "group_bookings": False,
            "agent_commissions": False,
            "property_insights": False,
            "logo_upload": False,
            "custom_branding": False,
            "custom_documents": False,
            "staff_accounts": False,
            "priority_support": False,
        },
    },
    "pro": {
        "name": "Pro",
        "description": "For growing hospitality portfolios with Google Forms sync, advanced reports, and custom host branding.",
        "monthly_price_kes": Decimal("999.00"),
        "annual_price_kes": Decimal("9990.00"),
        "max_properties": 15,
        "storage_limit_mb": 2000,
        "sort_order": 2,
        "google_forms": True,
        "ical_sync": True,
        "finance_export": True,
        "features": {
            "basic_property_management": True,
            "photo_gallery": True,
            "guest_management": True,
            "booking_management": True,
            "calendar": True,
            "basic_financial_overview": True,
            "expense_tracking": True,
            "standard_invoices": True,
            "basic_reports": True,
            "standard_branding": True,
            "google_forms": True,
            "ical_sync": True,
            "finance_export": True,
            "advanced_reporting": True,
            "group_bookings": True,
            "agent_commissions": True,
            "property_insights": True,
            "logo_upload": True,
            "custom_branding": True,
            "custom_documents": False,
            "staff_accounts": False,
            "priority_support": False,
        },
    },
    "premium": {
        "name": "Premium",
        "description": "Full commercial suite with branded documents, staff accounts & permissions, and up to 50 properties.",
        "monthly_price_kes": Decimal("2499.00"),
        "annual_price_kes": Decimal("24990.00"),
        "max_properties": 50,
        "storage_limit_mb": 10000,
        "sort_order": 3,
        "google_forms": True,
        "ical_sync": True,
        "finance_export": True,
        "features": {
            "basic_property_management": True,
            "photo_gallery": True,
            "guest_management": True,
            "booking_management": True,
            "calendar": True,
            "basic_financial_overview": True,
            "expense_tracking": True,
            "standard_invoices": True,
            "basic_reports": True,
            "standard_branding": True,
            "google_forms": True,
            "ical_sync": True,
            "finance_export": True,
            "advanced_reporting": True,
            "group_bookings": True,
            "agent_commissions": True,
            "property_insights": True,
            "logo_upload": True,
            "custom_branding": True,
            "custom_documents": True,
            "staff_accounts": True,
            "priority_support": True,
        },
    },
}

# Compatibility dictionary kept in sync for callers expecting PLANS[plan][feature]
PLANS: Dict[str, Dict[str, Any]] = {
    "starter": dict(DEFAULT_PLANS["starter"]),
    "free": dict(DEFAULT_PLANS["starter"]),
    "pro": dict(DEFAULT_PLANS["pro"]),
    "premium": dict(DEFAULT_PLANS["premium"]),
    "trial": {**DEFAULT_PLANS["pro"], "name": "Pro Trial"},
    "founding": {**DEFAULT_PLANS["premium"], "name": "Founding"},
}


def _now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def ensure_default_plans(db: Session) -> None:
    """Seed configurable subscription plans into DB if missing, without overwriting admin edits."""
    existing_ids = set(db.scalars(select(SubscriptionPlanConfig.id)).all())
    added = False
    for plan_id, cfg in DEFAULT_PLANS.items():
        if plan_id not in existing_ids:
            db.add(
                SubscriptionPlanConfig(
                    id=plan_id,
                    name=cfg["name"],
                    description=cfg["description"],
                    monthly_price_kes=cfg["monthly_price_kes"],
                    annual_price_kes=cfg["annual_price_kes"],
                    max_properties=cfg["max_properties"],
                    storage_limit_mb=cfg["storage_limit_mb"],
                    features=dict(cfg["features"]),
                    is_available=True,
                    sort_order=cfg["sort_order"],
                )
            )
            added = True
    if added:
        db.flush()


def get_plan_config(db: Session, plan_name: str) -> Dict[str, Any]:
    """Resolve effective plan configuration from DB (falling back to defaults)."""
    ensure_default_plans(db)
    normalized = (plan_name or "starter").lower()
    if normalized == "free":
        normalized = "starter"
    elif normalized == "trial":
        normalized = "pro"
    elif normalized == "founding":
        normalized = "premium"

    row = db.get(SubscriptionPlanConfig, normalized)
    if row is None:
        if normalized in DEFAULT_PLANS:
            return dict(DEFAULT_PLANS[normalized])
        raise HTTPException(400, {"code": "invalid_plan", "plan": plan_name, "message": "Invalid plan name."})

    features = dict(DEFAULT_PLANS.get(normalized, DEFAULT_PLANS["starter"])["features"])
    if isinstance(row.features, dict):
        features.update(row.features)

    return {
        "id": row.id,
        "name": row.name,
        "description": row.description,
        "monthly_price_kes": Decimal(str(row.monthly_price_kes)),
        "annual_price_kes": Decimal(str(row.annual_price_kes)),
        "max_properties": row.max_properties,
        "property_limit": row.max_properties,
        "storage_limit_mb": row.storage_limit_mb,
        "is_available": row.is_available,
        "sort_order": row.sort_order,
        "google_forms": bool(features.get("google_forms", False)),
        "ical_sync": bool(features.get("ical_sync", False)),
        "finance_export": bool(features.get("finance_export", False)),
        "features": features,
    }


def list_plan_configs(db: Session, include_unavailable: bool = False) -> list[Dict[str, Any]]:
    ensure_default_plans(db)
    query = select(SubscriptionPlanConfig).order_by(SubscriptionPlanConfig.sort_order.asc())
    if not include_unavailable:
        query = query.where(SubscriptionPlanConfig.is_available.is_(True))
    rows = db.execute(query).scalars().all()
    return [get_plan_config(db, row.id) for row in rows]


def _notify_org(
    db: Session,
    org_id: str,
    kind: str,
    title: str,
    body: str,
    dedupe_key: str,
    *,
    days_left: Optional[int] = None,
    trial_ends_at: Optional[datetime] = None,
) -> None:
    existing = db.scalar(select(HostNotification.id).where(HostNotification.dedupe_key == dedupe_key))
    if existing is not None:
        return
    db.add(
        HostNotification(
            organization_id=org_id,
            kind=kind,
            title=title,
            body=body,
            entity_type="subscription",
            entity_id=org_id,
            dedupe_key=dedupe_key,
        )
    )
    db.flush()
    if kind in ("trial_reminder", "trial_expired", "subscription_expired"):
        from backend.app.core.config import settings as app_settings
        from backend.app.services.email_service import (
            send_email,
            send_trial_expired_email,
            send_trial_reminder_email,
        )
        from backend.app.services.notification_service import org_recipient

        recipient = org_recipient(db, org_id)
        if recipient:
            if kind == "trial_reminder" and days_left is not None:
                send_trial_reminder_email(recipient, days_left=days_left, trial_ends_at=trial_ends_at)
            elif kind == "trial_expired":
                send_trial_expired_email(recipient)
            else:
                send_email(
                    recipient,
                    title,
                    title,
                    f"<p>{body}</p>",
                    action_url=f"{app_settings.APP_URL.rstrip('/')}/app/",
                )


def _sync_trial_notifications(db: Session, org_id: str, sub: Subscription, now: datetime) -> None:
    if sub.status == "trialing" and sub.trial_ends_at:
        remaining = sub.trial_ends_at - now
        if remaining.total_seconds() > 0:
            days_left = max(1, (sub.trial_ends_at.date() - now.date()).days)
            if days_left in (3, 2, 1):
                _notify_org(
                    db,
                    org_id,
                    kind="trial_reminder",
                    title=f"Your 7-day Pro trial ends in {days_left} day{'s' if days_left != 1 else ''}",
                    body=(
                        "Upgrade to Pro or Premium to keep Google Forms sync, advanced reports, "
                        "and more than 2 active properties. No automatic charges will happen."
                    ),
                    dedupe_key=f"trial-reminder-{org_id}-{sub.trial_ends_at.date().isoformat()}-{days_left}d",
                    days_left=days_left,
                    trial_ends_at=sub.trial_ends_at,
                )


def start_trial(db: Session, org_id: str, days: Optional[int] = None) -> Subscription:
    """Start the single eligible seven-day Pro trial for an organization."""
    org = db.get(Organization, org_id)
    if org is not None and org.trial_used:
        raise HTTPException(
            409,
            {"code": "trial_already_used", "message": "This organisation has already used its 7-day Pro trial."},
        )
    existing_sub = db.get(Subscription, org_id)
    if existing_sub is not None and (existing_sub.trial_started_at is not None or existing_sub.trial_ends_at is not None):
        raise HTTPException(
            409,
            {"code": "trial_already_used", "message": "This organisation has already used its 7-day Pro trial."},
        )

    trial_days = days if days is not None else settings.TRIAL_DAYS
    now = _now()
    trial_end = now + timedelta(days=trial_days)

    if existing_sub is None:
        sub = Subscription(
            organization_id=org_id,
            plan="pro",
            status="trialing",
            trial_started_at=now,
            trial_ends_at=trial_end,
        )
        db.add(sub)
    else:
        sub = existing_sub
        sub.plan = "pro"
        sub.status = "trialing"
        sub.trial_started_at = now
        sub.trial_ends_at = trial_end
        sub.trial_revoked_at = None

    if org is not None:
        org.trial_used = True
    db.flush()
    _notify_org(
        db,
        org_id,
        kind="trial_started",
        title="Your 7-day Pro trial is active",
        body=(
            f"Every Pro feature is unlocked until {trial_end:%d %b %Y}. "
            "No payment card is required and your data is always preserved."
        ),
        dedupe_key=f"trial-started-{org_id}-{trial_end.date().isoformat()}",
    )
    return sub


def get_subscription(db: Session, org_id: str) -> Tuple[Subscription, str]:
    """
    Resolve the organization's current subscription and effective plan id.
    Automatically transitions expired trials to Starter without deleting data.
    Returns (Subscription, effective_plan_id) to preserve compatibility across callers.
    """
    ensure_default_plans(db)
    sub = db.get(Subscription, org_id)
    now = _now()

    if sub is None:
        org = db.get(Organization, org_id)
        if org is None:
            raise HTTPException(404, {"code": "organization_not_found", "message": "Organization not found."})
        cutoff = datetime.fromisoformat(settings.SUBSCRIPTION_GRANDFATHER_BEFORE)
        if org.created_at < cutoff:
            sub = Subscription(organization_id=org_id, plan="premium", status="active")
            db.add(sub)
        elif not org.trial_used:
            sub = start_trial(db, org_id)
        else:
            sub = Subscription(organization_id=org_id, plan="starter", status="active")
            db.add(sub)
        db.flush()

    # Legacy alias
    if sub.plan == "free":
        sub.plan = "starter"
    if sub.plan == "trial":
        sub.plan = "pro"
        if sub.status != "trialing":
            sub.status = "trialing"

    effective_plan = sub.plan

    # Check trial lifecycle
    if sub.status == "trialing":
        if sub.trial_revoked_at is not None or (sub.trial_ends_at and sub.trial_ends_at <= now):
            sub.plan = "starter"
            sub.status = "active"
            effective_plan = "starter"
            _notify_org(
                db,
                org_id,
                kind="trial_expired",
                title="Your 7-day Pro trial has ended",
                body=(
                    "Your organisation is now on the free Starter plan. All properties, bookings, "
                    "documents, and financial history have been preserved."
                ),
                dedupe_key=f"trial-expired-{org_id}-{(sub.trial_ends_at or now).date().isoformat()}",
            )
            db.flush()
        else:
            _sync_trial_notifications(db, org_id, sub, now)
            effective_plan = "trial"
    else:
        # Check paid period & grace period
        period_expired = sub.current_period_end is not None and sub.current_period_end <= now
        in_grace = (
            period_expired
            and sub.grace_period_ends_at is not None
            and sub.grace_period_ends_at > now
        )
        if sub.status in ("canceled", "cancelled", "expired") or (period_expired and not in_grace):
            if sub.plan in ("pro", "premium"):
                sub.plan = "starter"
                sub.status = "expired" if period_expired else sub.status
                _notify_org(
                    db,
                    org_id,
                    kind="subscription_expired",
                    title="Your subscription period ended",
                    body="Your organisation has moved to Starter. Existing records are safe; renew anytime on the web.",
                    dedupe_key=f"sub-expired-{org_id}-{(sub.current_period_end or now).date().isoformat()}",
                )
                db.flush()
            effective_plan = "starter"
        elif sub.status == "active" and sub.plan in ("pro", "premium"):
            period_end = sub.current_period_end
            if period_end is not None and now < period_end <= now + timedelta(days=7):
                _notify_org(
                    db,
                    org_id,
                    kind="subscription_renewal_reminder",
                    title="Your subscription period ends soon",
                    body=f"Your {sub.plan.title()} period ends on {period_end:%d %b %Y}. Open Subscription to review renewal.",
                    dedupe_key=f"sub-renewal-{org_id}-{period_end.date().isoformat()}",
                )

    if effective_plan not in PLANS:
        effective_plan = "starter"

    return sub, effective_plan


def _calculate_storage_used_mb(db: Session, org_id: str) -> float:
    total_bytes = db.scalar(
        select(func.coalesce(func.sum(StorageAsset.size_bytes), 0)).where(StorageAsset.organization_id == org_id)
    ) or 0
    return round(float(total_bytes) / (1024 * 1024), 2)


def active_property_count(db: Session, org_id: str) -> int:
    return int(
        db.scalar(
            select(func.count())
            .select_from(Property)
            .where(Property.organization_id == org_id, Property.status == "active")
        )
        or 0
    )


def total_property_count(db: Session, org_id: str) -> int:
    return int(
        db.scalar(select(func.count()).select_from(Property).where(Property.organization_id == org_id)) or 0
    )


def require_feature(db: Session, org_id: str, feature: str) -> None:
    _, effective_plan = get_subscription(db, org_id)
    cfg = get_plan_config(db, effective_plan)
    if not cfg["features"].get(feature, False):
        feature_name = feature.replace("_", " ").title()
        raise HTTPException(
            403,
            {
                "code": "plan_required",
                "feature": feature,
                "message": f"{feature_name} requires a Pro or Premium plan. Upgrade your subscription to unlock it.",
            },
        )


def check_property_limit(db: Session, org_id: str) -> bool:
    """Enforce active property limits from the current plan config (inactive/archived properties are not counted)."""
    _, effective_plan = get_subscription(db, org_id)
    cfg = get_plan_config(db, effective_plan)
    limit = cfg["max_properties"]
    if limit is None:
        return True
    active_count = active_property_count(db, org_id)
    if active_count >= limit:
        raise HTTPException(
            403,
            {
                "code": "plan_required",
                "feature": "properties",
                "message": (
                    f"Your {cfg['name']} plan allows up to {limit} active "
                    f"propert{'ies' if limit != 1 else 'y'}. Archive an existing property or upgrade your plan."
                ),
            },
        )
    return True


def check_storage_limit(db: Session, org_id: str, incoming_bytes: int) -> None:
    _, effective_plan = get_subscription(db, org_id)
    cfg = get_plan_config(db, effective_plan)
    limit_mb = cfg["storage_limit_mb"]
    used_bytes = int(
        db.scalar(select(func.coalesce(func.sum(StorageAsset.size_bytes), 0)).where(StorageAsset.organization_id == org_id))
        or 0
    )
    if used_bytes + incoming_bytes > limit_mb * 1024 * 1024:
        raise HTTPException(
            403,
            {
                "code": "storage_limit_reached",
                "feature": "storage",
                "message": f"Your {cfg['name']} plan storage limit ({limit_mb} MB) has been reached. Upgrade for more storage.",
            },
        )


def can_organizations_upload_logo(db: Session, org_id: str) -> bool:
    _, effective_plan = get_subscription(db, org_id)
    cfg = get_plan_config(db, effective_plan)
    return bool(cfg["features"].get("logo_upload", False))


def can_organizations_use_custom_branding(db: Session, org_id: str) -> bool:
    _, effective_plan = get_subscription(db, org_id)
    cfg = get_plan_config(db, effective_plan)
    return bool(cfg["features"].get("custom_branding", False))


def can_organizations_use_custom_documents(db: Session, org_id: str) -> bool:
    _, effective_plan = get_subscription(db, org_id)
    cfg = get_plan_config(db, effective_plan)
    return bool(cfg["features"].get("custom_documents", False))


def can_organizations_manage_staff(db: Session, org_id: str) -> bool:
    _, effective_plan = get_subscription(db, org_id)
    cfg = get_plan_config(db, effective_plan)
    return bool(cfg["features"].get("staff_accounts", False))


def subscription_response(db: Session, org_id: str) -> Dict[str, Any]:
    sub, effective_plan = get_subscription(db, org_id)
    now = _now()
    cfg = get_plan_config(db, effective_plan)
    org = db.get(Organization, org_id)

    days_left = None
    hours_left = None
    if sub.status == "trialing" and sub.trial_ends_at:
        delta = sub.trial_ends_at - now
        if delta.total_seconds() > 0:
            days_left = max(1, (sub.trial_ends_at.date() - now.date()).days) if sub.trial_ends_at.date() > now.date() else 1
            hours_left = max(1, int(delta.total_seconds() // 3600))
        else:
            days_left = 0
            hours_left = 0

    active_props = active_property_count(db, org_id)
    total_props = total_property_count(db, org_id)
    max_props = cfg["max_properties"]
    requires_property_selection = max_props is not None and active_props > max_props

    if effective_plan == "trial":
        upgrade_msg = (
            f"7-day Pro trial active ({days_left} day{'s' if days_left != 1 else ''} remaining). "
            "No payment details required; moves to Starter automatically on expiry."
        )
    elif requires_property_selection:
        upgrade_msg = (
            f"You have {active_props} active properties, while {cfg['name']} allows {max_props}. "
            "All your properties and data are preserved. Select which properties remain active or upgrade."
        )
    elif effective_plan == "starter":
        upgrade_msg = "Upgrade to Pro (up to 15 active properties) or Premium (up to 50 properties & branded documents)."
    elif effective_plan == "pro":
        upgrade_msg = "Upgrade to Premium for full document branding, staff accounts, and up to 50 active properties."
    else:
        upgrade_msg = "You are on the Premium plan with full platform access."

    plans = list_plan_configs(db)
    return {
        "plan": effective_plan,
        "base_plan": sub.plan,
        "plan_name": "Pro Trial" if effective_plan == "trial" else cfg["name"],
        "status": sub.status,
        "billing_cycle": sub.billing_cycle,
        "auto_renew": bool(sub.auto_renew),
        "trial_used": bool(org.trial_used) if org else False,
        "trial_started_at": sub.trial_started_at,
        "trial_ends_at": sub.trial_ends_at,
        "current_period_end": sub.current_period_end,
        "grace_period_ends_at": sub.grace_period_ends_at,
        "days_left_in_trial": days_left,
        "hours_left_in_trial": hours_left,
        "requires_property_selection": requires_property_selection,
        "entitlements": cfg["features"],
        "usage": {
            "properties": active_props,
            "active_properties": active_props,
            "total_properties": total_props,
            "max_properties": max_props,
            "storage_used_mb": _calculate_storage_used_mb(db, org_id),
            "storage_limit_mb": cfg["storage_limit_mb"],
        },
        "plans": [
            {
                "id": p["id"],
                "name": p["name"],
                "description": p["description"],
                "price_kes_monthly": float(p["monthly_price_kes"]),
                "price_kes_annual": float(p["annual_price_kes"]),
                "max_properties": p["max_properties"],
                "storage_limit_mb": p["storage_limit_mb"],
                "entitlements": p["features"],
            }
            for p in plans
        ],
        "upgrade_message": upgrade_msg,
    }
