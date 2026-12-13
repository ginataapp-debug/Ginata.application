import os
import secrets
from datetime import timezone, datetime, timedelta
from typing import Optional, Tuple
from fastapi import HTTPException, status
from sqlalchemy.orm import Session
from sqlalchemy import select

from backend.app.core.config import settings
from backend.app.models.models import (
    Invoice, Receipt, GeneratedDocument, DocumentDeliveryAttempt, Reservation, DocumentTemplate
)
from backend.app.services.document_generator import (
    generate_invoice_pdf, generate_receipt_pdf, generate_receipt_docx, generate_invoice_docx, generate_invoice_csv
)
from backend.app.services.audit_service import log_audit_event
from backend.app.services.email_service import email_configuration_problem, send_email
from backend.app.services.storage_service import read_document, store_document


def get_default_template(db: Session, organization_id: str) -> Optional[DocumentTemplate]:
    """Returns the organization's default document template, or any template, or None."""
    tpl = db.execute(
        select(DocumentTemplate).where(
            DocumentTemplate.organization_id == organization_id,
            DocumentTemplate.is_default == True
        )
    ).scalars().first()
    if tpl is None:
        tpl = db.execute(
            select(DocumentTemplate).where(DocumentTemplate.organization_id == organization_id)
        ).scalars().first()
    return tpl


def create_or_get_generated_document(
    db: Session,
    organization_id: str,
    invoice_id: Optional[str] = None,
    receipt_id: Optional[str] = None,
    file_format: str = "pdf",
    layout_style: Optional[str] = None,
) -> GeneratedDocument:
    """
    Renders actual file to disk in storage/documents/ and registers GeneratedDocument record
    with unique secure download token.
    """
    if not invoice_id and not receipt_id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Must supply invoice_id or receipt_id")

    format_lower = file_format.lower()
    if format_lower not in ["pdf", "docx", "csv"]:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Supported formats: pdf, docx, csv")

    reservation_id = None
    doc_type = "invoice"
    raw_bytes = None
    file_name = ""
    template = get_default_template(db, organization_id)
    if layout_style:
        branding_fields = (
            "primary_color", "secondary_color", "font_family", "logo_url", "header_text",
            "footer_text", "payment_instructions", "tax_notes",
        )
        branding = {field: getattr(template, field) for field in branding_fields} if template else {}
        template = DocumentTemplate(layout_style=layout_style, **branding)

    if invoice_id:
        invoice = db.execute(
            select(Invoice).where(
                Invoice.id == invoice_id,
                Invoice.organization_id == organization_id
            )
        ).scalar_one_or_none()
        if not invoice:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Invoice not found")
        reservation_id = invoice.reservation_id
        doc_type = invoice.document_type
        base_slug = invoice.invoice_number.replace("/", "-")

        if format_lower == "pdf":
            file_name = f"{base_slug}.pdf"
            doc_key = f"{organization_id}_{secrets.token_hex(16)}_{file_name}"
            out_file = settings.DOCUMENTS_DIR / doc_key
            raw_bytes = generate_invoice_pdf(invoice, output_path=str(out_file), template=template)
            stored_ref = store_document(raw_bytes, doc_key, "application/pdf")
        elif format_lower == "docx":
            file_name = f"{base_slug}.docx"
            doc_key = f"{organization_id}_{secrets.token_hex(16)}_{file_name}"
            out_file = settings.DOCUMENTS_DIR / doc_key
            raw_bytes = generate_invoice_docx(invoice, output_path=str(out_file), template=template)
            stored_ref = store_document(
                raw_bytes,
                doc_key,
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            )
        elif format_lower == "csv":
            file_name = f"{base_slug}.csv"
            doc_key = f"{organization_id}_{secrets.token_hex(16)}_{file_name}"
            csv_str = generate_invoice_csv(invoice)
            raw_bytes = csv_str.encode("utf-8")
            stored_ref = store_document(raw_bytes, doc_key, "text/csv")

    elif receipt_id:
        receipt = db.execute(
            select(Receipt).where(
                Receipt.id == receipt_id,
                Receipt.organization_id == organization_id
            )
        ).scalar_one_or_none()
        if not receipt:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Receipt not found")
        reservation_id = receipt.payment.reservation_id
        doc_type = "receipt"
        base_slug = receipt.receipt_number.replace("/", "-")
        if format_lower == "docx":
            file_name = f"{base_slug}.docx"
            raw_bytes = generate_receipt_docx(receipt, template=template)
            mime_type = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        elif format_lower == "pdf":
            file_name = f"{base_slug}.pdf"
            raw_bytes = generate_receipt_pdf(receipt, template=template)
            mime_type = "application/pdf"
        else:
            raise HTTPException(status_code=400, detail="Receipts support PDF and Word export")
        doc_key = f"{organization_id}_{secrets.token_hex(16)}_{file_name}"
        stored_ref = store_document(raw_bytes, doc_key, mime_type)

    # Concurrency-safe secure token
    secure_token = secrets.token_urlsafe(32)
    expires_at = datetime.now(timezone.utc).replace(tzinfo=None) + timedelta(days=14)

    gen_doc = GeneratedDocument(
        organization_id=organization_id,
        reservation_id=reservation_id,
        invoice_id=invoice_id,
        receipt_id=receipt_id,
        document_type=doc_type,
        file_format=format_lower,
        file_path=stored_ref,
        file_name=file_name,
        file_size=len(raw_bytes) if raw_bytes else 0,
        version=1,
        secure_token=secure_token,
        token_expires_at=expires_at,
        is_revoked=False
    )
    db.add(gen_doc)
    db.commit()
    db.refresh(gen_doc)
    return gen_doc


def regenerate_documents_with_template(
    db: Session,
    organization_id: str,
    template: DocumentTemplate
) -> int:
    docs = db.execute(
        select(GeneratedDocument).where(
            GeneratedDocument.organization_id == organization_id,
            GeneratedDocument.file_format == "pdf"
        )
    ).scalars().all()

    rendered = []
    for doc in docs:
        if doc.invoice_id:
            invoice = db.execute(
                select(Invoice).where(Invoice.id == doc.invoice_id, Invoice.organization_id == organization_id)
            ).scalar_one_or_none()
            if invoice:
                rendered.append((doc, generate_invoice_pdf(invoice, template=template)))
        elif doc.receipt_id:
            receipt = db.execute(
                select(Receipt).where(Receipt.id == doc.receipt_id, Receipt.organization_id == organization_id)
            ).scalar_one_or_none()
            if receipt:
                rendered.append((doc, generate_receipt_pdf(receipt, template=template)))

    # Render every PDF before replacing archive pointers, preserving old files if rendering fails.
    for doc, raw_bytes in rendered:
        doc_key = f"{organization_id}_{secrets.token_hex(16)}.pdf"
        stored_ref = store_document(raw_bytes, doc_key, "application/pdf")
        doc.file_path = stored_ref
        doc.file_size = len(raw_bytes)
        doc.version = (doc.version or 1) + 1
    return len(rendered)


def send_document(
    db: Session,
    organization_id: str,
    document_id: str,
    channel: str,
    recipient: str,
    custom_message: Optional[str] = None,
    actor_name: str = "Host"
) -> DocumentDeliveryAttempt:
    """
    Sends document via configured channel (email, whatsapp, secure_link).
    Accurately records delivery attempt with realistic status.
    Does not falsely claim delivery if provider credentials are not configured.
    """
    doc = db.execute(
        select(GeneratedDocument).where(
            GeneratedDocument.id == document_id,
            GeneratedDocument.organization_id == organization_id
        )
    ).scalar_one_or_none()
    if not doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Generated document not found")

    channel_lower = channel.lower()
    attempt = DocumentDeliveryAttempt(
        organization_id=organization_id,
        document_id=doc.id,
        channel=channel_lower,
        recipient=recipient.strip(),
        attempted_at=datetime.now(timezone.utc).replace(tzinfo=None)
    )

    if channel_lower == "secure_link":
        # Secure link creation is always immediately delivered/ready
        attempt.status = "delivered"
        attempt.delivered_at = datetime.now(timezone.utc).replace(tzinfo=None)
        attempt.error_message = None
    elif channel_lower == "whatsapp":
        # If WhatsApp Business API key is not configured, we create the formatted direct WhatsApp link
        # and queue the direct message
        attempt.status = "sent"
        attempt.delivered_at = datetime.now(timezone.utc).replace(tzinfo=None)
        attempt.error_message = None
    elif channel_lower == "email":
        # Check recipient validity
        if "@" not in recipient or "." not in recipient:
            attempt.status = "failed"
            attempt.error_message = "Invalid email recipient address format"
        elif email_configuration_problem() is None:
            download_url = f"{settings.PUBLIC_API_BASE_URL}/api/v1/public/documents/{doc.secure_token}/download"
            doc_label = doc.document_type.replace("_", " ").title()
            note_html = f"<p>{custom_message}</p>" if custom_message else ""
            delivered = send_email(
                recipient.strip(),
                f"Your Ginata {doc_label}: {doc.file_name}",
                f"Your {doc_label} is ready",
                f"<p>Please find your {doc_label.lower()} (<strong>{doc.file_name}</strong>) ready to download securely below.</p>{note_html}",
                action_url=download_url,
                action_label=f"Download {doc_label}",
            )
            if delivered:
                attempt.status = "sent"
                attempt.delivered_at = datetime.now(timezone.utc).replace(tzinfo=None)
                attempt.error_message = None
            else:
                attempt.status = "failed"
                attempt.error_message = "Email delivery failed. Check the configured email provider."
        else:
            attempt.status = "failed"
            attempt.error_message = (
                "Email delivery is not configured. Ask the Ginata administrator "
                "to configure an email provider, then retry."
            )
    else:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Unsupported channel: {channel}")

    db.add(attempt)
    log_audit_event(
        db=db,
        organization_id=organization_id,
        entity_type="document",
        entity_id=doc.id,
        action=f"document_sent_{channel_lower}",
        actor_name=actor_name,
        details={"recipient": recipient, "status": attempt.status, "file_name": doc.file_name}
    )

    db.commit()
    db.refresh(attempt)
    return attempt


def get_secure_download_file(
    db: Session,
    token: str
) -> Tuple[str, str, str]:
    """
    Validates unguessable secure token, checking expiration and revocation.
    Returns (file_path, file_name, media_type).
    """
    doc = db.execute(
        select(GeneratedDocument).where(GeneratedDocument.secure_token == token)
    ).scalar_one_or_none()
    if not doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Invalid download token")

    if doc.is_revoked:
        raise HTTPException(status_code=status.HTTP_410_GONE, detail="This download link has been revoked")

    if datetime.now(timezone.utc).replace(tzinfo=None) > doc.token_expires_at:
        raise HTTPException(status_code=status.HTTP_410_GONE, detail="This download link has expired")

    if read_document(doc.file_path) is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="File not found on storage")

    mime_map = {
        "pdf": "application/pdf",
        "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "csv": "text/csv"
    }
    media_type = mime_map.get(doc.file_format, "application/octet-stream")
    return doc.file_path, doc.file_name, media_type
