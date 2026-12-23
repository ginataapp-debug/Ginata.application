"""Run from the repository root with pytest and Playwright Chromium. Uses only a local SQLite app."""
import os
import hashlib
import base64
import mimetypes
from pathlib import Path
from urllib.parse import urlsplit

os.environ["DATABASE_URL"] = "sqlite:///:memory:"
from playwright.sync_api import sync_playwright
from backend.app.api.v1 import admin, account
from backend.tests.test_auth import otp
from backend.app.models.models import HostUser, Organization, SubscriptionPayment
from backend.tests.test_auth import auth_env, PASSWORD, signup
from backend.tests.test_platform import platform_env


ROOT = Path(__file__).resolve().parents[2]
SITE = ROOT / "ginata property website"
LIVE = ROOT / "admin-app" / "live"


def test_console(platform_env, tmp_path, monkeypatch):
    client, factory, smtp = platform_env
    google_id = "11111111-1111-4111-8111-111111111111"
    monkeypatch.setattr(account.settings, "SUPABASE_URL", "https://nwzivgrkvqynhfivvrlq.supabase.co")
    monkeypatch.setattr(account.settings, "AUTH_REDIRECT_URLS", ["https://ginata.co.ke/app/"])
    google = {}
    def verify(req):
        assert req.admin_console and req.code == "fixture-return"
        digest = hashlib.sha256(req.code_verifier.encode()).digest()
        assert base64.urlsafe_b64encode(digest).decode().rstrip("=") == google["challenge"]
        return {"id":google_id, "email":"demo-admin@example.com"}
    monkeypatch.setattr(account,"google_user",verify)
    from importlib.util import find_spec
    support = find_spec("backend.app.api.v1.owner_controls") is not None
    if os.getenv("GINATA_REQUIRE_SUPPORT"):
        assert support, "Run from the account support backend checkout with its root on PYTHONPATH"
    if support:
        from backend.app.api.v1 import owner_controls as control
        client.app.include_router(control.router, prefix="/api/v1")
        monkeypatch.setattr(control,"send_email",lambda *a,**kw:True)
        client.app.include_router(admin.router, prefix="/api/v1")
    user = signup(client, email="demo-admin@example.com").json()
    other = signup(client, email="other@example.com").json()
    org_id = other["organization_id"]
    with factory.begin() as db:
        operator = db.get(HostUser, user["host"]["id"])
        operator.is_super_admin, operator.admin_role = True, "super_admin"
        operator.full_name = "Example Admin"
        operator.supabase_user_id = google_id
        operator.is_verified = True
        db.get(HostUser, other["host"]["id"]).is_verified=True
        db.get(Organization, org_id).name = "Garden Lodge"
        db.add(SubscriptionPayment(organization_id=org_id, plan="premium", billing_period="monthly",
            amount=900, phone_number="+254700000000", status="pending", provider="mpesa_manual",
            submitted_receipt_reference="DEMO123456"))

    errors, hits = [], []
    def handle(route):
        req = route.request
        url = urlsplit(req.url)
        if url.hostname == "nwzivgrkvqynhfivvrlq.supabase.co":
            from urllib.parse import parse_qs
            google["challenge"]=parse_qs(url.query)["code_challenge"][0]
            route.fulfill(content_type="text/html", body="<script>location.replace('https://ginata.co.ke/app/?code=fixture-return')</script>")
            return
        if url.hostname == "ginata.co.ke":
            if os.environ.get("GINATA_PUBLIC_ASSETS") == "1":
                assert req.method == "GET"
                route.continue_()
                return
            path = url.path.removeprefix("/admin/") if url.path.startswith("/admin/") else None
            src = LIVE / (path or "index.html") if path is not None else SITE / url.path.lstrip("/")
            if url.path=="/app/":
                src=ROOT/"frontend"/"web"/"index.html"
            if url.path=="/admin/google/":
                src=LIVE/"index.html"
            if not src.is_file() or not src.resolve().is_relative_to(ROOT):
                route.fulfill(status=404)
                return
            route.fulfill(path=src, content_type=mimetypes.guess_type(str(src))[0] or "application/octet-stream")
            return
        if url.hostname != "ginata-backend.onrender.com":
            errors.append("external request " + str(url.hostname))
            route.abort()
            return
        cors = {"access-control-allow-origin": "https://ginata.co.ke",
                "access-control-allow-methods": "GET, POST, PUT, OPTIONS",
                "access-control-allow-headers": "authorization, content-type, x-admin-purpose, x-admin-code"}
        if req.method == "OPTIONS":
            route.fulfill(status=204, headers=cors)
            return
        headers = {k:v for k,v in req.headers.items() if k in ("authorization", "content-type", "x-admin-purpose", "x-admin-code")}
        result = client.request(req.method, url.path + "?" + url.query, headers=headers, content=req.post_data_buffer)
        hits.append((req.method, url.path, result.status_code))
        route.fulfill(status=result.status_code, body=result.content, headers={
            **cors, "content-type": result.headers.get("content-type", "application/json")})

    with sync_playwright() as pw:
        b = pw.chromium.launch(channel=os.getenv("GINATA_CHROME") or None)
        p = b.new_page(viewport={"width":390,"height":844}, reduced_motion="reduce",service_workers="block")
        p.set_default_timeout(8500)
        p.route("**/*",handle)
        p.on("pageerror",lambda error:errors.append(str(error)))
        def shot(name):
            if os.environ.get("GINATA_REVIEW"):
                p.screenshot(path=Path(os.environ["GINATA_REVIEW"])/("console-"+name+".png"))
        def login(email):
            p.fill('[name=email]',email)
            p.fill('[name=password]',PASSWORD)
            p.click('#login .primary')
        def section(name):
            p.evaluate("name=>goTo(name)",name)
            p.wait_for_selector('#sync:has-text("Updated")')
        def click(cmd,parent=""):
            p.locator(parent+' [data-cmd="'+cmd+'"]').first.click()
        def apply():
            p.fill("textarea","Checked in the isolated test")
            p.check("[name=confirmed]")
            p.click("#edit button[type=submit]")
            p.wait_for_selector("dialog",state="hidden")

        p.goto("https://ginata.co.ke/admin/")
        shot("login")
        p.click("#login .lookButton")
        p.click("dialog .close")
        assert not p.locator("dialog").is_visible()
        login("other@example.com")
        p.wait_for_selector('#login .error:not(:empty)')
        assert not p.locator("aside").count()
        assert not any(x[1].endswith("/dashboard") for x in hits)
        assert not p.locator('#login a').count()
        p.click('#reset')
        p.fill('[name=email]',"demo-admin@example.com")
        p.click('#recover .primary')
        p.wait_for_selector('[name=code]')
        p.fill('[name=code]', otp(smtp))
        p.fill('[name=new_password]',PASSWORD+"new")
        p.fill('[name=confirm]',PASSWORD+"different")
        p.click('#recover .primary')
        p.wait_for_selector('#recover .error:not(:empty)')
        p.fill('[name=confirm]',PASSWORD+"new")
        p.click('#recover .primary')
        p.wait_for_selector('#login')
        import secrets, time
        from backend.app.api.admin_access import TOTP, SHA1
        key = secrets.token_bytes(20)
        monkeypatch.setattr(account.settings, "GINATA_SUPER_ADMIN_EMAIL", "demo-admin@example.com")
        monkeypatch.setenv("GINATA_ADMIN_TOTP_SECRET", base64.b32encode(key).decode())
        p.fill('[name=password]',PASSWORD+"new")
        p.click('#login .primary')
        p.wait_for_selector("#factor")
        assert not p.locator('aside').count()
        p.fill('#factor [name=code]', TOTP(key, 6, SHA1(), 30).generate(int(time.time())).decode())
        p.click('#factor .primary')
        p.wait_for_selector(".stats")
        monkeypatch.delenv("GINATA_ADMIN_TOTP_SECRET")
        p.evaluate("signOut()")
        p.click('#google')
        p.wait_for_selector(".stats")
        assert p.evaluate("!localStorage.length && !sessionStorage.length")
        # Model the Android WebView and external browser as two separate contexts.
        # Neither real Google credentials nor real admin writes leave the fixture.
        p.evaluate("signOut()")
        p.evaluate("""() => {
          window.ginataAndroid=true;
          navigation.addEventListener('navigate',e=>{
            if(e.destination.url.startsWith('https://ginata.co.ke/admin/google/#')){
              e.preventDefault();
              window.externalSignIn=e.destination.url;
            }
          });
        }""")
        p.click('#google')
        from urllib.parse import parse_qs
        external = b.new_page(service_workers="block")
        external.route("**/*",handle)
        external.goto(p.evaluate("window.externalSignIn"))
        intent = external.locator("#returnApp").get_attribute("href",timeout=15000)
        assert intent.startswith("intent://signin?") and "package=ke.co.ginata.admin;" in intent
        for width in (320, 360, 390, 768, 1366):
            external.set_viewport_size({"width":width,"height":720})
            assert external.evaluate("document.documentElement.scrollWidth <= innerWidth")
            assert external.locator('#returnApp').evaluate('''button => {
              const rect = button.getBoundingClientRect();
              return rect.height >= 48 && rect.width > 190 &&
                rect.top >= document.querySelector('.app-return p').getBoundingClientRect().bottom &&
                getComputedStyle(button).color === 'rgb(255, 255, 255)';
            }''')
        values = parse_qs(urlsplit(intent).query)
        assert "code_verifier" not in intent
        external.close()
        p.evaluate("finishAndroidLogin('wrong-state','fixture-return')")
        assert p.locator('#login').is_visible()
        p.evaluate("a=>finishAndroidLogin(a[0],a[1])",[values['state'][0],values['code'][0]])
        p.wait_for_selector(".stats")
        assert p.evaluate("nativeAttempt===null && !sessionStorage.length")
        p.mouse.move(0,0)
        shot("mobile")
        for look in ("sage","boutique","noir","highlands"):
            p.click("header .lookButton")
            if look=="sage":
                shot("selector")
            p.click(f'.looks [data-id="{look}"]')
            assert p.evaluate("document.documentElement.dataset.look")==look
            assert p.evaluate("localStorage.getItem('ginata.admin.appearance')")==look
            p.mouse.move(0,0)
            shot(look)
            for name in p.evaluate("sections"):
                section(name)
                assert p.evaluate("document.documentElement.scrollWidth <= innerWidth"),(name,look)
                if name=="Hosts" and look=="noir":
                    shot("hosts-noir")
            section("Overview")
        p.click('.shortcut[data-id="Payments|failed"]')
        p.wait_for_selector('#sync:has-text("Updated")')
        assert p.input_value('#filter') == 'failed'
        section('Overview')
        p.click('.shortcut[data-id="Users"]')
        p.wait_for_selector('#sync:has-text("Updated")')
        assert p.evaluate("page") == "Users"
        for width in [320,360,390,412,600,700,701,820,960,1080,1081,1280,1440]:
            p.set_viewport_size(dict(width=width,height=844))
            for name in p.evaluate("sections"):
                section(name)
                assert p.evaluate("document.documentElement.scrollWidth <= innerWidth"),(width,name)
                if width==1280 and name=="Overview":shot('desktop')
            section('Hosts')
            p.locator('tbody tr',has_text='Garden Lodge').locator('button').first.click()
            p.wait_for_selector('dialog [data-id=grant_access]')
            assert p.evaluate("document.querySelector('dialog').scrollWidth <= document.querySelector('dialog').clientWidth")
            p.keyboard.press('Escape')
        p.set_viewport_size(dict(width=390,height=844))
        section('Hosts')
        p.fill('#query','Garden')
        p.wait_for_selector("tbody tr:only-child")
        click('host','main')
        p.wait_for_selector('dialog [data-id=grant_access]')
        shot('detail')
        p.click('dialog [data-id=grant_access]')
        p.select_option('[name=plan]','premium')
        apply()
        p.wait_for_selector('tbody tr:has-text("Premium")')
        click('host','main')
        p.click('dialog [data-id=suspend]')
        apply()
        p.wait_for_selector('tbody tr:has-text("Suspended")')
        click('host','main')
        p.click('dialog [data-id=reactivate]')
        apply()
        p.wait_for_selector('tbody tr:has-text("Active")')
        section('Payments')
        click('payment','main')
        p.select_option('[name=decision]','needs_info')
        apply()
        if support:
            section('Users')
            p.locator('tr:has-text("Garden Lodge") [data-cmd=support]').click()
            p.select_option('#accessPurpose','owner_request')
            p.click('#allowAccess')
            p.wait_for_selector('dialog [data-cmd=revoke]')
            shot('support')
            p.click('dialog [data-cmd=revoke]')
            p.select_option('[name=reason]', 'lost_device')
            p.check('[name=confirmed]')
            p.click('#edit button[type=submit]')
            p.wait_for_selector('dialog', state='hidden')
            from backend.app.models.models import AuditLog
            with factory() as db:
                event = db.query(AuditLog).filter_by(action='sessions_revoked').one()
                assert event.entity_id == other['host']['id']
        section('Reports')
        with p.expect_download() as download:
            click("csv","main")
            p.select_option('#accessPurpose','billing_review')
            p.click('#allowAccess')
        assert b"Ginata Subscription Revenue" in download.value.path().read_bytes()
        section("Audit")
        assert p.locator('tbody tr').count()>0
        with factory.begin() as db:
            db.get(HostUser, user["host"]["id"]).is_super_admin=False
        p.evaluate("check()")
        p.wait_for_selector("#login")
        assert not p.locator('aside').count()
        assert not errors,errors
        b.close()
