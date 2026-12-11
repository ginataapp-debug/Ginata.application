import csv
import html
import io
from datetime import date, datetime, time, timedelta
from decimal import Decimal
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.responses import Response
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from backend.app.api.deps import get_current_org_id
from backend.app.core.database import get_db
from backend.app.models.models import Expense, Payment, Property, Reservation
from backend.app.schemas.schemas import ExpenseCreate, ExpenseResponse, ExpenseUpdate
from backend.app.services.audit_service import log_audit_event

router = APIRouter(prefix="/finances", tags=["Finances & Expenses"])

PERIODS = ("daily", "weekly", "monthly", "annual", "custom")


def _as_date(value: Any, fallback: date) -> date:
    if value is None:
        return fallback
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    return date.fromisoformat(str(value))


def _date_range(start_date: Optional[date], end_date: Optional[date]) -> tuple[date, date]:
    today = date.today()
    end = _as_date(end_date, today)
    start = _as_date(start_date, end - timedelta(days=29))
    if start > end:
        raise HTTPException(status_code=422, detail="Start date must be on or before the end date.")
    if (end - start).days > 731:
        raise HTTPException(status_code=422, detail="Choose a date range of two years or less.")
    return start, end


def _range_datetimes(start: date, end: date) -> tuple[datetime, datetime]:
    return datetime.combine(start, time.min), datetime.combine(end + timedelta(days=1), time.min)


def _overlap_nights(reservation: Reservation, start: date, end: date) -> int:
    latest_start = max(reservation.check_in_date, start)
    earliest_end = min(reservation.check_out_date, end + timedelta(days=1))
    return max(0, (earliest_end - latest_start).days)


def _reservation_value(reservation: Reservation, nights: int) -> Decimal:
    total_nights = max(1, reservation.number_of_nights or 1)
    return (Decimal(str(reservation.total_amount or 0)) * Decimal(nights) / Decimal(total_nights)).quantize(Decimal("0.01"))


def _reservation_commission(reservation: Reservation, nights: int) -> Decimal:
    total_nights = max(1, reservation.number_of_nights or 1)
    return (Decimal(str(reservation.agent_commission_amount or 0)) * Decimal(nights) / Decimal(total_nights)).quantize(Decimal("0.01"))


def _bucket_start(day: date, period: str) -> date:
    if period == "weekly":
        return day - timedelta(days=day.weekday())
    if period == "monthly":
        return day.replace(day=1)
    if period == "annual":
        return day.replace(month=1, day=1)
    return day


def _next_bucket(start: date, period: str) -> date:
    if period == "weekly":
        return start + timedelta(days=7)
    if period == "monthly":
        if start.month == 12:
            return start.replace(year=start.year + 1, month=1, day=1)
        return start.replace(month=start.month + 1, day=1)
    if period == "annual":
        return start.replace(year=start.year + 1)
    return start + timedelta(days=1)


def _bucket_days(start: date, end: date) -> int:
    return max(1, (end - start).days + 1)


def _financial_data(
    db: Session,
    org_id: str,
    start: date,
    end: date,
    property_id: Optional[str] = None,
    period: str = "monthly",
) -> Dict[str, Any]:
    """Compute cash-basis revenue (verified payments only) and operating metrics."""
    start_dt, end_dt = _range_datetimes(start, end)

    prop_query = select(Property).where(Property.organization_id == org_id)
    if property_id:
        prop_query = prop_query.where(Property.id == property_id)
    properties = db.execute(prop_query.order_by(Property.name.asc())).scalars().all()
    property_ids = [prop.id for prop in properties]

    reservation_query = select(Reservation).where(
        Reservation.organization_id == org_id,
        Reservation.reservation_status != "cancelled",
        Reservation.check_in_date < end + timedelta(days=1),
        Reservation.check_out_date > start,
    )
    if property_id:
        reservation_query = reservation_query.where(Reservation.property_id == property_id)
    reservations = db.execute(reservation_query).scalars().all()

    payment_query = (
        select(Payment, Reservation.property_id)
        .join(Reservation, Payment.reservation_id == Reservation.id)
        .where(
            Payment.organization_id == org_id,
            Payment.is_verified.is_(True),
            Payment.payment_date >= start_dt,
            Payment.payment_date < end_dt,
        )
    )
    if property_id:
        payment_query = payment_query.where(Reservation.property_id == property_id)
    payment_rows = db.execute(payment_query).all()

    expense_query = select(Expense).where(
        Expense.organization_id == org_id,
        Expense.expense_date >= start,
        Expense.expense_date <= end,
    )
    if property_id:
        expense_query = expense_query.where(Expense.property_id == property_id)
    expenses = db.execute(expense_query).scalars().all()

    unverified_total = db.scalar(
        select(func.coalesce(func.sum(Payment.amount), 0))
        .join(Reservation, Payment.reservation_id == Reservation.id)
        .where(
            Payment.organization_id == org_id,
            Payment.is_verified.is_(False),
            Payment.payment_date >= start_dt,
            Payment.payment_date < end_dt,
            *((Reservation.property_id == property_id,) if property_id else ()),
        )
    ) or 0

    verified_revenue = sum((Decimal(str(payment.amount or 0)) for payment, _ in payment_rows), Decimal("0.00"))
    total_expenses = sum((Decimal(str(expense.amount or 0)) for expense in expenses), Decimal("0.00"))
    total_nights = sum(_overlap_nights(res, start, end) for res in reservations)
    booked_value = sum(
        (_reservation_value(res, _overlap_nights(res, start, end)) for res in reservations),
        Decimal("0.00"),
    )
    agent_commissions = sum(
        (_reservation_commission(res, _overlap_nights(res, start, end)) for res in reservations),
        Decimal("0.00"),
    )
    pending_balance = sum((Decimal(str(res.balance_due or 0)) for res in reservations), Decimal("0.00"))
    available_nights = max(1, len(properties)) * _bucket_days(start, end)

    per_property: List[Dict[str, Any]] = []
    for prop in properties:
        prop_reservations = [res for res in reservations if res.property_id == prop.id]
        prop_nights = sum(_overlap_nights(res, start, end) for res in prop_reservations)
        prop_value = sum(
            (_reservation_value(res, _overlap_nights(res, start, end)) for res in prop_reservations),
            Decimal("0.00"),
        )
        prop_revenue = sum(
            (Decimal(str(payment.amount or 0)) for payment, pid in payment_rows if pid == prop.id),
            Decimal("0.00"),
        )
        prop_expenses = sum(
            (Decimal(str(expense.amount or 0)) for expense in expenses if expense.property_id == prop.id),
            Decimal("0.00"),
        )
        prop_available = _bucket_days(start, end)
        per_property.append(
            {
                "property_id": prop.id,
                "property_name": prop.name,
                "property_type": prop.property_type,
                "status": prop.status,
                "bookings": len(prop_reservations),
                "nights_booked": prop_nights,
                "occupancy_rate": round(prop_nights / max(1, prop_available) * 100, 1),
                "adr": float((prop_value / prop_nights).quantize(Decimal("0.01"))) if prop_nights else 0.0,
                "booked_revenue": float(prop_value),
                "verified_revenue": float(prop_revenue),
                "expenses": float(prop_expenses),
                "net_profit": float(prop_revenue - prop_expenses),
            }
        )

    # Series buckets
    series: List[Dict[str, Any]] = []
    cursor = _bucket_start(start, period)
    while cursor <= end:
        bucket_end = min(end, _next_bucket(cursor, period) - timedelta(days=1))
        bucket_start = max(start, cursor)
        bucket_reservations = [
            res for res in reservations
            if res.check_in_date <= bucket_end and res.check_out_date > bucket_start
        ]
        bucket_nights = sum(_overlap_nights(res, bucket_start, bucket_end) for res in bucket_reservations)
        bucket_value = sum(
            (_reservation_value(res, _overlap_nights(res, bucket_start, bucket_end)) for res in bucket_reservations),
            Decimal("0.00"),
        )
        bucket_revenue = sum(
            (
                Decimal(str(payment.amount or 0))
                for payment, _ in payment_rows
                if bucket_start <= payment.payment_date.date() <= bucket_end
            ),
            Decimal("0.00"),
        )
        bucket_expenses = sum(
            (Decimal(str(expense.amount or 0)) for expense in expenses if bucket_start <= expense.expense_date <= bucket_end),
            Decimal("0.00"),
        )
        bucket_available = max(1, len(properties)) * _bucket_days(bucket_start, bucket_end)
        series.append(
            {
                "period_start": bucket_start.isoformat(),
                "period_end": bucket_end.isoformat(),
                "label": _bucket_label(bucket_start, bucket_end, period),
                "bookings": len(bucket_reservations),
                "nights_booked": bucket_nights,
                "occupancy_rate": round(bucket_nights / bucket_available * 100, 1),
                "adr": float((bucket_value / bucket_nights).quantize(Decimal("0.01"))) if bucket_nights else 0.0,
                "booked_revenue": float(bucket_value),
                "verified_revenue": float(bucket_revenue),
                "expenses": float(bucket_expenses),
                "net_profit": float(bucket_revenue - bucket_expenses),
            }
        )
        cursor = _next_bucket(cursor, period)

    return {
        "currency": "KES",
        "start_date": start.isoformat(),
        "end_date": end.isoformat(),
        "period": period,
        "gross_booked_revenue": float(booked_value),
        "gross_revenue": float(booked_value),
        "verified_revenue": float(verified_revenue),
        "collected_revenue": float(verified_revenue),
        "unverified_payments": float(unverified_total),
        "pending_balance": float(pending_balance),
        "total_agent_commissions": float(agent_commissions),
        "total_expenses": float(total_expenses),
        "net_operating_profit": float(booked_value - agent_commissions - total_expenses),
        "verified_net_profit": float(verified_revenue - total_expenses),
        "net_profit": float(verified_revenue - total_expenses),
        "bookings": len(reservations),
        "nights_booked": total_nights,
        "available_nights": available_nights,
        "occupancy_rate": round(total_nights / max(1, available_nights) * 100, 1),
        "adr": float((booked_value / total_nights).quantize(Decimal("0.01"))) if total_nights else 0.0,
        "per_property": per_property,
        "series": series,
    }


def _bucket_label(bucket_start: date, bucket_end: date, period: str) -> str:
    if period == "monthly":
        return bucket_start.strftime("%b %Y")
    if period == "annual":
        return str(bucket_start.year)
    if period == "weekly":
        return f"{bucket_start:%d %b} - {bucket_end:%d %b %Y}"
    if bucket_start == bucket_end:
        return bucket_start.strftime("%d %b %Y")
    return f"{bucket_start:%d %b} - {bucket_end:%d %b %Y}"


@router.get("/expenses", response_model=List[ExpenseResponse])
def list_expenses(
    property_id: Optional[str] = None,
    category: Optional[str] = None,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    query = select(Expense).where(Expense.organization_id == org_id)
    if property_id:
        query = query.where(Expense.property_id == property_id)
    if category:
        query = query.where(func.lower(Expense.category) == category.lower())
    query = query.order_by(Expense.expense_date.desc(), Expense.created_at.desc())
    return db.execute(query).scalars().all()


@router.get("/expenses/export")
def export_expenses_csv(
    property_id: Optional[str] = None,
    category: Optional[str] = None,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Exports the expenses ledger as a CSV spreadsheet."""
    from backend.app.services.subscription_service import require_feature

    require_feature(db, org_id, "finance_export")

    query = (
        select(Expense, Property.name.label("property_name"))
        .outerjoin(Property, Expense.property_id == Property.id)
        .where(Expense.organization_id == org_id)
    )
    if property_id:
        query = query.where(Expense.property_id == property_id)
    if category:
        query = query.where(func.lower(Expense.category) == category.lower())
    query = query.order_by(Expense.expense_date.desc())

    records = db.execute(query).all()
    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow([
        "Expense ID", "Date", "Property", "Category", "Title / Description",
        "Amount (KES)", "Vendor / Fundi", "Receipt / Reference", "Payment Method", "Notes",
    ])
    for row in records:
        exp = row[0]
        values = [
            exp.id,
            str(exp.expense_date),
            row[1] or "General",
            exp.category,
            exp.title,
            f"{float(exp.amount):.2f}",
            exp.vendor_name or "",
            exp.receipt_reference or "",
            exp.payment_method or "",
            exp.notes or "",
        ]
        writer.writerow([
            "'" + value if isinstance(value, str) and value.lstrip().startswith(("=", "+", "-", "@")) else value
            for value in values
        ])

    return Response(
        content=output.getvalue(),
        media_type="text/csv",
        headers={"Content-Disposition": f"attachment; filename=ginata_expenses_{date.today().isoformat()}.csv"},
    )


@router.get("/expenses/{expense_id}", response_model=ExpenseResponse)
def get_expense(
    expense_id: str,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    expense = db.execute(
        select(Expense).where(Expense.id == expense_id, Expense.organization_id == org_id)
    ).scalar_one_or_none()
    if not expense:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Expense not found")
    return expense


@router.post("/expenses", response_model=ExpenseResponse, status_code=status.HTTP_201_CREATED)
def create_expense(
    expense_in: ExpenseCreate,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    prop = db.execute(
        select(Property).where(Property.id == expense_in.property_id, Property.organization_id == org_id)
    ).scalar_one_or_none()
    if prop is None:
        raise HTTPException(status_code=404, detail="Property not found")
    if expense_in.amount <= 0:
        raise HTTPException(status_code=422, detail="Expense amount must be positive")
    if expense_in.currency != "KES":
        raise HTTPException(status_code=422, detail="Expenses must be recorded in KES")
    if expense_in.reservation_id:
        reservation = db.execute(
            select(Reservation).where(
                Reservation.id == expense_in.reservation_id,
                Reservation.organization_id == org_id,
                Reservation.property_id == expense_in.property_id,
            )
        ).scalar_one_or_none()
        if reservation is None:
            raise HTTPException(status_code=404, detail="Reservation not found for this property")
    expense = Expense(
        organization_id=org_id,
        property_id=expense_in.property_id,
        reservation_id=expense_in.reservation_id,
        title=expense_in.title,
        category=expense_in.category.strip().lower(),
        amount=expense_in.amount,
        currency=expense_in.currency or "KES",
        expense_date=expense_in.expense_date or date.today(),
        vendor_name=expense_in.vendor_name,
        receipt_reference=expense_in.receipt_reference,
        payment_method=expense_in.payment_method or "mpesa",
        notes=expense_in.notes,
    )
    db.add(expense)
    db.flush()

    log_audit_event(
        db=db,
        organization_id=org_id,
        entity_type="expense",
        entity_id=expense.id,
        action="recorded_expense",
        actor_name="Host",
        details={"title": expense.title, "amount": str(expense.amount), "property_id": expense.property_id},
    )
    db.commit()
    db.refresh(expense)
    return expense


@router.patch("/expenses/{expense_id}", response_model=ExpenseResponse)
def update_expense(
    expense_id: str,
    expense_in: ExpenseUpdate,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    expense = db.execute(
        select(Expense).where(Expense.id == expense_id, Expense.organization_id == org_id)
    ).scalar_one_or_none()
    if not expense:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Expense not found")

    if expense_in.property_id is not None:
        prop = db.execute(
            select(Property).where(Property.id == expense_in.property_id, Property.organization_id == org_id)
        ).scalar_one_or_none()
        if prop is None:
            raise HTTPException(status_code=404, detail="Property not found")
        if expense.reservation_id and expense.property_id != expense_in.property_id:
            raise HTTPException(status_code=422, detail="An expense linked to a reservation cannot move to another property")
        expense.property_id = expense_in.property_id
    if expense_in.amount is not None and expense_in.amount <= 0:
        raise HTTPException(status_code=422, detail="Expense amount must be positive")
    if expense_in.title is not None:
        expense.title = expense_in.title
    if expense_in.category is not None:
        expense.category = expense_in.category.strip().lower()
    if expense_in.amount is not None:
        expense.amount = expense_in.amount
    if expense_in.expense_date is not None:
        expense.expense_date = expense_in.expense_date
    if expense_in.vendor_name is not None:
        expense.vendor_name = expense_in.vendor_name
    if expense_in.receipt_reference is not None:
        expense.receipt_reference = expense_in.receipt_reference
    if expense_in.payment_method is not None:
        expense.payment_method = expense_in.payment_method
    if expense_in.notes is not None:
        expense.notes = expense_in.notes

    db.commit()
    db.refresh(expense)
    return expense


@router.delete("/expenses/{expense_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_expense(
    expense_id: str,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    expense = db.execute(
        select(Expense).where(Expense.id == expense_id, Expense.organization_id == org_id)
    ).scalar_one_or_none()
    if not expense:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Expense not found")
    db.delete(expense)
    db.commit()
    return None


@router.get("/summary")
def get_financial_summary(
    property_id: Optional[str] = None,
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Portfolio or per-property revenue, expenses, occupancy and net profit.

    Revenue is cash-basis and counts only verified payments; unverified amounts
    are reported separately so they can never inflate profit.
    """
    start, end = _date_range(start_date, end_date)
    return _financial_data(db, org_id, start, end, property_id, period="monthly")


@router.get("/reports")
def financial_report(
    period: str = Query(default="monthly", pattern=r"^(daily|weekly|monthly|annual|custom)$"),
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
    property_id: Optional[str] = None,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    """Daily, weekly, monthly, annual or custom-range financial reports."""
    start, end = _date_range(start_date, end_date)
    if period == "custom":
        period = "daily"
    return _financial_data(db, org_id, start, end, property_id, period=period)


@router.get("/reports/export")
def export_financial_report(
    format: str = Query(default="csv", pattern=r"^(csv|pdf)$"),
    period: str = Query(default="monthly", pattern=r"^(daily|weekly|monthly|annual|custom)$"),
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
    property_id: Optional[str] = None,
    db: Session = Depends(get_db),
    org_id: str = Depends(get_current_org_id),
):
    from backend.app.services.subscription_service import require_feature

    require_feature(db, org_id, "finance_export")
    start, end = _date_range(start_date, end_date)
    report = _financial_data(db, org_id, start, end, property_id, period="daily" if period == "custom" else period)
    filename = f"ginata_financial_report_{start.isoformat()}_{end.isoformat()}"

    if format == "csv":
        output = io.StringIO()
        writer = csv.writer(output)
        writer.writerow(["Ginata Financial Report"])
        writer.writerow(["Period", f"{start.isoformat()} to {end.isoformat()}"])
        writer.writerow(["Currency", report["currency"]])
        writer.writerow([])
        writer.writerow(["Summary"])
        writer.writerow(["Verified revenue (KES)", f"{report['verified_revenue']:.2f}"])
        writer.writerow(["Booked revenue (KES)", f"{report['gross_booked_revenue']:.2f}"])
        writer.writerow(["Unverified payments (KES)", f"{report['unverified_payments']:.2f}"])
        writer.writerow(["Pending balance (KES)", f"{report['pending_balance']:.2f}"])
        writer.writerow(["Expenses (KES)", f"{report['total_expenses']:.2f}"])
        writer.writerow(["Net profit (KES)", f"{report['net_operating_profit']:.2f}"])
        writer.writerow(["Occupancy (%)", f"{report['occupancy_rate']:.1f}"])
        writer.writerow(["ADR (KES)", f"{report['adr']:.2f}"])
        writer.writerow([])
        writer.writerow(["Breakdown"])
        writer.writerow(["Period", "Label", "Bookings", "Nights", "Occupancy %", "ADR", "Verified Revenue", "Expenses", "Net Profit"])
        for row in report["series"]:
            writer.writerow([
                row["period_start"],
                row["label"],
                row["bookings"],
                row["nights_booked"],
                f"{row['occupancy_rate']:.1f}",
                f"{row['adr']:.2f}",
                f"{row['verified_revenue']:.2f}",
                f"{row['expenses']:.2f}",
                f"{row['net_profit']:.2f}",
            ])
        writer.writerow([])
        writer.writerow(["Per Property"])
        writer.writerow(["Property", "Bookings", "Nights", "Occupancy %", "ADR", "Verified Revenue", "Expenses", "Net Profit"])
        for row in report["per_property"]:
            writer.writerow([
                row["property_name"],
                row["bookings"],
                row["nights_booked"],
                f"{row['occupancy_rate']:.1f}",
                f"{row['adr']:.2f}",
                f"{row['verified_revenue']:.2f}",
                f"{row['expenses']:.2f}",
                f"{row['net_profit']:.2f}",
            ])
        return Response(
            content=output.getvalue(),
            media_type="text/csv",
            headers={"Content-Disposition": f"attachment; filename={filename}.csv"},
        )

    # PDF export
    from reportlab.lib import colors
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
    from reportlab.lib.units import mm
    from reportlab.platypus import KeepTogether, Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle
    from backend.app.services.document_generator import draw_pdf_footer

    buffer = io.BytesIO()
    doc = SimpleDocTemplate(
        buffer,
        pagesize=A4,
        leftMargin=18 * mm,
        rightMargin=18 * mm,
        topMargin=18 * mm,
        bottomMargin=18 * mm,
        title="Ginata Financial Report",
    )
    frame_width = doc.width - 12  # ReportLab's default frame has 6 pt padding on each side.
    period_widths = [0.23, 0.105, 0.09, 0.13, 0.15, 0.145, 0.15]
    property_widths = [0.26, 0.105, 0.09, 0.13, 0.115, 0.15, 0.15]
    styles = getSampleStyleSheet()
    property_label = ParagraphStyle("GinataProperty", parent=styles["Normal"], fontSize=8.5, leading=11)
    heading = ParagraphStyle("GinataHeading", parent=styles["Heading1"], textColor=colors.HexColor("#003329"), fontSize=22, leading=25)
    sub = ParagraphStyle("GinataSub", parent=styles["Normal"], textColor=colors.HexColor("#466557"), fontSize=9)
    story = [
        Paragraph("Financial report", heading),
        Paragraph(f"GINATA &nbsp; / &nbsp; {html.escape(start.isoformat())} to {html.escape(end.isoformat())}", sub),
        Spacer(1, 8),
    ]

    summary_data = [
        ["Metric", "Value"],
        ["Verified revenue", f"KES {report['verified_revenue']:,.2f}"],
        ["Booked revenue", f"KES {report['gross_booked_revenue']:,.2f}"],
        ["Unverified payments", f"KES {report['unverified_payments']:,.2f}"],
        ["Pending balance", f"KES {report['pending_balance']:,.2f}"],
        ["Expenses", f"KES {report['total_expenses']:,.2f}"],
        ["Projected host profit", f"KES {report['net_operating_profit']:,.2f}"],
        ["Verified revenue less expenses", f"KES {report['verified_net_profit']:,.2f}"],
        ["Occupancy", f"{report['occupancy_rate']:.1f}%"],
        ["ADR", f"KES {report['adr']:,.2f}"],
    ]
    table = Table(summary_data, colWidths=[frame_width * 0.45, frame_width * 0.55])
    table.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#003329")),
        ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
        ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#d8ded9")),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#f6f8f5")]),
        ("FONTSIZE", (0, 0), (-1, -1), 9),
        ("TOPPADDING", (0, 0), (-1, -1), 7),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
        ("ALIGN", (1, 1), (-1, -1), "RIGHT"),
    ]))
    story.extend([table, Spacer(1, 14)])

    breakdown = [["Period", "Bookings", "Nights", "Occupancy", "Revenue", "Expenses", "Net"]]
    for row in report["series"]:
        breakdown.append([
            row["label"],
            str(row["bookings"]),
            str(row["nights_booked"]),
            f"{row['occupancy_rate']:.1f}%",
            f"{row['verified_revenue']:,.0f}",
            f"{row['expenses']:,.0f}",
            f"{row['net_profit']:,.0f}",
        ])
    table = Table(breakdown, repeatRows=1, colWidths=[frame_width * width for width in period_widths])
    table.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#003329")),
        ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
        ("GRID", (0, 0), (-1, -1), 0.35, colors.HexColor("#d8ded9")),
        ("FONTSIZE", (0, 0), (-1, -1), 7.5),
        ("PADDING", (0, 0), (-1, -1), 4),
        ("ALIGN", (1, 1), (-1, -1), "RIGHT"),
    ]))
    story.append(KeepTogether([Paragraph("Period breakdown", styles["Heading2"]), table]))

    if report["per_property"]:
        story.append(Spacer(1, 12))
        prop_rows = [["Property", "Bookings", "Nights", "Occupancy", "ADR", "Revenue", "Expenses"]]
        for row in report["per_property"]:
            prop_rows.append([
                Paragraph(html.escape(row["property_name"]), property_label),
                str(row["bookings"]),
                str(row["nights_booked"]),
                f"{row['occupancy_rate']:.1f}%",
                f"{row['adr']:,.0f}",
                f"{row['verified_revenue']:,.0f}",
                f"{row['expenses']:,.0f}",
            ])
        table = Table(prop_rows, repeatRows=1, colWidths=[frame_width * width for width in property_widths])
        table.setStyle(TableStyle([
            ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#003329")),
            ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
            ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
            ("GRID", (0, 0), (-1, -1), 0.35, colors.HexColor("#d8ded9")),
            ("FONTSIZE", (0, 0), (-1, -1), 7.5),
            ("PADDING", (0, 0), (-1, -1), 4),
            ("ALIGN", (1, 1), (-1, -1), "RIGHT"),
        ]))
        story.append(KeepTogether([Paragraph("Per-property performance", styles["Heading2"]), table]))

    doc.build(story, onFirstPage=draw_pdf_footer, onLaterPages=draw_pdf_footer)
    return Response(
        content=buffer.getvalue(),
        media_type="application/pdf",
        headers={"Content-Disposition": f"attachment; filename={filename}.pdf"},
    )
