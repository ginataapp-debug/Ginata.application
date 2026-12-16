"""Exercise the actual logo, branding and PDF endpoints without external services."""
from io import BytesIO

from PIL import Image
from pypdf import PdfReader
from sqlalchemy import select

from backend.app.api.v1 import organization, templates
from backend.app.core.config import settings
from backend.app.models.models import Subscription
from backend.tests.test_auth import auth_env, headers, signup


def test_premium_workspace_logo_on_invoices_and_receipts(auth_env, monkeypatch, tmp_path):
    client, factory, _ = auth_env
    for module in (organization, templates):
        client.app.include_router(module.router, prefix="/api/v1")
    monkeypatch.setattr(settings, "SUPABASE_URL", "")
    monkeypatch.setattr(settings, "SUPABASE_SERVICE_ROLE_KEY", "")
    monkeypatch.setattr(settings, "UPLOADS_DIR", tmp_path / "uploads")
    auth = headers(signup(client).json()["token"])
    with factory.begin() as db:
        subscription = db.scalars(select(Subscription)).one()
        subscription.plan = "premium"
        subscription.status = "active"

    org = "/api/v1/organization"
    state = client.get(f"{org}/branding", headers=auth).json()
    assert state["plan"] == "premium"
    assert state["entitlements"]["logo_upload"] is True

    def preview(kind, style):
        response = client.post(
            "/api/v1/templates/preview", params={"kind": kind},
            headers=auth, json={"layout_style": style},
        )
        assert response.status_code == 200
        page = PdfReader(BytesIO(response.content)).pages[0]
        return [item.image.convert("RGB") for item in page.images]

    previous = None
    for size, color in [((80, 24), "green"), ((31, 53), "purple")]:
        logo = Image.new("RGB", size, color)
        buffer = BytesIO()
        logo.save(buffer, format="PNG")
        result = client.post(
            f"{org}/logo", headers=auth,
            files={"file": ("business.png", buffer.getvalue(), "image/png")},
        )
        assert result.status_code == 201
        logo_url = result.json()["logo_url"]
        assert logo_url and logo_url != previous
        previous = logo_url
        assert client.get(org, headers=auth).json()["logo_url"] == logo_url
        for style in ("minimalist_luxury", "classic_monograph", "modern_corporate"):
            for kind in ("invoice", "receipt"):
                assert logo in preview(kind, style)

    assert client.delete(f"{org}/logo", headers=auth).is_success
    assert client.get(org, headers=auth).json()["logo_url"] is None
    for kind in ("invoice", "receipt"):
        assert logo not in preview(kind, "minimalist_luxury")
