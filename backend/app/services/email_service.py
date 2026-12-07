"""Reliable transactional email delivery for Ginata notifications."""

from __future__ import annotations

import logging
import smtplib
import ssl
from email.message import EmailMessage
from typing import Optional

from backend.app.core.config import settings

logger = logging.getLogger("uvicorn.error")


def smtp_configured() -> bool:
    return bool(settings.SMTP_HOST and settings.SMTP_FROM_EMAIL)


def _branded_html(title: str, body: str, action_url: Optional[str] = None) -> str:
    action = ""
    if action_url:
        action = (
            f'<p style="margin:28px 0 8px;">'
            f'<a href="{action_url}" style="background:#003329;color:#ffffff;padding:12px 22px;'
            f'border-radius:8px;text-decoration:none;font-weight:600;display:inline-block;">Open Ginata</a></p>'
        )
    return f"""<!doctype html>
<html><body style="margin:0;padding:0;background:#f6f4ee;font-family:Arial,Helvetica,sans-serif;color:#1f2a24;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0">
    <tr><td align="center" style="padding:32px 16px;">
      <table role="presentation" width="100%" style="max-width:560px;background:#ffffff;border-radius:14px;overflow:hidden;">
        <tr><td style="background:#003329;padding:22px 28px;color:#f3e6c4;font-size:20px;font-weight:bold;letter-spacing:1px;">GINATA</td></tr>
        <tr><td style="padding:30px 28px;">
          <h1 style="margin:0 0 14px;font-size:21px;color:#003329;">{title}</h1>
          <div style="font-size:15px;line-height:1.65;color:#3f4a44;">{body}</div>
          {action}
          <p style="margin-top:30px;font-size:12px;color:#8a948e;">You are receiving this because you are a Ginata host. Sign in to manage notification preferences.</p>
        </td></tr>
        <tr><td style="background:#f3f6f1;padding:16px 28px;font-size:11px;color:#7d8881;">Ginata Property Management &middot; Nairobi, Kenya</td></tr>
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
) -> bool:
    """Send a branded email. Returns False (without raising) when delivery fails."""
    recipient = (to_address or "").strip()
    if not recipient or "@" not in recipient:
        return False
    lowered_recipient = recipient.lower()
    lowered_host = (settings.SMTP_HOST or "").lower()
    # Never attempt network delivery to test/example addresses (used by the test suite).
    if (
        lowered_recipient.endswith(".test")
        or ".example." in lowered_recipient
        or lowered_host.endswith(".test")
        or ".example." in lowered_host
    ):
        logger.info("Email delivery skipped for test recipient %s.", recipient)
        return False
    if not smtp_configured():
        logger.warning("Email delivery skipped for %s: SMTP is not configured.", recipient)
        return False

    message = EmailMessage()
    message["Subject"] = subject
    message["From"] = settings.SMTP_FROM_EMAIL
    message["To"] = recipient
    message.set_content(f"{title}\n\n{body}\n\nGinata Property Management")
    message.add_alternative(_branded_html(title, body, action_url), subtype="html")

    try:
        context = ssl.create_default_context()
        if settings.SMTP_USE_SSL:
            connection = smtplib.SMTP_SSL(settings.SMTP_HOST, settings.SMTP_PORT, timeout=20, context=context)
        else:
            connection = smtplib.SMTP(settings.SMTP_HOST, settings.SMTP_PORT, timeout=20)
        with connection as smtp:
            if settings.SMTP_STARTTLS and not settings.SMTP_USE_SSL:
                smtp.starttls(context=context)
            if settings.SMTP_USERNAME:
                smtp.login(settings.SMTP_USERNAME, settings.SMTP_PASSWORD)
            refused = smtp.send_message(message)
            if refused:
                logger.warning("SMTP refused recipients for %s: %s", recipient, refused)
                return False
        return True
    except (OSError, smtplib.SMTPException) as exc:
        logger.exception("Failed to deliver email to %s: %s", recipient, exc)
        return False


def send_verification_email(email: str, code: str, purpose: str = "verification") -> None:
    subject = "Reset your Ginata password" if purpose == "reset" else "Confirm your Ginata email address"
    title = "Password reset code" if purpose == "reset" else "Confirm your email address"
    minutes = 30 if purpose == "reset" else settings.EMAIL_OTP_TTL_MINUTES
    body = (
        f"<p>Your Ginata confirmation code is:</p>"
        f'<p style="font-size:30px;letter-spacing:8px;font-weight:bold;color:#003329;">{code}</p>'
        f"<p>This code expires in {minutes} minutes and can be used once. "
        "If you did not request this code, you can safely ignore this email.</p>"
    )
    if not send_email(email, subject, title, body):
        raise RuntimeError("Email delivery is unavailable")
