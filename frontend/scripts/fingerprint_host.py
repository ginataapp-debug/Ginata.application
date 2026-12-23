"""Fingerprint the public Flutter entrypoint after building Pages assets."""
import hashlib
from pathlib import Path
import re
import sys


def fingerprint(root: Path) -> str:
    app = root / "app"
    js = (app / "main.dart.js").read_bytes()
    html = (app / "index.html").read_text(encoding="utf-8")
    loader = (app / "flutter_bootstrap.js").read_text(encoding="utf-8")
    if not js or html.count('<base href="/app/">') != 1:
        raise ValueError("Missing release script or unexpected host base")
    name = "main." + hashlib.sha256(js).hexdigest()[:24] + ".js"
    loader, count = re.subn(r'("mainJsPath"\s*:\s*)"main\.dart\.js"', rf'\1"{name}"', loader)
    if count != 1:
        raise ValueError("Unexpected Flutter build configuration")
    # Flutter's generated script tag uses a same-origin classic script request.
    # Keep the unversioned file for already-open pages and older bootstraps.
    marker = '<meta name="referrer" content="no-referrer">'
    if html.count(marker) != 1:
        raise ValueError("Missing host head marker")
    link = f'<link rel="preload" as="script" href="{name}" fetchpriority="high">'
    (app / name).write_bytes(js)
    (app / "flutter_bootstrap.js").write_text(loader, encoding="utf-8")
    (app / "index.html").write_text(html.replace(marker, marker + "\n  " + link), encoding="utf-8")
    with (root / "_headers").open("a", encoding="utf-8") as headers:
        headers.write(f"\n/app/{name}\n  Cache-Control: public, max-age=31536000, immutable\n")
    return name


if __name__ == "__main__":
    print(fingerprint(Path(sys.argv[1])))

