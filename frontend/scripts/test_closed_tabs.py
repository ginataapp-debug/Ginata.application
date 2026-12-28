"""Inject a browser push in Chromium with all Ginata tabs closed. No network gateway or account required."""
import json
import os
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread
from functools import partial
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright

def check(origin):
    with sync_playwright() as pw:
        context = pw.chromium.launch_persistent_context("", headless=True, channel=os.getenv("GINATA_CHROME"))
        context.grant_permissions(["notifications"], origin=origin)
        monitor = context.new_page()
        cdp = context.new_cdp_session(monitor)
        regs = {}
        def record(e):
            for r in e["registrations"]:
                regs[r["scopeURL"]] = r["registrationId"]
        cdp.on("ServiceWorker.workerRegistrationUpdated", record)
        cdp.send("ServiceWorker.enable")
        page = context.new_page()
        page.goto(origin+"/app/", wait_until="domcontentloaded",timeout=60000)
        assert page.evaluate("typeof ginataAlerts") == "function"
        state = json.loads(page.evaluate("ginataAlerts('status','')"))["state"]
        assert state in ("blocked","off"), state
        print("Browser notification state",state)
        scope = origin+"/app/alerts/"
        page.evaluate("""async scope => {
            const r = await navigator.serviceWorker.register('/app/ginata-push.js',{scope});
            const w = r.installing || r.waiting || r.active;
            if(w.state!=='activated') await new Promise(resolve=>w.onstatechange=()=>{
                if(w.state==='activated') resolve();
            });
        }""", scope)
        page.close()
        assert all(not p.url.startswith(origin) for p in context.pages)
        for _ in range(30):
            if scope in regs: break
            monitor.wait_for_timeout(100)
        assert scope in regs, regs
        worker = next(w for w in context.service_workers if w.url==origin+'/app/ginata-push.js')
        worker.evaluate("""() => {
            const show = self.registration.showNotification.bind(self.registration);
            self.registration.showNotification = async (title,opts)=>{
                self.posted={title,...opts, accepted:null};
                try { await show(title,opts); self.posted.accepted=true; }
                catch { self.posted.accepted=false; }
            };
        }""")
        for data, expected in [({"inbox":True,"guest":"private details"}, "new workspace update"),
                               ({"test":True}, "working on this device")]:
            cdp.send("ServiceWorker.deliverPushMessage",dict(origin=origin,registrationId=regs[scope],data=json.dumps(data)))
            for _ in range(60):
                notice=worker.evaluate("self.posted")
                if notice and expected in notice["body"] and notice["accepted"] is not None: break
                monitor.wait_for_timeout(100)
            assert notice and notice["title"]=="Ginata" and expected in notice["body"], notice
            if state == "off":
                assert notice["accepted"] is True
            assert "private details" not in str(notice)
            assert notice["icon"].startswith(origin+"/app/")
            print("Closed tabs. Handler called showNotification", expected, "OS API accepted",notice["accepted"])
        context.close()

if __name__ == "__main__":
    if os.getenv("GINATA_TEST_ORIGIN"):
        check(os.environ["GINATA_TEST_ORIGIN"])
    else:
        with TemporaryDirectory() as d:
            root = Path(d)/"app"
            root.mkdir()
            (root/"index.html").write_text('<script src="ginata-alerts.js"></script>')
            for script in ("ginata-alerts.js","ginata-push.js"):
                (root/script).write_bytes((Path(__file__).resolve().parents[1]/"web"/script).read_bytes())
            icon = root / "assets/assets/images/brand_mark.png"
            icon.parent.mkdir(parents=True)
            icon.write_bytes((Path(__file__).resolve().parents[1] / "assets/images/brand_mark.png").read_bytes())
            with ThreadingHTTPServer(("127.0.0.1",0),partial(SimpleHTTPRequestHandler,directory=d)) as server:
                Thread(target=server.serve_forever,daemon=True).start()
                try:
                    check("http://127.0.0.1:"+str(server.server_port))
                finally:
                    server.shutdown()
