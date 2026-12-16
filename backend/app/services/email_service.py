"""Reliable transactional email delivery and branded templates for Ginata."""

from __future__ import annotations

from base64 import urlsafe_b64encode
import html
import logging
import smtplib
import ssl
from datetime import datetime
from email.message import EmailMessage
from email.policy import SMTP as SMTP_POLICY
from email.utils import formataddr
from typing import Optional

import httpx

from backend.app.core.config import settings

logger = logging.getLogger("uvicorn.error")


def email_configuration_problem() -> str | None:
    if settings.EMAIL_PROVIDER == "brevo":
        missing = [k for k in ("BREVO_API_KEY", "BREVO_FROM_EMAIL") if not getattr(settings, k).strip()]
        if missing:
            return f"Email delivery is not configured. Set {', '.join(missing)}."
        return None
    if settings.EMAIL_PROVIDER == "gmail":
        required = ("GMAIL_CLIENT_ID", "GMAIL_CLIENT_SECRET", "GMAIL_REFRESH_TOKEN", "GMAIL_FROM_EMAIL")
        missing = [name for name in required if not getattr(settings, name)]
        if missing:
            return f"Email delivery is not configured. Set {', '.join(missing)}."
        return None
    if not settings.SMTP_HOST.strip() or not settings.SMTP_FROM_EMAIL.strip():
        return "Email delivery is not configured. Set SMTP_HOST and SMTP_FROM_EMAIL."
    if not settings.SMTP_USE_SSL and not settings.SMTP_STARTTLS:
        return "Email delivery requires SMTP SSL or STARTTLS."
    return None


def smtp_api_status(code: int) -> str:
    if 200 <= code < 300:
        return "sent"
    if code == 429:
        return "retry"
    # A server-side failure from a send endpoint can follow acceptance.
    return "uncertain" if code >= 500 or code == 408 else "failed"


def _brevo_rejection(response: httpx.Response) -> str:
    """Return only fixed categories. Provider details can contain sensitive data."""
    try:
        data = response.json()
    except (ValueError, httpx.ResponseNotRead):
        return "unknown"
    if not isinstance(data, dict):
        return "unknown"
    message = str(data.get("message", "")).lower()
    if any(word in message for word in ("ip address", "unauthorized ip", "unrecognised ip", "unrecognized ip")):
        return "ip_restriction"
    if any(word in message for word in ("key not found", "invalid api key", "invalid api-key", "api key is invalid", "api key not found")):
        return "key_rejected"
    if "permission" in message or "scope" in message:
        return "permission_denied"
    if "sender" in message:
        return "sender_rejected"
    return "unknown"


def brevo_delivery_result(recipient: str, subject: str, plain: str, markup: str | None = None,
                          *, event_id: str | None = None) -> str:
    """Use the configured transactional sender. Never replay an ambiguous submission."""
    if not settings.BREVO_API_KEY.strip() or not settings.BREVO_FROM_EMAIL.strip():
        return "failed"
    payload = {
        "sender": {"name": "Ginata", "email": settings.BREVO_FROM_EMAIL},
        "to": [{"email": recipient}], "subject": subject, "textContent": plain,
    }
    if markup:
        payload["htmlContent"] = markup
    if event_id:
        payload["tags"] = [event_id]
    try:
        response = httpx.post(
            "https://api.brevo.com/v3/smtp/email",
            headers={"api-key": settings.BREVO_API_KEY}, json=payload, timeout=10,
        )
    except httpx.RequestError as exc:
        logger.warning("Brevo request failed (%s).", type(exc).__name__)
        return "retry" if isinstance(exc, (httpx.ConnectError, httpx.ConnectTimeout, httpx.PoolTimeout)) else "uncertain"
    if not response.is_success:
        logger.warning("Brevo email request returned HTTP %s (%s).", response.status_code, _brevo_rejection(response))
    return smtp_api_status(response.status_code)


def gmail_delivery_result(message: EmailMessage) -> str:
    try:
        token_response = httpx.post(
            "https://oauth2.googleapis.com/token",
            data={
                "client_id": settings.GMAIL_CLIENT_ID,
                "client_secret": settings.GMAIL_CLIENT_SECRET,
                "refresh_token": settings.GMAIL_REFRESH_TOKEN,
                "grant_type": "refresh_token",
            },
            timeout=10,
        )
    except httpx.RequestError as exc:
        logger.warning("Gmail OAuth request failed (%s).", type(exc).__name__)
        return "retry"

    try:
        token_data = token_response.json()
    except ValueError:
        token_data = None
    if not token_response.is_success:
        error = token_data.get("error") if isinstance(token_data, dict) else None
        if error == "invalid_grant":
            logger.warning("Gmail refresh token was rejected (invalid_grant). Authorize the sender again.")
        elif error == "invalid_client":
            logger.warning("Gmail OAuth client was rejected (invalid_client). Check the client ID and secret.")
        else:
            logger.warning("Gmail OAuth refresh failed (HTTP %s).", token_response.status_code)
        return "retry" if token_response.status_code == 429 or token_response.status_code >= 500 else "failed"
    access_token = token_data.get("access_token") if isinstance(token_data, dict) else None
    if not isinstance(access_token, str) or not access_token:
        logger.warning("Gmail OAuth response did not include an access token.")
        return "retry"

    raw = urlsafe_b64encode(message.as_bytes(policy=SMTP_POLICY)).decode("ascii")
    try:
        response = httpx.post(
            "https://gmail.googleapis.com/gmail/v1/users/me/messages/send",
            headers={"Authorization": f"Bearer {access_token}"},
            json={"raw": raw},
            timeout=10,
        )
    except httpx.RequestError as exc:
        logger.warning("Gmail send request failed (%s).", type(exc).__name__)
        return "retry" if isinstance(exc, (httpx.ConnectError, httpx.ConnectTimeout, httpx.PoolTimeout)) else "uncertain"
    if not response.is_success:
        logger.warning("Gmail send request was refused (HTTP %s). Check API access, sender, and scope.", response.status_code)
        return smtp_api_status(response.status_code)
    logger.info("Gmail API accepted a Ginata email.")
    return "sent"



def _send_gmail(message: EmailMessage) -> bool:
    return gmail_delivery_result(message) == "sent"


def _deliver_email(recipient: str, subject: str, plain: str, markup: str | None = None) -> bool:
    problem = email_configuration_problem()
    if problem:
        logger.warning("%s", problem)
        return False

    if settings.EMAIL_PROVIDER == "brevo":
        return brevo_delivery_result(recipient, subject, plain, markup) == "sent"

    sender_name = (settings.SMTP_FROM_NAME or "").strip()
    message = EmailMessage()
    use_gmail = settings.EMAIL_PROVIDER == "gmail"
    sender = settings.GMAIL_FROM_EMAIL if use_gmail else settings.SMTP_FROM_EMAIL.strip()
    message["Subject"], message["To"] = subject, recipient
    message["From"] = formataddr((sender_name, sender)) if sender_name else sender
    message.set_content(plain)
    if markup:
        message.add_alternative(markup, subtype="html")
    if use_gmail:
        return _send_gmail(message)
    try:
        context = ssl.create_default_context()
        if settings.SMTP_USE_SSL:
            connection = smtplib.SMTP_SSL(settings.SMTP_HOST, settings.SMTP_PORT, timeout=15, context=context)
        else:
            connection = smtplib.SMTP(settings.SMTP_HOST, settings.SMTP_PORT, timeout=15)
        with connection as smtp:
            if not settings.SMTP_USE_SSL:
                smtp.starttls(context=context)
            if settings.SMTP_USERNAME:
                smtp.login(settings.SMTP_USERNAME, settings.SMTP_PASSWORD)
            if smtp.send_message(message):
                logger.warning("SMTP refused the recipient.")
                return False
    except (OSError, smtplib.SMTPException) as exc:
        logger.warning("SMTP email request failed (%s).", type(exc).__name__)
        return False
    return True


def _branded_html(title: str, body_html: str, action_url: Optional[str] = None, action_label: str = "Open Ginata") -> str:
    action = ""
    if action_url:
        safe_url = html.escape(action_url, quote=True)
        safe_label = html.escape(action_label)
        action = (
            f'<p style="margin:28px 0 8px;">'
            f'<a href="{safe_url}" style="background:#003329;color:#ffffff;padding:12px 22px;'
            f'border-radius:8px;text-decoration:none;font-weight:600;display:inline-block;">{safe_label}</a></p>'
        )
    return f"""<!doctype html>
<html><body style="margin:0;padding:0;background:#f6f4ee;font-family:Arial,Helvetica,sans-serif;color:#1f2a24;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0">
    <tr><td align="center" style="padding:32px 16px;">
      <table role="presentation" width="100%" style="max-width:560px;background:#ffffff;border-radius:14px;overflow:hidden;border:1px solid #e5e7eb;">
        <tr><td style="background:#003329;padding:22px 28px;color:#f3e6c4;font-size:20px;font-weight:bold;letter-spacing:2px;">GINATA <span style="font-size:11px;font-weight:normal;letter-spacing:1.5px;color:#d8efe4;display:block;margin-top:4px;">PROPERTY MANAGEMENT</span></td></tr>
        <tr><td style="padding:30px 28px;">
          <h1 style="margin:0 0 14px;font-size:21px;color:#003329;">{html.escape(title)}</h1>
          <div style="font-size:15px;line-height:1.65;color:#3f4a44;">{body_html}</div>
          {action}
          <p style="margin-top:30px;font-size:12px;color:#8a948e;">You are receiving this because you are a Ginata host. Manage notification preferences inside your Ginata account.</p>
        </td></tr>
        <tr><td style="background:#f3f6f1;padding:16px 28px;font-size:11px;color:#7d8881;">Ginata Property Management &middot; Nairobi, Kenya &middot; ginata.app@gmail.com</td></tr>
      </table>
    </td></tr>
  </table>
</body></html>"""


def send_email(
    to_address: str,
    subject: str,
    title: str,
    body: str,
    action_url: Optional[str] = None,
    action_label: str = "Open Ginata",
    plain_text: Optional[str] = None,
) -> bool:
    """Send a branded email. Returns False (without raising) when delivery fails."""
    recipient = (to_address or "").strip()
    if not recipient or "@" not in recipient:
        return False
    lowered_recipient = recipient.lower()
    lowered_host = settings.SMTP_HOST.lower() if settings.EMAIL_PROVIDER == "smtp" else ""
    # Never attempt network delivery to test/example addresses (used by the test suite).
    if (
        lowered_recipient.endswith(".test")
        or ".example." in lowered_recipient
        or lowered_host.endswith(".test")
        or ".example." in lowered_host
    ):
        logger.info("Email delivery skipped for a test recipient.")
        return False
    return _deliver_email(
        recipient, subject,
        plain_text or f"{title}\n\n{body}\n\nGinata Property Management",
        _branded_html(title, body, action_url, action_label=action_label),
    )


def _app_url() -> str:
    return f"{settings.APP_URL.rstrip('/')}/app/"


def send_welcome_email(email: str, full_name: str, trial_ends_at: Optional[datetime] = None) -> bool:
    name = html.escape(full_name or "Host")
    trial_note = ""
    if trial_ends_at is not None:
        trial_note = (
            f"<p>Your <strong>7-day Pro free trial</strong> is now active until "
            f"<strong>{trial_ends_at:%d %b %Y}</strong>. No payment card is required, "
            f"and when your trial ends your account automatically moves to the free Starter plan "
            f"with all your properties, bookings, and documents preserved.</p>"
        )
    body = (
        f"<p>Karibu, {name}!</p>"
        f"<p>Welcome to <strong>Ginata Property Management</strong> — your workspace for properties, "
        f"bookings, guest check-ins, invoices, and financial reporting.</p>"
        f"{trial_note}"
        f"<p>Add your first property, invite your team, or explore your calendar anytime.</p>"
    )
    return send_email(
        email,
        "Welcome to Ginata — your 7-day Pro trial is active",
        "Welcome to Ginata",
        body,
        action_url=_app_url(),
        action_label="Open Host Workspace",
    )


def send_trial_started_email(email: str, full_name: str, trial_ends_at: datetime) -> bool:
    return send_welcome_email(email, full_name, trial_ends_at=trial_ends_at)


def send_trial_reminder_email(email: str, days_left: int, trial_ends_at: Optional[datetime] = None) -> bool:
    day_word = "day" if days_left == 1 else "days"
    expiry_text = f" on <strong>{trial_ends_at:%d %b %Y}</strong>" if trial_ends_at else ""
    body = (
        f"<p>Your <strong>7-day Pro free trial</strong> ends in <strong>{days_left} {day_word}</strong>{expiry_text}.</p>"
        f"<p>Upgrade to <strong>Pro</strong> or <strong>Premium</strong> via M-Pesa anytime to keep up to 15 or 50 active "
        f"properties, Google Forms check-in sync, iCal channel calendars, and custom branding.</p>"
        f"<p>If you prefer not to upgrade, no automatic charge will happen — your account will move smoothly to the free Starter plan and all your data stays safe.</p>"
    )
    return send_email(
        email,
        f"Your Ginata Pro trial ends in {days_left} {day_word}",
        f"{days_left} {day_word} left in your Pro trial",
        body,
        action_url=_app_url(),
        action_label="Choose a Subscription",
    )


def send_trial_expired_email(email: str) -> bool:
    body = (
        "<p>Your 7-day Pro free trial has ended, and your organisation has moved to the free <strong>Starter</strong> plan.</p>"
        "<p><strong>All your properties, reservations, guest records, invoices, and uploaded photos have been preserved.</strong></p>"
        "<p>You can continue using Starter for up to 2 active properties or upgrade to Pro or Premium whenever you are ready.</p>"
    )
    return send_email(
        email,
        "Your Ginata Pro trial has ended — Starter plan is active",
        "Your Pro trial has ended",
        body,
        action_url=_app_url(),
        action_label="View Subscription Plans",
    )


def send_payment_confirmation_email(
    email: str,
    *,
    amount: float,
    plan: str,
    billing_period: str,
    receipt_number: Optional[str] = None,
    period_end: Optional[datetime] = None,
) -> bool:
    receipt_line = f"<p><strong>M-Pesa Receipt:</strong> {html.escape(receipt_number)}</p>" if receipt_number else ""
    period_line = f"<p><strong>Active until:</strong> {period_end:%d %b %Y}</p>" if period_end else ""
    body = (
        f"<p>Thank you! We received your subscription payment of <strong>KES {amount:,.2f}</strong>.</p>"
        f"<p><strong>Plan:</strong> {html.escape(plan.title())} ({html.escape(billing_period.title())})</p>"
        f"{receipt_line}{period_line}"
        f"<p>Your plan entitlements are now active across all your devices.</p>"
    )
    return send_email(
        email,
        f"Payment confirmed — Ginata {plan.title()} plan",
        "Subscription payment received",
        body,
        action_url=_app_url(),
        action_label="View Receipt & Plan",
    )


def send_payment_failure_email(email: str, *, reason: str, plan: str) -> bool:
    body = (
        f"<p>Your M-Pesa payment attempt for the <strong>{html.escape(plan.title())}</strong> plan could not be completed.</p>"
        f"<p><strong>Details:</strong> {html.escape(reason)}</p>"
        f"<p>Your existing subscription and data were <strong>not</strong> changed or deleted. You can retry payment anytime from Subscription &amp; Billing.</p>"
    )
    return send_email(
        email,
        "Ginata payment could not be completed",
        "Payment not completed",
        body,
        action_url=_app_url(),
        action_label="Retry Payment",
    )


def send_subscription_changed_email(email: str, *, plan: str, status: str) -> bool:
    body = (
        f"<p>Your Ginata subscription has been updated to <strong>{html.escape(plan.title())}</strong> "
        f"(status: <strong>{html.escape(status.replace('_', ' '))}</strong>).</p>"
        f"<p>All existing properties, bookings, guests, and documents remain preserved.</p>"
    )
    return send_email(
        email,
        f"Ginata subscription updated to {plan.title()}",
        "Subscription updated",
        body,
        action_url=_app_url(),
        action_label="View Subscription",
    )


def send_verification_email(email: str, code: str, purpose: str = "verification") -> bool:
    subject = "Reset your Ginata password" if purpose == "reset" else "Confirm your Ginata email address"
    minutes = 30 if purpose == "reset" else settings.EMAIL_OTP_TTL_MINUTES
    return _deliver_email(
        email,
        subject,
        f"Your Ginata confirmation code is {code}.\n"
        f"It expires in {minutes} minutes and can be used once.\n"
        "If you did not request this code, ignore this email.",
    )
