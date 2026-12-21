"""Safaricom M-Pesa Daraja STK Push integration for subscription billing.

Security notes:
- OAuth access tokens are cached in-process and refreshed shortly before expiry.
- The STK password is Base64(shortcode + passkey + timestamp), as required by Daraja.
- Plan and amount are always resolved server-side from the subscription_plans table.
- Callbacks are idempotent via PaymentCallbackLog and matched by CheckoutRequestID.
- SubscriptionPayment is the only ledger used for subscription billing.
"""

from __future__ import annotations

import base64
import logging
import re
import time
from datetime import datetime, timedelta, timezone
from decimal import Decimal, InvalidOperation
from urllib.parse import urlsplit
from typing import Any, Dict, Optional, Tuple

import httpx
from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.app.core.config import settings
from backend.app.models.models import (
    HostUser,
    ManualPaymentVerification,
    Organization,
    PaymentCallbackLog,
    Subscription,
    SubscriptionPayment,
)
from backend.app.services.subscription_service import get_plan_config

logger = logging.getLogger("uvicorn.error")

SANDBOX_BASE_URL = "https://sandbox.safaricom.co.ke"
PRODUCTION_BASE_URL = "https://api.safaricom.co.ke"
STK_PUSH_ENDPOINT = "/mpesa/stkpush/v1/processrequest"
OAUTH_ENDPOINT = "/oauth/v1/generate?grant_type=client_credentials"
DARAJA_TIMEOUT = 30
PHONE_PATTERN = re.compile(r"^254(7\d{8}|1\d{8})$")
VALID_PLANS = ("pro", "premium")
VALID_BILLING_PERIODS = ("monthly", "annual")

_token_cache: Dict[str, Any] = {"token": None, "expires_at": 0.0}


def _now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _base_url() -> str:
    if settings.DARAJA_ENVIRONMENT == "sandbox":
        return SANDBOX_BASE_URL
    if settings.DARAJA_ENVIRONMENT == "production":
        return PRODUCTION_BASE_URL
    raise HTTPException(status_code=503, detail="M-Pesa environment is not configured.")


def daraja_configured() -> bool:
    if settings.DARAJA_ENVIRONMENT not in {"sandbox", "production"}:
        return False
    if settings.DARAJA_TRANSACTION_TYPE not in {"CustomerPayBillOnline", "CustomerBuyGoodsOnline"}:
        return False
    required = (settings.DARAJA_CONSUMER_KEY, settings.DARAJA_CONSUMER_SECRET,
                settings.DARAJA_SHORTCODE, settings.DARAJA_PASSKEY,
                settings.DARAJA_CALLBACK_SECRET, settings.DARAJA_CALLBACK_URL)
    if not all(value.strip() for value in required):
        return False
    try:
        url = urlsplit(settings.DARAJA_CALLBACK_URL)
        return bool(url.scheme == "https" and url.hostname and not url.username
                    and not url.password and not url.fragment and url.port in (None, 443))
    except ValueError:
        return False


def normalize_phone_number(value: str) -> str:
    """Normalize Kenyan phone numbers to the 2547XXXXXXXX / 2541XXXXXXXX form."""
    digits = re.sub(r"[\s\-()]", "", value or "")
    if digits.startswith("+"):
        digits = digits[1:]
    if digits.startswith("0"):
        digits = "254" + digits[1:]
    if digits.startswith("7") or digits.startswith("1"):
        digits = "254" + digits
    if not PHONE_PATTERN.fullmatch(digits):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={
                "code": "invalid_phone_number",
                "message": "Enter a valid Kenyan M-Pesa phone number, e.g. 0712 345 678.",
            },
        )
    return digits


def _generate_stk_push_password(timestamp: str) -> str:
    raw = f"{settings.DARAJA_SHORTCODE}{settings.DARAJA_PASSKEY}{timestamp}"
    return base64.b64encode(raw.encode("utf-8")).decode("ascii")


async def get_access_token(force_refresh: bool = False) -> str:
    """Fetch and cache a Daraja OAuth bearer token."""
    if not settings.DARAJA_CONSUMER_KEY or not settings.DARAJA_CONSUMER_SECRET:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="M-Pesa payments are not configured. Contact Ginata support.",
        )
    now = time.time()
    if not force_refresh and _token_cache["token"] and _token_cache["expires_at"] > now + 30:
        return _token_cache["token"]

    credentials = f"{settings.DARAJA_CONSUMER_KEY}:{settings.DARAJA_CONSUMER_SECRET}"
    encoded = base64.b64encode(credentials.encode("utf-8")).decode("ascii")
    try:
        async with httpx.AsyncClient(timeout=DARAJA_TIMEOUT) as client:
            response = await client.get(
                f"{_base_url()}{OAUTH_ENDPOINT}",
                headers={"Authorization": f"Basic {encoded}"},
            )
            response.raise_for_status()
            payload = response.json()
    except httpx.HTTPError as exc:
        logger.exception("Daraja OAuth token request failed")
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="M-Pesa service is temporarily unavailable. Please try again.",
        ) from exc

    token = payload.get("access_token")
    if not token:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="M-Pesa service returned an invalid authentication response.",
        )
    expires_in = int(payload.get("expires_in") or 3599)
    _token_cache["token"] = token
    _token_cache["expires_at"] = now + max(60, expires_in - 60)
    return token


def resolve_plan_amount(db: Session, plan: str, billing_period: str) -> Decimal:
    """Resolve the authoritative price for a plan and billing period."""
    plan_id = (plan or "").strip().lower()
    period = (billing_period or "").strip().lower()
    if plan_id not in VALID_PLANS:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={"code": "invalid_plan", "message": "Choose the Pro or Premium plan."},
        )
    if period not in VALID_BILLING_PERIODS:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={"code": "invalid_billing_period", "message": "Choose monthly or annual billing."},
        )
    config = get_plan_config(db, plan_id)
    amount = config["monthly_price_kes"] if period == "monthly" else config["annual_price_kes"]
    amount = Decimal(str(amount))
    if amount <= 0:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={"code": "plan_not_purchasable", "message": "This plan cannot be purchased via M-Pesa."},
        )
    return amount.quantize(Decimal("0.01"))


async def initiate_stk_push(
    db: Session,
    organization_id: str,
    phone_number: str,
    amount: Optional[Decimal] = None,
    plan_name: str = "pro",
    billing_period: Optional[str] = None,
    host_id: Optional[str] = None,
) -> Dict[str, Any]:
    """Create a pending SubscriptionPayment and trigger an STK Push.

    The amount argument is accepted for backwards compatibility but is never
    trusted: the authoritative price is loaded from the plan configuration.
    """
    org = db.get(Organization, organization_id)
    if not org or not org.is_active:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Organization not found or suspended.")

    plan_id = (plan_name or "").strip().lower()
    period = (billing_period or "monthly").strip().lower()
    # Backwards-compatible callers pass "monthly"/"annual" as plan_name.
    if plan_id in VALID_BILLING_PERIODS:
        period = plan_id
        plan_id = "pro"
    authoritative_amount = resolve_plan_amount(db, plan_id, period)
    phone = normalize_phone_number(phone_number)

    if not daraja_configured():
        raise HTTPException(status_code=503, detail="M-Pesa payments are not configured. Contact Ginata support.")
    if authoritative_amount != authoritative_amount.to_integral_value():
        raise HTTPException(status_code=422, detail="M-Pesa payments require a whole KES amount.")

    payment = SubscriptionPayment(
        organization_id=organization_id,
        host_id=host_id,
        plan=plan_id,
        billing_period=period,
        amount=authoritative_amount,
        currency="KES",
        phone_number=phone,
        provider="mpesa_daraja",
        status="pending",
        callback_status="pending",
        subscription_activated=False,
        activation_status="pending",
    )
    db.add(payment)
    db.flush()

    timestamp = datetime.now().strftime("%Y%m%d%H%M%S")
    transaction_type = settings.DARAJA_TRANSACTION_TYPE

    stk_request = {
        "BusinessShortCode": settings.DARAJA_SHORTCODE,
        "Password": _generate_stk_push_password(timestamp),
        "Timestamp": timestamp,
        "TransactionType": transaction_type,
        "Amount": int(authoritative_amount),
        "PartyA": phone,
        "PartyB": settings.DARAJA_SHORTCODE,
        "PhoneNumber": phone,
        "CallBackURL": settings.DARAJA_CALLBACK_URL,
        "AccountReference": f"GINATA-{organization_id[:18]}",
        "TransactionDesc": f"Ginata {plan_id.title()} {period} subscription",
    }

    try:
        token = await get_access_token()
        async with httpx.AsyncClient(timeout=DARAJA_TIMEOUT) as client:
            response = await client.post(
                f"{_base_url()}{STK_PUSH_ENDPOINT}",
                json=stk_request,
                headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
            )
            response.raise_for_status()
            result = response.json()
    except httpx.HTTPError as exc:
        logger.exception("Daraja STK Push request failed")
        payment.status = "failed"
        payment.callback_status = "invalid"
        payment.activation_status = "not_applicable"
        payment.failure_reason = f"STK Push request failed: {exc}"
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="M-Pesa could not start the payment prompt. Please try again.",
        ) from exc

    checkout_request_id = result.get("CheckoutRequestID")
    merchant_request_id = result.get("MerchantRequestID")
    response_code = str(result.get("ResponseCode", ""))
    if not checkout_request_id or response_code not in ("0", ""):
        payment.status = "failed"
        payment.callback_status = "invalid"
        payment.activation_status = "not_applicable"
        payment.failure_reason = result.get("ResponseDescription") or result.get("errorMessage") or "STK Push rejected."
        payment.raw_stk_response = result
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=payment.failure_reason,
        )

    payment.checkout_request_id = checkout_request_id
    payment.merchant_request_id = merchant_request_id
    payment.raw_stk_response = result
    db.commit()
    db.refresh(payment)

    return {
        "success": True,
        "checkout_request_id": checkout_request_id,
        "merchant_request_id": merchant_request_id,
        "payment_id": payment.id,
        "amount": float(payment.amount),
        "plan": payment.plan,
        "billing_period": payment.billing_period,
        "message": "STK Push initiated. Enter your M-Pesa PIN to complete the payment.",
    }


def _extract_callback(body: Dict[str, Any]) -> Tuple[str, int, str, Dict[str, Any], Decimal]:
    """Extract CheckoutRequestID, result code/description, metadata and amount."""
    stk_callback = body.get("stkCallback") or body.get("STKCallback") or {}
    if not isinstance(stk_callback, dict):
        stk_callback = {}
    checkout_request_id = str(stk_callback.get("CheckoutRequestID") or "")
    result_code_raw = stk_callback.get("ResultCode", -1)
    try:
        result_code = int(result_code_raw)
    except (TypeError, ValueError):
        result_code = -1
    result_desc = str(stk_callback.get("ResultDesc") or "Unknown error")

    metadata_items = ((stk_callback.get("CallbackMetadata") or {}).get("Item") or [])
    metadata: Dict[str, Any] = {}
    for item in metadata_items:
        if isinstance(item, dict) and item.get("Name"):
            metadata[str(item["Name"])] = item.get("Value")

    amount = Decimal("0")
    raw_amount = metadata.get("Amount", 0)
    try:
        amount = Decimal(str(raw_amount or 0))
    except (InvalidOperation, TypeError, ValueError):
        amount = Decimal("0")
    return checkout_request_id, result_code, result_desc, metadata, amount


def _activate_subscription(db: Session, payment: SubscriptionPayment) -> Subscription:
    """Activate/extend a subscription after a verified payment."""
    sub = db.get(Subscription, payment.organization_id)
    now = _now()
    period_days = 365 if payment.billing_period == "annual" else 30
    if sub is None:
        sub = Subscription(organization_id=payment.organization_id)
        db.add(sub)
    base = sub.current_period_end if sub.current_period_end and sub.current_period_end > now else now
    sub.plan = payment.plan
    sub.status = "active"
    sub.billing_cycle = payment.billing_period
    sub.current_period_end = base + timedelta(days=period_days)
    sub.grace_period_ends_at = None
    sub.trial_revoked_at = sub.trial_revoked_at or None
    org = db.get(Organization, payment.organization_id)
    if org is not None:
        org.trial_used = True
    return sub


def _log_callback(
    db: Session,
    *,
    payment: Optional[SubscriptionPayment],
    checkout_request_id: str,
    merchant_request_id: Optional[str],
    result_code: int,
    result_desc: str,
    metadata: Dict[str, Any],
    amount: Decimal,
    payload: Dict[str, Any],
    processing_status: str,
) -> PaymentCallbackLog:
    log = PaymentCallbackLog(
        subscription_payment_id=payment.id if payment else None,
        checkout_request_id=checkout_request_id or None,
        merchant_request_id=merchant_request_id,
        result_code=result_code,
        result_desc=result_desc,
        mpesa_receipt_number=str(metadata.get("MpesaReceiptNumber") or "") or None,
        amount=amount if amount > 0 else None,
        payload=payload,
        processing_status=processing_status,
        received_at=_now(),
    )
    db.add(log)
    return log


async def process_stk_push_callback(db: Session, request_data: Dict[str, Any]) -> Dict[str, Any]:
    """Process a Daraja STK callback idempotently and activate subscriptions."""
    body = request_data.get("Body", request_data)
    checkout_request_id, result_code, result_desc, metadata, amount = _extract_callback(body)
    if not checkout_request_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Callback is missing CheckoutRequestID.",
        )

    existing = db.scalar(
        select(PaymentCallbackLog).where(PaymentCallbackLog.checkout_request_id == checkout_request_id)
    )
    if existing is not None:
        return {
            "success": True,
            "status": "duplicate_ignored",
            "message": "Duplicate callback ignored.",
            "payment_id": existing.subscription_payment_id,
        }

    payment = db.scalar(
        select(SubscriptionPayment).where(SubscriptionPayment.checkout_request_id == checkout_request_id)
    )
    if payment is None:
        _log_callback(
            db,
            payment=None,
            checkout_request_id=checkout_request_id,
            merchant_request_id=None,
            result_code=result_code,
            result_desc=result_desc,
            metadata=metadata,
            amount=amount,
            payload=request_data,
            processing_status="unmatched",
        )
        db.commit()
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Unknown checkout request.")

    # A terminal state was already reached (e.g. manual verification). Treat as duplicate.
    if payment.status in ("successful", "cancelled", "expired", "failed") and payment.callback_status == "processed":
        _log_callback(
            db,
            payment=payment,
            checkout_request_id=checkout_request_id,
            merchant_request_id=payment.merchant_request_id,
            result_code=result_code,
            result_desc=result_desc,
            metadata=metadata,
            amount=amount,
            payload=request_data,
            processing_status="duplicate",
        )
        db.commit()
        return {
            "success": True,
            "status": "duplicate_ignored",
            "message": "Payment was already finalised.",
            "payment_id": payment.id,
        }

    receipt = str(metadata.get("MpesaReceiptNumber") or "").strip() or None
    transaction_date = metadata.get("TransactionDate")

    if result_code != 0:
        if result_code == 1032:
            payment.status = "cancelled"
        elif result_code == 1037:
            payment.status = "expired"
        else:
            payment.status = "failed"
        payment.callback_status = "processed"
        payment.activation_status = "not_applicable"
        payment.failure_reason = f"{result_desc} (code {result_code})"
        payment.transaction_date = _now()
        _log_callback(
            db,
            payment=payment,
            checkout_request_id=checkout_request_id,
            merchant_request_id=payment.merchant_request_id,
            result_code=result_code,
            result_desc=result_desc,
            metadata=metadata,
            amount=amount,
            payload=request_data,
            processing_status="processed",
        )
        db.commit()
        from backend.app.services.email_service import send_payment_failure_email
        from backend.app.services.notification_service import notify_org, org_recipient

        notify_org(
            db,
            organization_id=payment.organization_id,
            kind="payment_failed",
            title="M-Pesa payment not completed",
            body=f"{result_desc}. Your existing plan was not changed. You can retry anytime.",
            dedupe_key=f"subscription-payment-{payment.id}-failed-{result_code}",
            email=False,
        )
        db.commit()
        recipient = org_recipient(db, payment.organization_id)
        if recipient:
            send_payment_failure_email(recipient, reason=result_desc, plan=payment.plan)
        return {
            "success": False,
            "status": payment.status,
            "result_code": result_code,
            "message": result_desc,
            "payment_id": payment.id,
        }

    # Success result. Validate the paid amount before activating anything.
    expected = Decimal(str(payment.amount))
    if amount <= 0 or amount != expected:
        payment.status = "under_review"
        payment.callback_status = "invalid"
        payment.activation_status = "pending"
        payment.failure_reason = (
            f"Amount mismatch: expected KES {expected:,.2f}, received KES {amount:,.2f}. "
            "Payment requires manual review."
        )
        if receipt:
            payment.mpesa_receipt_number = receipt
        payment.transaction_date = _now()
        _log_callback(
            db,
            payment=payment,
            checkout_request_id=checkout_request_id,
            merchant_request_id=payment.merchant_request_id,
            result_code=result_code,
            result_desc=result_desc,
            metadata=metadata,
            amount=amount,
            payload=request_data,
            processing_status="rejected",
        )
        db.commit()
        return {
            "success": False,
            "status": "under_review",
            "message": payment.failure_reason,
            "payment_id": payment.id,
        }

    # Guard against the same M-Pesa receipt being replayed on another checkout.
    if receipt:
        duplicate_receipt = db.scalar(
            select(SubscriptionPayment).where(
                SubscriptionPayment.mpesa_receipt_number == receipt,
                SubscriptionPayment.id != payment.id,
            )
        )
        if duplicate_receipt is not None:
            payment.status = "under_review"
            payment.callback_status = "invalid"
            payment.activation_status = "pending"
            payment.failure_reason = "This M-Pesa receipt has already been used for another payment."
            payment.mpesa_receipt_number = receipt
            _log_callback(
                db,
                payment=payment,
                checkout_request_id=checkout_request_id,
                merchant_request_id=payment.merchant_request_id,
                result_code=result_code,
                result_desc=result_desc,
                metadata=metadata,
                amount=amount,
                payload=request_data,
                processing_status="rejected",
            )
            db.commit()
            return {
                "success": False,
                "status": "under_review",
                "message": payment.failure_reason,
                "payment_id": payment.id,
            }

    payment.status = "successful"
    payment.callback_status = "processed"
    payment.activation_status = "activated"
    payment.subscription_activated = True
    payment.mpesa_receipt_number = receipt
    payment.transaction_date = _now()
    payment.failure_reason = None
    sub = _activate_subscription(db, payment)
    _log_callback(
        db,
        payment=payment,
        checkout_request_id=checkout_request_id,
        merchant_request_id=payment.merchant_request_id,
        result_code=result_code,
        result_desc=result_desc,
        metadata=metadata,
        amount=amount,
        payload=request_data,
        processing_status="processed",
    )
    db.commit()

    from backend.app.services.email_service import send_payment_confirmation_email
    from backend.app.services.notification_service import notify_org, org_recipient

    notify_org(
        db,
        organization_id=payment.organization_id,
        kind="payment_success",
        title="Subscription payment received",
        body=(
            f"KES {float(payment.amount):,.2f} received via M-Pesa. "
            f"Your {payment.plan.title()} plan is active until {sub.current_period_end:%d %b %Y}."
        ),
        dedupe_key=f"subscription-payment-{payment.id}-success",
        email=False,
    )
    db.commit()
    recipient = org_recipient(db, payment.organization_id)
    if recipient:
        send_payment_confirmation_email(
            recipient,
            amount=float(payment.amount),
            plan=payment.plan,
            billing_period=payment.billing_period,
            receipt_number=receipt,
            period_end=sub.current_period_end,
        )

    return {
        "success": True,
        "status": "successful",
        "payment_id": payment.id,
        "mpesa_receipt": receipt,
        "subscription_activated": sub.plan,
        "message": f"Payment of KES {float(payment.amount):,.2f} confirmed. Subscription activated: {sub.plan}.",
    }


def submit_manual_payment(
    db: Session,
    *,
    organization_id: str,
    host_id: Optional[str],
    plan: str,
    billing_period: str,
    phone_number: str,
    receipt_reference: str,
) -> SubscriptionPayment:
    """Record a host-submitted M-Pesa receipt for Super Admin verification."""
    plan_id = (plan or "").strip().lower()
    period = (billing_period or "").strip().lower()
    amount = resolve_plan_amount(db, plan_id, period)
    phone = normalize_phone_number(phone_number)
    reference = (receipt_reference or "").strip().upper()
    if not re.fullmatch(r"[A-Z0-9]{6,20}", reference):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={"code": "invalid_receipt", "message": "Enter the M-Pesa receipt number from your SMS."},
        )

    duplicate = db.scalar(
        select(SubscriptionPayment).where(
            SubscriptionPayment.submitted_receipt_reference == reference,
            SubscriptionPayment.organization_id == organization_id,
        )
    )
    if duplicate is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={"code": "duplicate_receipt", "message": "This receipt has already been submitted."},
        )

    payment = SubscriptionPayment(
        organization_id=organization_id,
        host_id=host_id,
        plan=plan_id,
        billing_period=period,
        amount=amount,
        currency="KES",
        phone_number=phone,
        provider="mpesa_manual",
        submitted_receipt_reference=reference,
        status="under_review",
        callback_status="pending",
        activation_status="pending",
        subscription_activated=False,
    )
    db.add(payment)
    db.commit()
    db.refresh(payment)
    return payment


def verify_manual_payment(
    db: Session,
    *,
    payment_id: str,
    reviewer: HostUser,
    decision: str,
    reason: str,
    approved_amount: Optional[Decimal] = None,
) -> SubscriptionPayment:
    """Super Admin decision on a manually submitted payment."""
    payment = db.get(SubscriptionPayment, payment_id)
    if payment is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Payment not found.")
    if payment.status not in ("under_review", "pending"):
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Payment is already finalised.")

    normalized = (decision or "").strip().lower()
    if normalized not in ("approve", "reject", "needs_info"):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Invalid decision.")
    if not (reason or "").strip():
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="A review reason is required.")

    if normalized == "approve":
        amount = Decimal(str(approved_amount if approved_amount is not None else payment.amount))
        if amount <= 0:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Approved amount must be positive.")
        if amount != Decimal(str(payment.amount)):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Approved amount must equal the expected subscription price.",
            )
        payment.amount = amount
        payment.status = "successful"
        payment.callback_status = "manual_verified"
        payment.activation_status = "activated"
        payment.subscription_activated = True
        payment.mpesa_receipt_number = payment.submitted_receipt_reference
        payment.transaction_date = _now()
        payment.failure_reason = None
        sub = _activate_subscription(db, payment)
        db.add(
            ManualPaymentVerification(
                subscription_payment_id=payment.id,
                organization_id=payment.organization_id,
                reviewer_host_id=reviewer.id,
                reviewer_email=reviewer.email,
                transaction_reference=payment.submitted_receipt_reference or "",
                amount=amount,
                decision="approved",
                reason=reason.strip(),
                verified_at=_now(),
            )
        )
        db.commit()
        from backend.app.services.email_service import send_payment_confirmation_email
        from backend.app.services.notification_service import notify_org, org_recipient

        notify_org(
            db,
            organization_id=payment.organization_id,
            kind="payment_success",
            title="Manual M-Pesa payment verified",
            body=(
                f"Your payment of KES {float(amount):,.2f} was verified. "
                f"{payment.plan.title()} is active until {sub.current_period_end:%d %b %Y}."
            ),
            dedupe_key=f"subscription-payment-{payment.id}-manual-approved",
            email=False,
        )
        db.commit()
        recipient = org_recipient(db, payment.organization_id)
        if recipient:
            send_payment_confirmation_email(
                recipient,
                amount=float(amount),
                plan=payment.plan,
                billing_period=payment.billing_period,
                receipt_number=payment.mpesa_receipt_number,
                period_end=sub.current_period_end,
            )
    elif normalized == "reject":
        payment.status = "failed"
        payment.callback_status = "invalid"
        payment.activation_status = "rejected"
        payment.failure_reason = reason.strip()
        db.add(
            ManualPaymentVerification(
                subscription_payment_id=payment.id,
                organization_id=payment.organization_id,
                reviewer_host_id=reviewer.id,
                reviewer_email=reviewer.email,
                transaction_reference=payment.submitted_receipt_reference or "",
                amount=Decimal(str(payment.amount)),
                decision="rejected",
                reason=reason.strip(),
                verified_at=_now(),
            )
        )
        db.commit()
        from backend.app.services.notification_service import notify_org

        notify_org(
            db,
            organization_id=payment.organization_id,
            kind="payment_failed",
            title="M-Pesa payment could not be verified",
            body=f"Reason: {reason.strip()}. Your plan was not changed. Contact support if this is incorrect.",
            dedupe_key=f"subscription-payment-{payment.id}-manual-rejected",
            email=True,
        )
        db.commit()
    else:
        payment.status = "under_review"
        payment.activation_status = "pending"
        payment.failure_reason = reason.strip()
        db.add(
            ManualPaymentVerification(
                subscription_payment_id=payment.id,
                organization_id=payment.organization_id,
                reviewer_host_id=reviewer.id,
                reviewer_email=reviewer.email,
                transaction_reference=payment.submitted_receipt_reference or "",
                amount=Decimal(str(payment.amount)),
                decision="needs_info",
                reason=reason.strip(),
                verified_at=_now(),
            )
        )
        db.commit()

    db.refresh(payment)
    return payment


def verify_subscription_entitlement(db: Session, organization_id: str, required_feature: str) -> bool:
    """Compatibility helper: returns True when the organisation's plan grants a feature."""
    from backend.app.services.subscription_service import get_plan_config, get_subscription

    _, effective_plan = get_subscription(db, organization_id)
    config = get_plan_config(db, effective_plan)
    return bool(config["features"].get(required_feature, False))
