"""Run locally with Python Playwright, Chromium and Node 22+. No external calls."""
import json
import os
import subprocess
from pathlib import Path
from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parents[2]
site = root / "ginata property website"
url = "http://localhost/stay/" + "a"*36 + "/" + "b"*64
listing = dict(name="Garden Villa", location="Kilimani, Nairobi", host_name="Garden Estates",
               photos=["/stay-media/villa.webp", "/stay-media/interior.webp"],
               description="Wake up to a quiet garden, share breakfast on the terrace and spend the afternoon by the pool.",
               amenities=["Wi-Fi", "Free parking", "Pool", "Kitchen"], house_rules="Quiet after 10 pm.",
               cancellation_policy="Contact your host.", bedrooms=2, bathrooms=1, max_guests=4,
               today="2027-01-01", currency="KES", nightly_rate="8500.00", cleaning_fee="1500.00")
html = subprocess.check_output(["node", "--input-type=module", "-e", """
import worker from './listing-edge.mjs';
import { readFileSync } from 'node:fs';
const env={DIRECT_BOOKING:'true',ASSETS:{fetch:async url=>new Response(readFileSync('../../ginata property website'+url.pathname))}};
globalThis.fetch=async()=>Response.json(JSON.parse(process.argv[2]));
const response=await worker.fetch(new Request(process.argv[1]),env,{});
console.log(await response.text());
""", url, json.dumps(listing)], cwd=Path(__file__).parent, text=True)

def run(browser, width, outcome="pending"):
    searched=url+"?from=storefront&check_in=2027-01-12&check_out=2027-01-15&guests=3"
    if width==320:
        searched=searched.replace("from=storefront&","")
    page = browser.new_page(viewport={"width":width,"height":864})
    errors, attempts = [], []
    page.on("pageerror",lambda err: errors.append(str(err)))
    def route(r):
        req=r.request
        if req.url in (url, searched):
            return r.fulfill(content_type="text/html; charset=utf-8",body=html)
        if req.url.startswith(("http://localhost/assets/","http://localhost/stay-media/")):
            return r.fulfill(path=site/"assets"/req.url.split("/")[-1])
        if req.url==url+"/quote":
            if req.post_data_json["guests"]==3:
                return r.fulfill(status=409,body="")
            return r.fulfill(json=dict(quote_id="sample",nights=3,room_total="25500.00",
                    cleaning_fee="1500.00",tax="0.00",total="27000.00",currency="KES"))
        if req.url==url+"/requests":
            attempts.append(req.post_data_json)
            if len(attempts)==1:
                return r.abort()
            return r.fulfill(status=201,json={"reference":"GR-123456","status":outcome})
        r.abort()
    page.route("**/*",route)
    page.set_default_timeout(4500)
    page.goto(searched)
    page.evaluate("document.fonts.ready")
    assert page.locator("#cover").evaluate("e=>e.naturalWidth>0")
    # Keep controls readable at the narrow date-pair and desktop breakpoints.
    assert page.locator("#dates button").evaluate_all(
        "buttons=>buttons.length > 0 && buttons.every(b=>b.getBoundingClientRect().height>=44)"
    )
    if width <= 390:
        assert page.locator("h1").evaluate("e=>parseFloat(getComputedStyle(e).fontSize)<=30")
        assert page.locator("#dates").bounding_box()["y"] < page.locator(".about").bounding_box()["y"]
    page.click("#next")
    assert page.inner_text("#position")=="2 / 2"
    page.click("#prev")
    assert page.input_value("#arrival")=="2027-01-12"
    assert page.input_value("#departure")=="2027-01-15"
    assert page.input_value("#guests")=="3"
    assert page.get_attribute("#departure","min")=="2027-01-13"
    assert page.get_attribute("#departure","max")=="2028-01-12"
    page.fill("#arrival","2027-01-15")
    assert page.input_value("#departure")==""
    page.fill("#arrival","2027-01-12")
    page.fill("#departure","2027-01-15")
    assert not page.is_visible("#contact")
    page.get_by_role("button",name="Add one guest").click()
    assert page.input_value("#guests")=="4"
    assert page.get_by_role("button",name="Add one guest").is_disabled()
    page.get_by_role("button",name="Remove one guest").click()
    page.get_by_role("button",name="Stay for 2 nights").click()
    assert page.input_value("#departure")=="2027-01-14"
    page.get_by_role("button",name="Stay for 3 nights").click()
    assert page.input_value("#departure")=="2027-01-15"
    assert page.locator(".stay-length").inner_text()=="3 nights · 3 guests"
    page.click("#check")
    page.get_by_text("availability changed",exact=False).wait_for()
    page.fill("#guests","2")
    page.click("#check")
    page.locator("#contact").wait_for()
    assert "27,000" in page.inner_text("#summary")
    assert not page.is_visible("#check")
    assert page.evaluate("document.documentElement.scrollWidth<=innerWidth")
    if os.getenv("CAPTURES"):
        page.screenshot(path=Path(os.environ["CAPTURES"])/f"stay-{width}.png",full_page=True)
    page.fill("#guests","1")
    assert not page.is_visible("#contact")
    page.click("#check")
    page.fill("#guest","Test Guest")
    page.fill("#email","test@example.com")
    page.fill("#phone","+254700000000")
    page.click("#submitRequest")
    page.get_by_text("Retry same request").click()
    page.get_by_text("GR-123456",exact=False).wait_for()
    assert page.url==searched and attempts[0]==attempts[1] and attempts[0]["idempotency_key"]
    expected={"pending":"Waiting for host approval","expired":"expired without approval",
              "accepted":"host accepted","declined":"host declined"}
    assert expected[outcome] in page.inner_text("#feedback")
    assert not errors, errors
    page.close()
    print(width,"passed")

if __name__=="__main__":
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=os.getenv("CHROMIUM") or None)
        for width in (320, 374, 375, 390, 768, 820, 821, 1280):
            run(browser,width)
        for outcome in ("expired","declined","accepted"):
            run(browser,390,outcome)
        browser.close()
