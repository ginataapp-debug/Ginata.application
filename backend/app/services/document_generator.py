import os
import io
import csv
from dataclasses import dataclass
from xml.sax.saxutils import escape
from datetime import datetime, date
from decimal import Decimal
from pathlib import Path
from typing import Optional, Tuple

import docx
from PIL import Image
from docx.shared import Inches, Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

from reportlab.lib.pagesizes import A4
from reportlab.lib import colors
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.utils import ImageReader
from reportlab.platypus import (
    SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle, Image as RLImage
)

from backend.app.core.config import settings
from backend.app.models.models import Invoice, Receipt, Reservation, DocumentTemplate

# Color definitions
FOREST_GREEN = colors.HexColor("#003329")
SAGE_GREEN = colors.HexColor("#466557")
WARM_CREAM = colors.HexColor("#FDF9F2")
CHARCOAL = colors.HexColor("#1C1C18")
MUTED_GRAY = colors.HexColor("#707975")
LIGHT_BG = colors.HexColor("#F7F3EC")
BORDER_COLOR = colors.HexColor("#E6E2DB")
WHITE = colors.HexColor("#FFFFFF")


_FONT_TRIPLES = {
    "sans": ("Helvetica", "Helvetica-Bold", "Helvetica-Oblique"),
    "serif": ("Times-Roman", "Times-Bold", "Times-Italic"),
    "mono": ("Courier", "Courier-Bold", "Courier-Oblique"),
}


def _resolve_font_triple(font_family: Optional[str]) -> Tuple[str, str, str]:
    key = (font_family or "").lower()
    if any(t in key for t in ("playfair", "times", "serif", "georgia", "garamond", "didot")):
        return _FONT_TRIPLES["serif"]
    if any(t in key for t in ("courier", "mono", "consolas", "typewriter")):
        return _FONT_TRIPLES["mono"]
    # Plus Jakarta Sans, Helvetica, Arial, Roboto, empty -> clean sans (original look)
    return _FONT_TRIPLES["sans"]


def _hex_to_color(value: Optional[str], fallback):
    if not value:
        return fallback
    try:
        color = colors.HexColor(value.strip())
    except (TypeError, ValueError):
        return fallback
    channels = [value / 12.92 if value <= .04045 else ((value + .055) / 1.055) ** 2.4
                for value in color.rgb()]
    luminance = sum(channel * weight for channel, weight in zip(channels, (.2126, .7152, .0722)))
    return color if 1.05 / (luminance + .05) >= 4.5 else fallback


@dataclass
class _DocTheme:
    regular: str = "Helvetica"
    bold: str = "Helvetica-Bold"
    italic: str = "Helvetica-Oblique"
    primary: colors.Color = FOREST_GREEN
    secondary: colors.Color = SAGE_GREEN
    layout: str = "minimalist_luxury"

    @property
    def header_centered(self) -> bool:
        return self.layout == "classic_monograph"

    @property
    def header_band(self) -> bool:
        return self.layout == "modern_corporate"

    @property
    def filled_table_header(self) -> bool:
        return self.layout != "classic_monograph"


def _resolve_theme(template: Optional[DocumentTemplate]) -> _DocTheme:
    if template is None:
        return _DocTheme()
    regular, bold, italic = _resolve_font_triple(template.font_family)
    return _DocTheme(
        regular=regular,
        bold=bold,
        italic=italic,
        primary=_hex_to_color(template.primary_color, FOREST_GREEN),
        secondary=_hex_to_color(template.secondary_color, SAGE_GREEN),
        layout=(template.layout_style or "minimalist_luxury").lower(),
    )


def format_quantity(quantity: Decimal) -> str:
    return format(Decimal(str(quantity)).normalize(), ',f')


def format_kes(amount: Decimal, currency: str = "KES") -> str:
    """Formats decimal amount into readable currency string (e.g. KES 15,000.00)."""
    return f"{currency} {amount:,.2f}"


def get_logo_path(custom_logo_url: Optional[str] = None) -> Optional[str | io.BytesIO]:
    """Finds valid logo file path."""
    if custom_logo_url:
        from pathlib import Path
        from backend.app.services.storage_service import read_image, validate_image
        from fastapi import HTTPException
        from urllib.parse import urlsplit
        try:
            parsed = urlsplit(custom_logo_url)
            if parsed.path.startswith("/api/v1/media/") and (not parsed.netloc or custom_logo_url.startswith(settings.PUBLIC_API_BASE_URL + "/api/v1/media/")):
                data, _ = read_image(parsed.path.rsplit("/", 1)[-1])
                return io.BytesIO(data)
            # Path traversal protection: validate path components before resolving
            if custom_logo_url.startswith("/uploads/"):
                # Strip uploads prefix and normalize, but reject path traversal sequences
                relative_path = custom_logo_url.removeprefix("/uploads/")
                # Reject any .. or absolute paths that escape the uploads directory
                if ".." in relative_path.split("/") or relative_path.startswith("/"):
                    raise ValueError("Invalid logo path: path traversal detected")
                path = settings.UPLOADS_DIR / relative_path
            else:
                path = Path(custom_logo_url)
            # Resolve and verify the path stays within UPLOADS_DIR
            resolved = path.resolve()
            uploads_resolved = settings.UPLOADS_DIR.resolve()
            if not resolved.is_relative_to(uploads_resolved):
                raise ValueError("Invalid logo path: path escapes uploads directory")
            if not resolved.is_file():
                raise ValueError("Logo file not found")
            validate_image(resolved.read_bytes())
            return str(resolved)
        except HTTPException as exc:
            if exc.status_code >= 500:
                raise HTTPException(503, "Could not load your business logo. Please try again.") from exc
            return None
        except (OSError, ValueError):
            # A stale custom logo should never silently become Ginata artwork.
            return None
    static_logo = settings.STATIC_DIR / "logo.png"
    if static_logo.exists():
        return str(static_logo)
    return None


def _fit_logo(logo_url: Optional[str]):
    source = get_logo_path(logo_url)
    if source is None:
        return None
    try:
        width, height = ImageReader(source).getSize()
        if isinstance(source, io.BytesIO):
            source.seek(0)
        scale = min(144 / width, 56 / height)
        return RLImage(source, width=width * scale, height=height * scale)
    except (OSError, ValueError, ZeroDivisionError):
        return None


def _brand_logo(organization, template, fallback=None):
    if organization is not None:
        return organization.logo_url
    return (template.logo_url if template else None) or fallback


def _document_heading(theme, brand, logo_url, title, reference, description, width):
    on_dark = WHITE if theme.header_band else theme.primary
    secondary = WHITE if theme.header_band else theme.secondary
    align = 1 if theme.header_centered else 0
    display = "Times-Bold" if theme.header_centered else theme.bold
    brand_style = ParagraphStyle("BrandName", fontName=display, fontSize=16, leading=20,
                                 textColor=on_dark, alignment=align)
    size = 20 if len(title) > 13 else 26
    title_style = ParagraphStyle("DocumentName", fontName=display, fontSize=size, leading=size+4,
                                 textColor=on_dark, alignment=align if theme.header_centered else 2)
    meta_style = ParagraphStyle("DocumentMeta", fontName=theme.regular, fontSize=10, leading=15,
                                textColor=secondary, alignment=title_style.alignment)
    identity = [Paragraph(escape(brand), brand_style)]
    logo = _fit_logo(logo_url)
    if logo:
        logo.hAlign = "CENTER" if theme.header_centered else "LEFT"
        if theme.header_band:
            # Protect transparent and dark marks from the brand-coloured band.
            tile = Table([[logo]], colWidths=[logo.drawWidth + 12], hAlign="LEFT")
            tile.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), WHITE)]))
            logo = tile
        identity[:0] = [logo, Spacer(1, 6)]
    meta = [Paragraph(escape(title), title_style), Paragraph(escape(reference), meta_style),
            Paragraph(escape(description), meta_style)]
    if theme.header_centered:
        rows, widths = [[identity + [Spacer(1, 8)] + meta]], [width]
    else:
        rows, widths = [[identity, meta]], [width * .48, width * .52]
    heading = Table(rows, colWidths=widths)
    heading.setStyle(TableStyle([
        ("ALIGN", (0, 0), (-1, -1), "CENTER" if theme.header_centered else "LEFT"),
        ("BACKGROUND", (0, 0), (-1, -1), theme.primary if theme.header_band else WHITE),
        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
        ("TOPPADDING", (0, 0), (-1, -1), 12 if theme.header_band else 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 12),
        ("LEFTPADDING", (0, 0), (-1, -1), 12 if theme.header_band else 0),
        ("RIGHTPADDING", (0, 0), (-1, -1), 12 if theme.header_band else 0),
        ("LINEBELOW", (0, 0), (-1, -1), .8, theme.secondary, 1, None, 1,
         2 if theme.header_centered else 1, 2),
    ]))
    return heading


def _document_page(canvas, doc):
    canvas.saveState()
    theme = doc.brand_theme
    if theme.header_centered:
        canvas.setStrokeColor(theme.secondary)
        canvas.setLineWidth(.6)
        for y in (A4[1]-27, A4[1]-30, 27):
            canvas.line(doc.leftMargin, y, A4[0]-doc.rightMargin, y)
    elif theme.header_band:
        canvas.setFillColor(theme.primary)
        canvas.rect(0, 0, A4[0], 5, fill=1, stroke=0)
    canvas.setStrokeColor(theme.secondary if theme.header_centered else BORDER_COLOR)
    canvas.line(doc.leftMargin, 25, A4[0] - doc.rightMargin, 25)
    canvas.setFillColor(MUTED_GRAY)
    canvas.setFont("Helvetica", 8)
    canvas.drawRightString(A4[0] - doc.rightMargin, 13, f"Page {doc.page}")
    canvas.restoreState()


def generate_invoice_pdf(
    invoice: Invoice,
    output_path: Optional[str] = None,
    template: Optional[DocumentTemplate] = None
) -> bytes:
    """
    Generates a professional PDF for an Invoice, Pro Forma, or Quotation using ReportLab.
    Layout, typography and colors follow the supplied DocumentTemplate when provided.
    """
    theme = _resolve_theme(template)
    buffer = io.BytesIO()
    doc = SimpleDocTemplate(
        buffer,
        pagesize=A4,
        rightMargin=36,
        leftMargin=36,
        topMargin=36,
        bottomMargin=36
    )

    styles = getSampleStyleSheet()
    
    title_style = ParagraphStyle(
        "DocTitle",
        parent=styles["Heading1"],
        fontName=theme.bold,
        fontSize=20,
        leading=24,
        textColor=theme.primary
    )
    subtitle_style = ParagraphStyle(
        "DocSubtitle",
        parent=styles["Normal"],
        fontName=theme.bold,
        fontSize=10,
        leading=13,
        textColor=theme.secondary
    )
    body_style = ParagraphStyle(
        "DocBody",
        parent=styles["Normal"],
        fontName=theme.regular,
        fontSize=10,
        leading=14,
        textColor=CHARCOAL
    )
    body_bold = ParagraphStyle(
        "DocBodyBold",
        parent=body_style,
        fontName=theme.bold
    )
    table_header = ParagraphStyle(
        "TableHeader",
        parent=styles["Normal"],
        fontName=theme.bold,
        fontSize=9,
        leading=11,
        textColor=WHITE if theme.filled_table_header else theme.primary
    )
    table_cell = ParagraphStyle(
        "TableCell",
        parent=styles["Normal"],
        fontName=theme.regular,
        fontSize=9.5,
        leading=13,
        textColor=CHARCOAL
    )
    table_cell_bold = ParagraphStyle(
        "TableCellBold",
        parent=styles["Normal"],
        fontName=theme.bold,
        fontSize=9.5,
        leading=13,
        textColor=CHARCOAL
    )

    story = []

    # The template name is presentation. The invoice still shows the actual issuer below.
    brand = (template.header_text if template else None) or invoice.supplier_name
    logo_url = _brand_logo(invoice.organization, template, invoice.supplier_logo_url)
    label = {"pro_forma": "Pro forma invoice", "quotation": "Quotation"}.get(invoice.document_type, "Invoice")
    story.append(_document_heading(
        theme, brand, logo_url, label, invoice.invoice_number,
        f"Issued {invoice.issue_date:%d %b %Y}  |  Due {invoice.due_date:%d %b %Y}  |  {invoice.status.replace('_', ' ').title()}",
        510,
    ))
    story.append(Spacer(1, 16))

    # 2. Supplier & Guest / Company Billing Details
    supplier_lines = [
        Paragraph("Issued by", subtitle_style),
        Paragraph(escape(invoice.supplier_name), body_bold),
        Paragraph(escape(invoice.supplier_address or "Kenya"), body_style),
    ]
    for contact in (invoice.supplier_email, invoice.supplier_phone):
        if contact:
            supplier_lines.append(Paragraph(escape(contact), body_style))

    billing_lines = [
        Paragraph("Billed to", subtitle_style),
        Paragraph(escape(invoice.billing_name), body_bold),
    ]
    if invoice.billing_company_pin:
        billing_lines.append(Paragraph(f"Tax PIN: {escape(invoice.billing_company_pin)}", body_style))
    if invoice.billing_company_name:
        billing_lines.append(Paragraph(f"<b>Company:</b> {escape(invoice.billing_company_name)}", body_bold))
        if invoice.billing_company_address:
            billing_lines.append(Paragraph(escape(invoice.billing_company_address), body_style))
    if invoice.billing_email:
        billing_lines.append(Paragraph(f"Email: {escape(invoice.billing_email)}", body_style))
    if invoice.billing_phone:
        billing_lines.append(Paragraph(f"Phone: {escape(invoice.billing_phone)}", body_style))

    parties_table = Table([[supplier_lines, billing_lines]], colWidths=[255, 255])
    parties_table.setStyle(TableStyle([
        ('VALIGN', (0, 0), (-1, -1), 'TOP'),
        ('BACKGROUND', (0, 0), (-1, -1), LIGHT_BG if theme.header_band else WHITE),
        ('LINEAFTER', (0, 0), (0, 0), 0.5, BORDER_COLOR),
        ('TOPPADDING', (0, 0), (-1, -1), 8),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 8),
        ('LEFTPADDING', (0, 0), (-1, -1), 10),
        ('RIGHTPADDING', (0, 0), (-1, -1), 10),
    ]))
    story.append(parties_table)
    story.append(Spacer(1, 15))

    # 3. Reservation Details Card
    res = invoice.reservation
    prop_name = res.property.name if res and res.property else "Accommodation"
    dates_desc = f"{res.check_in_date.strftime('%d %b %Y')} to {res.check_out_date.strftime('%d %b %Y')} ({res.number_of_nights} nights • {res.number_of_guests} guests)" if res else "Stay Details"
    
    res_table = Table([
        [
            Paragraph("<b>Reservation Reference:</b>", body_bold),
            Paragraph(escape((res.booking_reference or res.id[:8]) if res else "DIRECT"), body_style),
            Paragraph("<b>Property:</b>", body_bold),
            Paragraph(escape(prop_name), body_style)
        ],
        [
            Paragraph("<b>Stay Duration:</b>", body_bold),
            Paragraph(dates_desc, body_style),
            Paragraph("<b>Booking Source:</b>", body_bold),
            Paragraph(escape((res.booking_source or "Direct").upper()) if res else "DIRECT", body_style)
        ]
    ], colWidths=[120, 135, 95, 160])
    res_table.setStyle(TableStyle([
        ('BACKGROUND', (0, 0), (-1, -1), WARM_CREAM),
        ('BOX', (0, 0), (-1, -1), 0.5, BORDER_COLOR),
        ('VALIGN', (0, 0), (-1, -1), 'MIDDLE'),
        ('TOPPADDING', (0, 0), (-1, -1), 5),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 5),
        ('LEFTPADDING', (0, 0), (-1, -1), 8),
    ]))
    if res:
        story.append(res_table)
        story.append(Spacer(1, 15))

    # 4. Itemized Line Items Table
    headers = [
        Paragraph("#", table_header),
        Paragraph("Description", table_header),
        Paragraph("Qty", table_header),
        Paragraph("Unit Price", table_header),
        Paragraph("Tax", table_header),
        Paragraph("Total", table_header)
    ]
    items_data = [headers]

    for idx, li in enumerate(invoice.line_items, start=1):
        items_data.append([
            Paragraph(str(idx), table_cell),
            Paragraph(escape(li.description), table_cell_bold),
            Paragraph(format_quantity(li.quantity), table_cell),
            Paragraph(format_kes(li.unit_price, invoice.currency), table_cell),
            Paragraph(format_kes(li.tax_amount, invoice.currency), table_cell),
            Paragraph(format_kes(li.total_amount, invoice.currency), table_cell_bold)
        ])

    for row in items_data:
        for cell in row[2:]:
            cell.style = cell.style.clone(cell.style.name + "Numeric", alignment=2)
    items_table = Table(items_data, colWidths=[23, 159, 38, 98, 87, 105], repeatRows=1, splitInRow=1)
    items_style = [
        ('ALIGN', (0, 0), (-1, 0), 'LEFT'),
        ('VALIGN', (0, 0), (-1, -1), 'MIDDLE'),
        ('TOPPADDING', (0, 0), (-1, -1), 6),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 6),
        ('LINEBELOW', (0, 0), (-1, -1), 0.4, BORDER_COLOR),
        ('ROWBACKGROUNDS', (0, 1), (-1, -1), [WHITE, LIGHT_BG if theme.header_band else WHITE]),
    ]
    if theme.filled_table_header:
        items_style.append(('BACKGROUND', (0, 0), (-1, 0), theme.primary))
    else:
        # Classic Monograph: unfilled header ruled in the primary color.
        items_style += [
            ('BACKGROUND', (0, 0), (-1, 0), WHITE),
            ('LINEABOVE', (0, 0), (-1, 0), 1.5, theme.primary),
            ('LINEBELOW', (0, 0), (-1, 0), 1.5, theme.primary),
        ]
    items_table.setStyle(TableStyle(items_style))
    story.append(items_table)
    story.append(Spacer(1, 12))

    # 5. Financial Totals Table
    totals_data = [
        [Paragraph("<b>Subtotal:</b>", body_style), Paragraph(format_kes(invoice.subtotal, invoice.currency), body_style)],
        [Paragraph("<b>VAT / Taxes:</b>", body_style), Paragraph(format_kes(invoice.tax_total, invoice.currency), body_style)],
    ]
    if invoice.discount_total > 0:
        totals_data.append([
            Paragraph("<b>Discount:</b>", body_style),
            Paragraph(f"-{format_kes(invoice.discount_total, invoice.currency)}", body_style)
        ])
    totals_data.append([
        Paragraph("<b>Grand Total:</b>", body_bold),
        Paragraph(format_kes(invoice.grand_total, invoice.currency), body_bold)
    ])
    totals_data.append([
        Paragraph("<b>Payments Received:</b>", body_style),
        Paragraph(format_kes(invoice.amount_paid, invoice.currency), body_style)
    ])
    # Paragraph fragments take their ink at construction, before table styling.
    label_style = subtitle_style.clone(
        "BalanceLabel", textColor=WHITE if theme.header_band else theme.secondary,
    )
    amount_style = title_style.clone(
        "BalanceAmount", textColor=WHITE if theme.header_band else theme.primary,
        fontName="Times-Bold" if theme.header_centered else theme.bold,
        fontSize=18, leading=23, spaceAfter=0,
    )
    totals_data.append([
        Paragraph("Balance outstanding", label_style),
        Paragraph(format_kes(invoice.balance_due, invoice.currency), amount_style)
    ])

    for _, amount in totals_data:
        amount.style = amount.style.clone(amount.style.name + "Amount", alignment=2)
    totals_table = Table(totals_data, colWidths=[124, 202], hAlign="RIGHT")
    totals_table.setStyle(TableStyle([
        ('BACKGROUND', (0, -1), (-1, -1), theme.primary if theme.header_band else WHITE if theme.header_centered else LIGHT_BG),
        ('LINEABOVE', (0, -1), (-1, -1), 0.75, theme.secondary),
        ('VALIGN', (0, 0), (-1, -1), 'MIDDLE'),
        ('TOPPADDING', (0, 0), (-1, -1), 3),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 3),
    ]))

    story.append(totals_table)
    story.append(Spacer(1, 15))

    # 6. Payment Instructions & Footer
    instructions_block = []
    payment_instructions = template.payment_instructions if template and template.payment_instructions is not None else invoice.payment_instructions
    if payment_instructions:
        instructions_block.append(Paragraph("<b>PAYMENT INSTRUCTIONS</b>", subtitle_style))
        instructions_block.append(Paragraph(escape(payment_instructions), body_style))
    if template and template.tax_notes:
        instructions_block.append(Paragraph(escape(template.tax_notes), body_style))
        instructions_block.append(Spacer(1, 4))
    if invoice.payment_terms:
        instructions_block.append(Paragraph(f"<b>Terms:</b> {escape(invoice.payment_terms)}", body_style))
    if invoice.notes:
        instructions_block.append(Paragraph(f"<b>Notes:</b> {escape(invoice.notes)}", body_style))
    footer = template.footer_text if template and template.footer_text is not None else invoice.footer
    if footer:
        instructions_block.append(Spacer(1, 6))
        instructions_block.append(Paragraph(f"<i>{escape(footer)}</i>", body_style))

    if instructions_block:
        instr_table = Table([[flowable] for flowable in instructions_block], colWidths=[510], splitInRow=1)
        instr_table.setStyle(TableStyle([
            ('BACKGROUND', (0, 0), (-1, -1), LIGHT_BG if theme.header_band else WHITE),
            ('LINEABOVE', (0, 0), (-1, 0), 0.5, BORDER_COLOR),
            ('TOPPADDING', (0, 0), (-1, -1), 4),
            ('BOTTOMPADDING', (0, 0), (-1, -1), 4),
            ('LEFTPADDING', (0, 0), (-1, -1), 10),
            ('RIGHTPADDING', (0, 0), (-1, -1), 10),
        ]))
        story.append(instr_table)

    doc.brand_theme = theme
    doc.build(story, onFirstPage=_document_page, onLaterPages=_document_page)
    pdf_bytes = buffer.getvalue()
    buffer.close()

    if output_path:
        with open(output_path, "wb") as f:
            f.write(pdf_bytes)

    return pdf_bytes


def _receipt_details(receipt: Receipt) -> list[tuple[str, str]]:
    payment = receipt.payment
    reservation = payment.reservation if payment else None
    property_name = reservation.property.name if reservation and reservation.property else "Accommodation"
    reference = reservation.booking_reference if reservation else None
    return [
        ("Received from", receipt.issued_to_name or "Guest"),
        ("Payment method", (receipt.payment_method or "other").replace("_", " ").title()),
        ("Transaction reference", receipt.transaction_reference or (payment.transaction_reference if payment else None) or "Not provided"),
        ("Payment for", f"{property_name} · {reference}" if reference else property_name),
        ("Verification", "Host confirmed" if payment and payment.is_verified else "Recorded by host"),
        ("Remaining balance", format_kes(receipt.remaining_balance, receipt.currency)),
        ("Issued by", receipt.issued_by_name or "Host"),
    ]


def generate_receipt_pdf(
    receipt: Receipt,
    output_path: Optional[str] = None,
    template: Optional[DocumentTemplate] = None
) -> bytes:
    """
    Generates an official Payment Receipt PDF using ReportLab.
    Layout, typography and colors follow the supplied DocumentTemplate when provided.
    """
    theme = _resolve_theme(template)
    buffer = io.BytesIO()
    doc = SimpleDocTemplate(
        buffer,
        pagesize=A4,
        rightMargin=40,
        leftMargin=40,
        topMargin=40,
        bottomMargin=40
    )

    styles = getSampleStyleSheet()
    title_style = ParagraphStyle(
        "RecTitle",
        parent=styles["Heading1"],
        fontName=theme.bold,
        fontSize=20,
        leading=24,
        textColor=theme.primary
    )
    subtitle_style = ParagraphStyle(
        "RecSub",
        parent=styles["Normal"],
        fontName=theme.bold,
        fontSize=11,
        leading=14,
        textColor=theme.secondary
    )
    body_style = ParagraphStyle(
        "RecBody",
        parent=styles["Normal"],
        fontName=theme.regular,
        fontSize=10.5,
        leading=15,
        textColor=CHARCOAL
    )
    body_bold = ParagraphStyle(
        "RecBodyBold",
        parent=body_style,
        fontName=theme.bold
    )
    big_amount = ParagraphStyle(
        "RecBigAmt",
        parent=styles["Heading1"],
        fontName=theme.bold,
        fontSize=22,
        leading=26,
        textColor=theme.primary
    )

    story = []

    payment = receipt.payment
    reservation = payment.reservation if payment else None
    organization = reservation.organization if reservation else None
    brand_name = (template.header_text if template else None) or (
        organization.name if organization else "Ginata Property Management"
    )
    logo_url = _brand_logo(organization, template)
    story.append(_document_heading(
        theme, brand_name, logo_url, "OFFICIAL RECEIPT", receipt.receipt_number,
        f"Issued {receipt.receipt_date:%d %b %Y}", 500,
    ))
    story.append(Spacer(1, 16))

    if theme.header_centered:
        big_amount.fontName = "Times-Bold"
        big_amount.alignment = subtitle_style.alignment = 1
    elif theme.header_band:
        big_amount.textColor = subtitle_style.textColor = WHITE
    # Amount Received Callout Box
    amt_box = Table([
        [
            [
                Paragraph("AMOUNT RECEIVED", subtitle_style),
                Paragraph(format_kes(receipt.amount_received, receipt.currency), big_amount)
            ]
        ]
    ], colWidths=[500])
    amt_box.setStyle(TableStyle([
        ('BACKGROUND', (0, 0), (-1, -1), theme.primary if theme.header_band else WHITE if theme.header_centered else LIGHT_BG),
        ('LINEBELOW', (0, 0), (-1, -1), .8, theme.secondary),
        ('ALIGN', (0, 0), (-1, -1), 'CENTER'),
        ('VALIGN', (0, 0), (-1, -1), 'MIDDLE'),
        ('TOPPADDING', (0, 0), (-1, -1), 12),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 12),
        ('LEFTPADDING', (0, 0), (-1, -1), 20),
    ]))
    story.append(amt_box)
    story.append(Spacer(1, 20))

    details_data = [
        [Paragraph(escape(label), body_bold), Paragraph(escape(value), body_style)]
        for label, value in _receipt_details(receipt)
    ]

    for _, value in details_data:
        value.style = value.style.clone("ReceiptValue", alignment=2)
    details_table = Table(details_data, colWidths=[151, 349])
    details_table.setStyle(TableStyle([
        ('VALIGN', (0, 0), (-1, -1), 'MIDDLE'),
        ('LINEBELOW', (0, 0), (-1, -1), 0.4, BORDER_COLOR),
        ('ROWBACKGROUNDS', (0, 0), (-1, -1), [WHITE, LIGHT_BG if theme.header_band else WHITE]),
        ('TOPPADDING', (0, 0), (-1, -1), 6),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 6),
        ('LEFTPADDING', (0, 0), (-1, -1), 10),
    ]))
    story.append(details_table)
    story.append(Spacer(1, 18))

    if template and template.footer_text:
        story.append(Spacer(1, 12))
        story.append(Paragraph(escape(template.footer_text), body_style))

    doc.brand_theme = theme
    doc.build(story, onFirstPage=_document_page, onLaterPages=_document_page)
    pdf_bytes = buffer.getvalue()
    buffer.close()

    if output_path:
        with open(output_path, "wb") as f:
            f.write(pdf_bytes)

    return pdf_bytes


def _word_color(color):
    return RGBColor(*(round(channel * 255) for channel in color.rgb()))


def _word_document(theme):
    document = docx.Document()
    section = document.sections[0]
    section.page_width = Pt(A4[0])
    section.page_height = Pt(A4[1])
    section.top_margin = section.bottom_margin = Inches(.65)
    section.left_margin = section.right_margin = Inches(.65)
    family = {"Times-Roman": "Georgia", "Courier": "Courier New"}.get(theme.regular, "Arial")
    normal = document.styles["Normal"]
    normal.font.name, normal.font.size, normal.font.color.rgb = family, Pt(10), _word_color(CHARCOAL)
    for name, size, color in (("Heading 1", 24, theme.primary), ("Heading 2", 15, theme.secondary)):
        font = document.styles[name].font
        font.name, font.size, font.color.rgb = family, Pt(size), _word_color(color)
    return document


def _shade_cell(cell, color):
    fill = OxmlElement("w:shd")
    fill.set(qn("w:fill"), str(_word_color(color)))
    cell._tc.get_or_add_tcPr().append(fill)


def _word_heading(document, theme, brand, label):
    identity = document.add_paragraph(brand)
    heading = document.add_heading(label, level=1)
    if theme.header_centered:
        for line in (identity, heading):
            line.alignment = WD_ALIGN_PARAGRAPH.CENTER
            for run in line.runs:
                run.font.name = "Georgia"
    elif theme.header_band:
        band = OxmlElement("w:shd")
        band.set(qn("w:fill"), str(_word_color(theme.primary)))
        heading._p.get_or_add_pPr().append(band)
        heading.paragraph_format.space_before = Pt(6)
        for run in heading.runs:
            run.font.color.rgb = _word_color(WHITE)


def _word_logo(document, logo_url, theme):
    source = get_logo_path(logo_url)
    if source is None:
        return
    try:
        png = io.BytesIO()
        with Image.open(source) as image:
            width, height = image.size
            image.thumbnail((576, 224))
            image.convert("RGBA").save(png, format="PNG")
        png.seek(0)
        scale = min(144 / width, 56 / height)
        document.add_picture(png, width=Pt(width * scale), height=Pt(height * scale))
        if theme.header_centered:
            document.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER
    except (OSError, ValueError, ZeroDivisionError):
        return


def generate_receipt_docx(receipt: Receipt, template: Optional[DocumentTemplate] = None) -> bytes:
    theme = _resolve_theme(template)
    document = _word_document(theme)
    organization = receipt.payment.reservation.organization if receipt.payment and receipt.payment.reservation else None
    brand = (template.header_text if template else None) or (organization.name if organization else "Ginata Property Management")
    logo = _brand_logo(organization, template)
    _word_logo(document, logo, theme)
    _word_heading(document, theme, brand, "Official receipt")
    document.add_paragraph(f"{receipt.receipt_number}  |  {receipt.receipt_date:%d %B %Y}")
    document.add_heading(f"Amount received: {format_kes(receipt.amount_received, receipt.currency)}", level=2)
    table = document.add_table(rows=0, cols=2)
    table.style = "Table Grid"
    for label, value in _receipt_details(receipt):
        key, detail = table.add_row().cells
        key.text, detail.text = label, value
        key.paragraphs[0].runs[0].bold = True
        _shade_cell(key, LIGHT_BG)
    if template and template.footer_text:
        document.add_paragraph(template.footer_text)
    buffer = io.BytesIO()
    document.save(buffer)
    return buffer.getvalue()


def generate_invoice_docx(
    invoice: Invoice,
    output_path: Optional[str] = None,
    template: Optional[DocumentTemplate] = None,
) -> bytes:
    """
    Generates a structured, editable Microsoft Word (.docx) document for an Invoice using python-docx.
    Allows recipients to edit or insert company logos.
    """
    theme = _resolve_theme(template)
    doc = _word_document(theme)

    # Document Header Title
    doc_label = "INVOICE"
    if invoice.document_type == "pro_forma":
        doc_label = "PRO FORMA INVOICE"
    elif invoice.document_type == "quotation":
        doc_label = "PRICE QUOTATION"

    _word_logo(doc, _brand_logo(invoice.organization, template, invoice.supplier_logo_url), theme)
    _word_heading(doc, theme, (template.header_text if template else None) or invoice.supplier_name, doc_label)

    # Invoice Meta
    p_meta = doc.add_paragraph()
    p_meta.add_run(f"Invoice Number: {invoice.invoice_number}\n").bold = True
    p_meta.add_run(f"Issue Date: {invoice.issue_date.strftime('%d %B %Y')}\n")
    p_meta.add_run(f"Due Date: {invoice.due_date.strftime('%d %B %Y')}\n")
    p_meta.add_run(f"Status: {invoice.status.upper()}")

    # Supplier & Customer Tables
    table_parties = doc.add_table(rows=1, cols=2)
    table_parties.alignment = WD_TABLE_ALIGNMENT.CENTER
    cell_sup, cell_cust = table_parties.rows[0].cells

    p_sup = cell_sup.paragraphs[0]
    p_sup.add_run("ISSUER / HOST:\n").bold = True
    p_sup.add_run(f"{invoice.supplier_name}\n")
    if invoice.supplier_address:
        p_sup.add_run(f"{invoice.supplier_address}\n")
    if invoice.supplier_email:
        p_sup.add_run(f"Email: {invoice.supplier_email}\n")
    if invoice.supplier_phone:
        p_sup.add_run(f"Phone: {invoice.supplier_phone}\n")

    p_cust = cell_cust.paragraphs[0]
    p_cust.add_run("BILLED TO:\n").bold = True
    p_cust.add_run(f"{invoice.billing_name}\n")
    if invoice.billing_company_name:
        p_cust.add_run(f"Company: {invoice.billing_company_name}\n").bold = True
        if invoice.billing_company_pin:
            p_cust.add_run(f"Company Tax PIN: {invoice.billing_company_pin}\n")
        if invoice.billing_company_address:
            p_cust.add_run(f"{invoice.billing_company_address}\n")
    if invoice.billing_email:
        p_cust.add_run(f"Email: {invoice.billing_email}\n")
    if invoice.billing_phone:
        p_cust.add_run(f"Phone: {invoice.billing_phone}\n")

    doc.add_paragraph()  # spacer

    # Itemized Table
    table_items = doc.add_table(rows=1, cols=6)
    table_items.alignment = WD_TABLE_ALIGNMENT.CENTER
    table_items.style = "Table Grid"
    table_items.rows[0]._tr.get_or_add_trPr().append(OxmlElement("w:tblHeader"))
    table_items.autofit = False
    for column, width in zip(table_items.columns, (27, 177, 37, 83, 73, 104)):
        column.width = Pt(width)
    hdr_cells = table_items.rows[0].cells
    hdr_titles = ["#", "Description", "Qty", "Unit Price", "Tax", "Total"]
    for i, title in enumerate(hdr_titles):
        hdr_cells[i].text = title
        hdr_cells[i].width = table_items.columns[i].width
        run = hdr_cells[i].paragraphs[0].runs[0]
        run.bold = True
        run.font.color.rgb = _word_color(WHITE if theme.filled_table_header else theme.primary)
        _shade_cell(hdr_cells[i], theme.primary if theme.filled_table_header else WHITE)

    for idx, li in enumerate(invoice.line_items, start=1):
        row_cells = table_items.add_row().cells
        row_cells[0].text = str(idx)
        row_cells[1].text = li.description
        row_cells[2].text = format_quantity(li.quantity)
        row_cells[3].text = format_kes(li.unit_price, invoice.currency)
        row_cells[4].text = format_kes(li.tax_amount, invoice.currency)
        row_cells[5].text = format_kes(li.total_amount, invoice.currency)

    doc.add_paragraph()  # spacer

    # Totals
    p_tot = doc.add_paragraph()
    p_tot.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    p_tot.add_run(f"Subtotal: {format_kes(invoice.subtotal, invoice.currency)}\n")
    p_tot.add_run(f"Taxes / VAT: {format_kes(invoice.tax_total, invoice.currency)}\n")
    if invoice.discount_total > 0:
        p_tot.add_run(f"Discounts: -{format_kes(invoice.discount_total, invoice.currency)}\n")
    p_tot.add_run(f"Grand Total: {format_kes(invoice.grand_total, invoice.currency)}\n").bold = True
    p_tot.add_run(f"Amount Paid: {format_kes(invoice.amount_paid, invoice.currency)}\n")
    p_tot.add_run(f"Balance Outstanding: {format_kes(invoice.balance_due, invoice.currency)}\n").bold = True

    # Payment Instructions
    payment_instructions = template.payment_instructions if template and template.payment_instructions is not None else invoice.payment_instructions
    if payment_instructions:
        p_inst = doc.add_paragraph()
        p_inst.add_run("Payment Instructions:\n").bold = True
        p_inst.add_run(payment_instructions)

    if invoice.notes:
        p_notes = doc.add_paragraph()
        p_notes.add_run("Notes:\n").bold = True
        p_notes.add_run(invoice.notes)

    if template and template.tax_notes:
        doc.add_paragraph(template.tax_notes)
    footer = template.footer_text if template and template.footer_text is not None else invoice.footer
    if footer:
        doc.add_paragraph(footer)

    buffer = io.BytesIO()
    doc.save(buffer)
    docx_bytes = buffer.getvalue()
    buffer.close()

    if output_path:
        with open(output_path, "wb") as f:
            f.write(docx_bytes)

    return docx_bytes


def generate_invoice_csv(invoice: Invoice) -> str:
    """
    Generates structured CSV export of invoice line items and totals.
    """
    output = io.StringIO()
    writer = csv.writer(output)

    # Header metadata
    writer.writerow(["Ginata Property Management - Invoice Export"])
    writer.writerow(["Invoice Number", invoice.invoice_number])
    writer.writerow(["Document Type", invoice.document_type])
    writer.writerow(["Issue Date", invoice.issue_date.isoformat()])
    writer.writerow(["Due Date", invoice.due_date.isoformat()])
    writer.writerow(["Supplier", invoice.supplier_name])
    writer.writerow(["Billed To", invoice.billing_name])
    if invoice.billing_company_name:
        writer.writerow(["Company", invoice.billing_company_name])
    writer.writerow(["Currency", invoice.currency])
    writer.writerow([])

    # Table
    writer.writerow(["Position", "Description", "Quantity", "Unit Price", "Tax Amount", "Discount Amount", "Total Amount"])
    for li in invoice.line_items:
        writer.writerow([
            li.position + 1,
            li.description,
            str(li.quantity),
            str(li.unit_price),
            str(li.tax_amount),
            str(li.discount_amount),
            str(li.total_amount)
        ])

    writer.writerow([])
    writer.writerow(["Subtotal", str(invoice.subtotal)])
    writer.writerow(["Tax Total", str(invoice.tax_total)])
    writer.writerow(["Discount Total", str(invoice.discount_total)])
    writer.writerow(["Grand Total", str(invoice.grand_total)])
    writer.writerow(["Amount Paid", str(invoice.amount_paid)])
    writer.writerow(["Balance Due", str(invoice.balance_due)])

    return output.getvalue()
