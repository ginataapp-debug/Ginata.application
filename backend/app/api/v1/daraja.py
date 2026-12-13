from datetime import datetime, timezone
import hmac
from typing import Any, Dict, Optional

from fastapi import APIRouter, Body, Depends, Header, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.app.api.deps import get_current_owner, get_current_org_id
from backend.app.core.config import settings
from backend.app.core.database import get_db
from backend.app.models.models import HostUser, Subscription, SubscriptionPayment
from backend.app.services.daraja_service import initiate_stk_push, process_stk_push_callback

router = APIRouter(prefix="/daraja", tags=["Daraja M-Pesa"])


class STKPushRequest(BaseModel):
    plan: str = Field(pattern=r"^(pro|premium)$")
    billing_period: str = Field(default="monthly", pattern=r"^(monthly|annual)$")
    phone_number: str = Field(min_length=9, max_length=20)


@router.post("/stk-push/initiate")
async def initiate_stk_push_endpoint(
    req: STKPushRequest,
    host: HostUser = Depends(get_current_owner),
    db: Session = Depends(get_db),
):
    """Initiate an M-Pesa STK Push for the signed-in organisation.

    Plan, amount and tenant are resolved server-side. The client cannot choose
    a price or another organisation's billing account.
    """
    result = await initiate_stk_push(
        db=db,
        organization_id=host.organization_id,
        phone_number=req.phone_number,
        plan_name=req.plan,
        billing_period=req.billing_period,
        host_id=host.id,
    )
    return result


@router.post("/callback")
async def stk_push_callback(
    callback_data: Dict[str, Any] = Body(...),
    x_daraja_secret: Optional[str] = Header(default=None),
    secret: Optional[str] = Query(default=None),
    db: Session = Depends(get_db),
):
    """Receive a Safaricom Daraja callback.

    Callback verification must be configured before payment results can be
    processed. Processing is idempotent.
    """
    if not settings.DARAJA_CALLBACK_SECRET:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Payment callback verification is not configured.",
        )
    supplied = x_daraja_secret or secret or ""
    if not hmac.compare_digest(supplied, settings.DARAJA_CALLBACK_SECRET):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid callback signature.")
    result = await process_stk_push_callback(db=db, request_data=callback_data)
    return result


@router.get("/status")
def daraja_status(
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Get the signed-in organisation's subscription payment status."""
    sub = db.get(Subscription, org_id)
    payments = db.execute(
        select(SubscriptionPayment)
        .where(SubscriptionPayment.organization_id == org_id)
        .order_by(SubscriptionPayment.created_at.desc())
        .limit(25)
    ).scalars().all()
    return {
        "organization_id": org_id,
        "has_active_subscription": sub is not None and sub.status in ("active", "trialing"),
        "subscription_plan": sub.plan if sub else "starter",
        "subscription_status": sub.status if sub else "active",
        "current_period_end": sub.current_period_end if sub else None,
        "payments": [
            {
                "id": p.id,
                "plan": p.plan,
                "billing_period": p.billing_period,
                "amount": float(p.amount),
                "status": p.status,
                "checkout_request_id": p.checkout_request_id,
                "mpesa_receipt_number": p.mpesa_receipt_number,
                "submitted_receipt_reference": p.submitted_receipt_reference,
                "failure_reason": p.failure_reason,
                "created_at": p.created_at,
            }
            for p in payments
        ],
    }


@router.get("/status/{organization_id}")
def legacy_daraja_status(
    organization_id: str,
    host: HostUser = Depends(get_current_owner),
    db: Session = Depends(get_db),
):
    """Compatibility route; only the signed-in organisation can be queried."""
    if organization_id != host.organization_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="You can only view your own payments.")
    return daraja_status(db=db, org_id=host.organization_id)
