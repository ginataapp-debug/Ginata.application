"""Read-only public checks. No Google, Brevo or Sentry credentials required."""
import json
import re
from hashlib import sha256
from urllib.request import Request, urlopen
from xml.etree import ElementTree
import argparse

SITE = "https://ginata.co.ke"
ASSET = "https://github.com/ginataapp-debug/Ginata.application/releases/download/android-v1.0.0-build.27/Ginata-android-universal.apk"
DIGEST = "960cb6f87fc6b27727c9ff49515f4da41e2980231e5033a3b3fdc7d5cbf29492"


def get(path):
    with urlopen(Request(SITE + path, headers={"User-Agent": "GinataReleaseCheck/1"}), timeout=25) as r:
        if r.status != 200 or not r.geturl().startswith(SITE + "/"):
            raise RuntimeError("Unexpected response for " + path)
        return r.read(8_000_000).decode()


def check(ok, label):
    if not ok:
        raise RuntimeError(label)
    print("PASS", label)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--apk", action="store_true", help="Also download and hash build 27 in memory")
    args = parser.parse_args()
    urls = {n.text for n in ElementTree.fromstring(get("/sitemap.xml")).findall(".//{*}loc")}
    check(urls == {SITE + p for p in ["/", "/download", "/privacy", "/account-deletion"]},
          "Sitemap contains only the four public pages")
    check(SITE + "/sitemap.xml" in get("/robots.txt"), "Sitemap advertised")
    for path in ["/", "/download", "/privacy", "/account-deletion", "/app/", "/admin/"]:
        html = get(path)
        check("<html" in html.lower(), path + " HTML")
        beacon = "static.cloudflareinsights.com/beacon" in html
        if path in ("/", "/download"):
            check(beacon, path + " Cloudflare beacon")
        if path in ("/admin/", "/app/"):
            check(not beacon and not re.search(r"googletagmanager|assets/metrics\.js", html),
                  path + " no marketing scripts in HTML")
        if path == "/download":
            check(ASSET in html, "Official APK link")
        if path == "/privacy":
            check("Cloudflare Web Analytics" in html, "Privacy disclosure")
    check(str(json.loads(get("/app/version.json"))["build_number"]) == "27", "Web build 27")
    if args.apk:
        digest = sha256()
        with urlopen(ASSET, timeout=90) as response:
            while block := response.read(1_048_576):
                digest.update(block)
        check(digest.hexdigest() == DIGEST, "Official Android build 27 digest")


if __name__ == "__main__":
    main()
