from datetime import datetime, timedelta, timezone

import pytest

from backend.app.models.models import GuestFormSubmission
from backend.tests.test_auth import auth_env, headers, signup
from backend.tests.test_platform import platform_env


@pytest.fixture
def registration(platform_env):
    client, factory, _ = platform_env
    host = headers(signup(client).json()["token"])
    prop = client.post("/api/v1/properties", headers=host, json={"name": "Acacia & Grove"}).json()
    arrival = datetime.now(timezone.utc).date() + timedelta(days=10)
    response = client.post("/api/v1/reservations", headers=host, json={
        "property_id": prop["id"], "guest_first_name": "Sample", "guest_last_name": "Guest",
        "check_in_date": str(arrival), "check_out_date": str(arrival + timedelta(days=1)),
    })
    assert response.status_code == 201
    booking_id = response.json()["id"]
    form = client.post(f"/api/v1/reservations/{booking_id}/guest-form", headers=host).json()
    return client, factory, host, booking_id, form


def test_expired_link_refreshes_and_cancelled_link_hides_guest_details(registration):
    client, factory, host, booking_id, form = registration
    original = f"/api/v1/public/forms/{form['token']}"
    page = client.get(f"{original}/fill")
    assert page.status_code == 200 and "Acacia &amp; Grove" in page.text
    assert "noindex" in page.headers["x-robots-tag"]
    assert page.headers["cache-control"] == "no-store"
    with factory.begin() as db:
        db.get(GuestFormSubmission, form["id"]).token_expires_at = datetime.now(timezone.utc).replace(tzinfo=None) - timedelta(seconds=1)
    expired = client.get(original)
    assert expired.json()["is_expired"] is True
    assert expired.json()["primary_guest_name"] == "" and expired.json()["reservation_id"] == ""
    assert expired.headers["cache-control"] == "no-store"
    assert client.get(f"{original}/fill").status_code == 410

    replacement = client.post(f"/api/v1/reservations/{booking_id}/guest-form", headers=host).json()
    assert replacement["token"] != form["token"]
    link = f"/api/v1/public/forms/{replacement['token']}"
    assert client.get(f"{link}/fill").status_code == 200
    assert client.post(f"/api/v1/reservations/{booking_id}/cancel", headers=host).status_code == 200
    revoked = client.get(link).json()
    assert revoked["is_revoked"] is True and revoked["primary_guest_name"] == ""
    assert client.get(f"{link}/fill").status_code == 410
    assert client.post(f"{link}/submit", json={"guest_name": "Sample Guest"}).status_code == 410


def test_host_review_protects_finished_form_while_pre_review_corrections_work(registration):
    client, _, host, booking_id, form = registration
    guest = f"/api/v1/public/forms/{form['token']}"
    for eta in ("16:00", "17:00"):
        submitted = client.post(f"{guest}/submit", json={"guest_name": "Sample Guest", "eta": eta, "special_requests": "Extra towels"})
        assert submitted.status_code == 200
        assert set(submitted.json()) == {"id", "form_status", "eta", "flight_number"}
        assert form["token"] not in submitted.text
        assert submitted.headers["cache-control"] == "no-store"
        assert "noindex" in submitted.headers["x-robots-tag"]
    review = client.post(f"/api/v1/guest-form-submissions/{form['id']}/review", headers=host,
                         json={"action": "complete", "review_notes": "Confirmed"})
    assert review.status_code == 200, review.text
    assert client.post(f"{guest}/submit", json={"guest_name": "Changed", "eta": "18:00"}).status_code == 409
    page = client.get(f"{guest}/fill")
    assert page.status_code == 200 and "already been reviewed" in page.text
    assert "<form" not in page.text
    submissions = client.get("/api/v1/guest-forms/submissions", headers=host).json()
    saved = next(row for row in submissions if row["id"] == form["id"])
    assert (saved["guest_name"], saved["eta"], saved["review_notes"]) == ("Sample Guest", "17:00", "Confirmed")
    assert client.get(f"/api/v1/reservations/{booking_id}", headers=host).json()["guest_info_status"] == "completed"


def test_guest_correction_replaces_only_this_stay_and_revokes_old_link(registration):
    client, factory, host, booking_id, form = registration
    path = f"/api/v1/reservations/{booking_id}"
    before = client.get(path, headers=host).json()
    correction = {"expected_guest_id": before["primary_guest_id"], "first_name": "Alex", "last_name": "Test"}
    assert client.patch(path, headers=host, json={"guest_correction": dict(correction, first_name=" ")}).status_code == 422
    result = client.patch(path, headers=host, json={"guest_correction": correction})
    assert result.status_code == 200, result.text
    after = result.json()
    assert after["primary_guest_id"] != before["primary_guest_id"]
    assert after["primary_guest"]["first_name"] == "Alex"
    assert client.get(f"/api/v1/public/forms/{form['token']}/fill").status_code == 410
    assert client.patch(path, headers=host, json={"guest_correction": correction}).status_code == 409
    replacement = client.post(path + "/guest-form", headers=host).json()
    assert replacement["guest_name"] == "Alex Test"
    assert client.post(f"/api/v1/public/forms/{replacement['token']}/submit", json={"guest_name": "Alex Test"}).status_code == 200
    correction.update(expected_guest_id=after["primary_guest_id"], first_name="Different")
    assert client.patch(path, headers=host, json={"guest_correction": correction}).status_code == 409
    assert client.get(path, headers=host).json()["primary_guest_id"] == after["primary_guest_id"]
