import csv
import io
from datetime import date, datetime, timedelta

from pypdf import PdfReader

from backend.app.api.v1 import payments
from backend.tests.test_auth import auth_env, headers, signup
from backend.tests.test_platform import platform_env


def test_reports_separate_booked_stays_from_drafts_and_cash_from_projections(platform_env):
    client, _, _ = platform_env
    client.app.include_router(payments.router, prefix="/api/v1")
    host = headers(signup(client).json()["token"])
    prop = client.post("/api/v1/properties", headers=host, json={"name": "Acacia"}).json()
    start = date.today()
    end = start + timedelta(days=4)

    def book(arrival, status):
        result = client.post("/api/v1/reservations", headers=host, json={
            "property_id": prop["id"], "guest_first_name": "Sample", "guest_last_name": "Guest",
            "check_in_date": str(arrival), "check_out_date": str(arrival + timedelta(days=1)),
            "nightly_rate": "14000", "cleaning_fee": "1000", "reservation_status": status,
        })
        assert result.status_code == 201
        return result.json()["id"]

    booking_id = book(start, "confirmed")
    book(start + timedelta(days=2), "draft")
    payment = client.post("/api/v1/payments", headers=host, json={
        "reservation_id": booking_id, "amount": "5000", "payment_method": "cash", "is_verified": True,
        "payment_date": datetime.combine(start, datetime.min.time()).isoformat(),
    })
    assert payment.status_code == 201
    assert client.post("/api/v1/finances/expenses", headers=host, json={
        "property_id": prop["id"], "title": "Supplies", "category": "Maintenance",
        "amount": "300.25", "expense_date": str(start),
    }).status_code == 201
    params = {"property_id": prop["id"], "start_date": str(start), "end_date": str(end)}
    summary = client.get("/api/v1/finances/summary", headers=host, params=params).json()
    assert (summary["bookings"], summary["nights_booked"], summary["occupancy_rate"]) == (1, 1, 20.0)
    assert summary["gross_booked_revenue"] == 15000
    assert summary["verified_revenue"] == 5000
    assert summary["pending_balance"] == 10000
    assert summary["verified_net_profit"] == 4699.75
    assert summary["net_operating_profit"] == 14699.75

    export = "/api/v1/finances/reports/export"
    csv_response = client.get(export, headers=host, params={**params, "format": "csv"})
    assert csv_response.status_code == 200
    rows = list(csv.reader(io.StringIO(csv_response.text)))
    assert ["Verified net profit (KES)", "4699.75"] in rows
    assert ["Projected net host profit (KES)", "14699.75"] in rows
    pdf = client.get(export, headers=host, params={**params, "format": "pdf"})
    assert pdf.status_code == 200
    pdf_text = " ".join(PdfReader(io.BytesIO(pdf.content)).pages[0].extract_text().split())
    assert "Verified net profit KES 4,699.75" in pdf_text
    assert "Projected net host profit KES 14,699.75" in pdf_text
