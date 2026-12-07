from datetime import datetime, timezone
from decimal import Decimal
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.app.api.deps import get_current_host, get_current_org_id
from backend.app.core.database import get_db
from backend.app.models.models import HostUser, Property, Subscription, SubscriptionPayment
from backend.app.services.daraja_service import resolve_plan_amount, submit_manual_payment
from backend.app.services.subscription_service import (
    get_subscription,
    list_plan_configs,
    start_trial,
    subscription_response,
)

router = APIRouter(tags=["Subscriptions"])


class PlanChangeRequest(BaseModel):
    plan: str = Field(pattern=r"^(pro|premium)$")
    billing_period: str = Field(default="monthly", pattern=r"^(monthly|annual)$")


class PropertySelectionRequest(BaseModel):
    keep_property_ids: List[str] = Field(default_factory=list, max_length=200)


class ManualPaymentRequest(BaseModel):
    plan: str = Field(pattern=r"^(pro|premium)$")
    billing_period: str = Field(default="monthly", pattern=r"^(monthly|annual)$")
    phone_number: str
    receipt_reference: str = Field(min_length=6, max_length=20)


@router.get("/subscription")
def current_subscription(org_id: str = Depends(get_current_org_id), db: Session = Depends(get_db)):
    response = subscription_response(db, org_id)
    db.commit()
    return response


@router.get("/subscription/plans")
def public_subscription_plans(db: Session = Depends(get_db)):
    plans = list_plan_configs(db)
    db.commit()
    return [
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
    ]


@router.post("/subscription/trial")
def begin_pro_trial(
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    """Start the one-time seven-day Pro trial for the signed-in organisation."""
    sub, effective_plan = get_subscription(db, host.organization_id)
    if effective_plan == "trial":
        return {
            "success": True,
            "message": "Your Pro trial is already active.",
            "subscription": subscription_response(db, host.organization_id),
        }
    start_trial(db, host.organization_id)
    db.commit()
    return {
        "success": True,
        "message": "Your 7-day Pro trial has started. No payment details required.",
        "subscription": subscription_response(db, host.organization_id),
    }


@router.post("/subscription/change")
def change_subscription(
    req: PlanChangeRequest,
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    """Return authoritative checkout details for a plan change.

    The host completes payment through the Daraja STK Push or manual receipt
    flow; the plan only changes after payment verification. Downgrades to
    Starter are applied immediately with data preserved.
    """
    amount = resolve_plan_amount(db, req.plan, req.billing_period)
    sub, effective_plan = get_subscription(db, host.organization_id)
    return {
        "success": True,
        "plan": req.plan,
        "billing_period": req.billing_period,
        "amount": float(amount),
        "currency": "KES",
        "current_plan": effective_plan,
        "message": "Complete payment to activate the new plan. Your existing data is always preserved.",
    }


@router.post("/subscription/downgrade")
def downgrade_to_starter(
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    """Move an organisation to Starter at the end of its current period.

    Records are never deleted; excess active properties are archived only when
    the host explicitly selects which properties to keep active.
    """
    sub, effective_plan = get_subscription(db, host.organization_id)
    if effective_plan == "starter":
        return {"success": True, "message": "Your organisation is already on Starter."}
    sub.auto_renew = False
    sub.note = "Downgrade to Starter requested by host. Applied at period end."
    db.commit()
    return {
        "success": True,
        "message": (
            "Your subscription will move to Starter at the end of the paid period. "
            "All properties, bookings and documents are preserved."
        ),
    }


@router.post("/subscription/properties/select-active")
def select_active_properties(
    req: PropertySelectionRequest,
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    """Archive properties the host chooses not to keep active after a downgrade."""
    props = db.execute(
        select(Property).where(Property.organization_id == host.organization_id)
    ).scalars().all()
    keep = {value.strip() for value in req.keep_property_ids if value.strip()}
    known = {prop.id for prop in props}
    unknown = keep - known
    if unknown:
        raise HTTPException(400, {"code": "invalid_property", "message": "One or more selected properties do not belong to this organisation."})
    if not keep and props:
        raise HTTPException(400, {"code": "select_property", "message": "Select at least one property to keep active."})

    archived = 0
    for prop in props:
        if prop.id in keep:
            prop.status = "active"
        elif prop.status == "active":
            prop.status = "archived"
            archived += 1
    db.commit()
    return {
        "success": True,
        "active_properties": len(keep),
        "archived_properties": archived,
        "message": "Property selection saved. Archived properties and all their data are preserved.",
    }


@router.post("/subscription/cancel")
def cancel_auto_renew(
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    sub, _ = get_subscription(db, host.organization_id)
    sub.auto_renew = False
    db.commit()
    return {
        "success": True,
        "message": "Automatic renewal is off. Your plan remains active until the current period ends.",
    }


@router.post("/subscription/manual-payment")
def submit_manual_receipt(
    req: ManualPaymentRequest,
    host: HostUser = Depends(get_current_host),
    db: Session = Depends(get_db),
):
    """Submit an M-Pesa receipt for Super Admin verification."""
    payment = submit_manual_payment(
        db,
        organization_id=host.organization_id,
        host_id=host.id,
        plan=req.plan,
        billing_period=req.billing_period,
        phone_number=req.phone_number,
        receipt_reference=req.receipt_reference,
    )
    return {
        "success": True,
        "payment_id": payment.id,
        "status": payment.status,
        "message": (
            "Receipt submitted for review. Your plan will update as soon as the "
            "payment is verified."
        ),
    }


@router.get("/subscription/payments")
def list_org_subscription_payments(org_id: str = Depends(get_current_org_id), db: Session = Depends(get_db)):
    rows = db.execute(
        select(SubscriptionPayment)
        .where(SubscriptionPayment.organization_id == org_id)
        .order_by(SubscriptionPayment.created_at.desc())
    ).scalars().all()
    return [
        {
            "id": p.id,
            "plan": p.plan,
            "billing_period": p.billing_period,
            "amount": float(p.amount),
            "currency": p.currency,
            "phone_number": p.phone_number,
            "merchant_request_id": p.merchant_request_id,
            "checkout_request_id": p.checkout_request_id,
            "mpesa_receipt_number": p.mpesa_receipt_number,
            "submitted_receipt_reference": p.submitted_receipt_reference,
            "status": p.status,
            "callback_status": p.callback_status,
            "activation_status": p.activation_status,
            "subscription_activated": p.subscription_activated,
            "failure_reason": p.failure_reason,
            "transaction_date": p.transaction_date,
            "created_at": p.created_at,
        }
        for p in rows
    ]
