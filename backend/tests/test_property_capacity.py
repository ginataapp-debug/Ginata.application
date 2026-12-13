from datetime import date, timedelta

import pytest

from backend.app.models.models import PropertyUnit
from backend.tests.test_auth import auth_env, headers, signup
from backend.tests.test_platform import platform_env


@pytest.fixture
def property_owner(platform_env):
    client, factory, _ = platform_env
    return client, factory, headers(signup(client).json()["token"])


def property_request(client, host, **fields):
    response = client.post("/api/v1/properties", headers=host, json={"name": "Studio", **fields})
    assert response.status_code == 201, response.text
    return response.json()


def book(client, host, prop, party, arrival, unit_id=None, **extra):
    data = {
        "property_id": prop["id"], "guest_first_name": "Test", "guest_last_name": "Guest",
        "number_of_guests": party, "check_in_date": arrival.isoformat(),
        "check_out_date": (arrival + timedelta(days=1)).isoformat(), **extra,
    }
    if unit_id is not None:
        data["unit_id"] = unit_id
    return client.post("/api/v1/reservations", headers=host, json=data)


@pytest.mark.parametrize("select_unit", [True, False], ids=["selected-unit", "property-only"])
def test_generated_unit_and_booking_follow_the_property_limit(property_owner, select_unit):
    client, _, host = property_owner
    prop = property_request(client, host, max_guests=2, bedrooms=0, bathrooms=1)
    unit = prop["units"][0]
    assert (unit["is_generated"], unit["max_guests"], unit["bedrooms"], unit["bathrooms"]) == (True, 2, 0, 1)
    unit_id = unit["id"] if select_unit else None
    arrival = date.today() + timedelta(days=30)
    failed = book(client, host, prop, 3, arrival, unit_id)
    assert failed.status_code == 400 and "capacity" in failed.json()["detail"].lower()
    first = book(client, host, prop, 2, arrival, unit_id)
    assert first.status_code == 201, first.text
    booking_url = f"/api/v1/reservations/{first.json()['id']}"
    assert client.patch(booking_url, headers=host, json={"number_of_guests": 3}).status_code == 400

    edited = client.patch(f"/api/v1/properties/{prop['id']}", headers=host, json={
        "max_guests": 6, "bathrooms": 0,
    })
    assert edited.status_code == 200, edited.text
    saved = edited.json()["units"][0]
    assert (saved["id"], saved["max_guests"], saved["bedrooms"], saved["bathrooms"]) == (unit["id"], 6, 0, 0)
    updated = client.patch(booking_url, headers=host, json={"number_of_guests": 5})
    assert updated.status_code == 200 and updated.json()["number_of_guests"] == 5
    assert client.patch(booking_url, headers=host, json={"number_of_guests": 7}).status_code == 400

    next_arrival = arrival + timedelta(days=1)
    assert book(client, host, prop, 7, next_arrival, unit_id).status_code == 400
    assert book(client, host, prop, 5, next_arrival, unit_id).status_code == 201

    blocked_day = next_arrival + timedelta(days=1)
    block = client.post(f"/api/v1/properties/{prop['id']}/blocks", headers=host, json={
        "start_date": blocked_day.isoformat(), "end_date": (blocked_day + timedelta(days=1)).isoformat(),
    })
    assert block.status_code == 201, block.text
    assert book(client, host, prop, 5, blocked_day, unit_id, override_conflict=True,
                conflict_override_reason="Still blocked").status_code == 409


def test_generated_unit_defaults_apply_when_details_are_omitted_or_cleared(property_owner):
    client, _, host = property_owner
    prop = property_request(client, host)
    unit = prop["units"][0]
    assert (unit["max_guests"], unit["bedrooms"], unit["bathrooms"]) == (4, 2, 2)
    arrival = date.today() + timedelta(days=30)
    assert book(client, host, prop, 5, arrival).status_code == 400
    assert book(client, host, prop, 5, arrival, unit["id"]).status_code == 400
    url = f"/api/v1/properties/{prop['id']}"
    assert client.patch(url, headers=host, json={"max_guests": 8, "bedrooms": 0}).status_code == 200
    result = client.patch(url, headers=host, json={"max_guests": None, "bedrooms": None})
    kept = result.json()["units"][0]
    assert (kept["max_guests"], kept["bedrooms"], kept["bathrooms"]) == (4, 2, 2)


def test_custom_units_keep_their_own_limits_when_property_details_change(property_owner):
    client, _, host = property_owner
    prop = property_request(client, host, max_guests=4, units=[
        {"name": "Main Residence", "max_guests": 2, "bedrooms": 0, "bathrooms": 1},
        {"name": "Lodge", "max_guests": 6, "bedrooms": 3, "bathrooms": 2},
    ])
    edited = client.patch(f"/api/v1/properties/{prop['id']}", headers=host, json={"max_guests": 3, "bedrooms": 4})
    assert edited.status_code == 200
    units = {unit["name"]: unit for unit in edited.json()["units"]}
    assert all(not unit["is_generated"] for unit in units.values())
    assert (units["Main Residence"]["max_guests"], units["Main Residence"]["bedrooms"]) == (2, 0)
    assert units["Lodge"]["max_guests"] == 6
    arrival = date.today() + timedelta(days=30)
    assert book(client, host, prop, 4, arrival).status_code == 400
    assert book(client, host, prop, 3, arrival, units["Main Residence"]["id"]).status_code == 400
    allowed = book(client, host, prop, 5, arrival, units["Lodge"]["id"])
    assert allowed.status_code == 201
    move = client.patch(f"/api/v1/reservations/{allowed.json()['id']}", headers=host,
                        json={"unit_id": units["Main Residence"]["id"]})
    assert move.status_code == 400


def test_legacy_unit_without_provenance_keeps_its_recorded_capacity(property_owner):
    client, factory, host = property_owner
    prop = property_request(client, host, max_guests=4)
    unit_id = prop["units"][0]["id"]
    with factory.begin() as db:
        db.get(PropertyUnit, unit_id).is_generated = False
    edited = client.patch(f"/api/v1/properties/{prop['id']}", headers=host, json={"max_guests": 6})
    unit = edited.json()["units"][0]
    assert (unit["name"], unit["max_guests"], unit["is_generated"]) == ("Main Residence", 4, False)
    assert book(client, host, prop, 5, date.today() + timedelta(days=30), unit_id).status_code == 400
