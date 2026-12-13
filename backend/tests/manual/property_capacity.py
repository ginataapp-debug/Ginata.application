"""Run explicitly with pytest. Both cases should pass once capacity is fixed."""

from datetime import date, timedelta

import pytest

from backend.tests.test_auth import auth_env, headers, signup
from backend.tests.test_platform import platform_env


@pytest.mark.parametrize(
    "edited_limit,party,expected",
    [(None, 3, 400), (6, 5, 201)],
    ids=["reject-three-in-two-person-studio", "allow-five-after-increase-to-six"],
)
def test_generated_unit_capacity(platform_env, edited_limit, party, expected):
    client, _, _ = platform_env
    host = headers(signup(client).json()["token"])
    created = client.post(
        "/api/v1/properties", headers=host,
        json={"name": "Studio", "max_guests": 2, "bedrooms": 0, "bathrooms": 1},
    )
    assert created.status_code == 201, created.text
    prop = created.json()
    if edited_limit is not None:
        edited = client.patch(
            f"/api/v1/properties/{prop['id']}", headers=host,
            json={"max_guests": edited_limit},
        )
        assert edited.status_code == 200, edited.text
        prop = edited.json()

    # The booking dialog automatically selects the first unit.
    unit = prop["units"][0]
    arrival = date.today() + timedelta(days=30)
    result = client.post(
        "/api/v1/reservations", headers=host,
        json={
            "property_id": prop["id"], "unit_id": unit["id"],
            "guest_first_name": "Test", "guest_last_name": "Guest",
            "number_of_guests": party, "check_in_date": arrival.isoformat(),
            "check_out_date": (arrival + timedelta(days=1)).isoformat(),
        },
    )
    assert result.status_code == expected, (
        f"property={prop['max_guests']}, unit={unit['max_guests']}, "
        f"party={party}, expected HTTP {expected}, got {result.status_code}"
    )
    if expected == 400:
        assert "capacity" in result.json()["detail"].lower()
