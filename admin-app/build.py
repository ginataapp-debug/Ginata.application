"""Build a portable, offline Ginata Admin design review. No network or npm required."""
from pathlib import Path
from base64 import b64encode
from hashlib import sha256
from argparse import ArgumentParser

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parent / "ginata property website" / "assets"


def data(name, mime):
    return f"data:{mime};base64," + b64encode((ASSETS / name).read_bytes()).decode()


def build(target):
    fonts = ''.join(
        f'@font-face{{font-family:DM;src:url({data("dm-sans-"+name+".ttf", "font/ttf")});font-weight:{weight}}}'
        for weight, name in ((400, "regular"), (600, "semibold"), (700, "bold"))
    )
    css = fonts + (HERE / 'admin.css').read_text(encoding='utf8')
    js = '\n'.join((HERE / name).read_text(encoding='utf8') for name in ['model.js','admin.js'])
    js = js.replace('TREE_DATA_URL', data('ginata-tree.webp', 'image/webp'))
    integrity = b64encode(sha256(js.encode()).digest()).decode()
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'sha256-{integrity}'; style-src 'unsafe-inline'; font-src data:; img-src data:; connect-src 'none'; base-uri 'none'; form-action 'none'">
<title>Ginata Admin · Sample workspace</title><style>{css}</style></head>
<body><a href="#main" class="skip">Skip to content</a><div id="app"></div>
<dialog id="panel" aria-labelledby="panelTitle"></dialog><div id="notice" hidden>
<img src="{data('ginata-tree.webp', 'image/webp')}" alt="" width="36" height="36">
<div><strong>Ginata Admin</strong><div role="status" aria-atomic="true"></div></div>
<button type="button" aria-label="Dismiss notification">×</button>
</div>
<noscript>Open this offline draft in a browser with JavaScript enabled.</noscript>
<script>{js}</script></body></html>""", encoding='utf8', newline='\n')


if __name__ == '__main__':
    parser = ArgumentParser()
    parser.add_argument('target', type=Path, nargs='?', default=HERE / 'dist' / 'Ginata-Admin.html')
    build(parser.parse_args().target)
