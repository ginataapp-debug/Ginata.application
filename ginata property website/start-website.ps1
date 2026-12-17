# Preview only public files on loopback. Stop with Ctrl+C.
param([ValidateRange(1,65535)][int]$Port = 3000, [switch]$NoBrowser)
$python = Join-Path $PSScriptRoot '..\.venv\Scripts\python.exe'
if (!(Test-Path -LiteralPath $python)) { $python = 'python' }
@'
import sys, webbrowser
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

site = Path(sys.argv[1])
build = site.parent / 'frontend/build'
pages = build / 'cloudflare-pages'
web = build / 'web'
admin = site.parent / 'admin-app/live'
public = 'index.html download.html privacy.html account-deletion.html robots.txt sitemap.xml legal.css palette.css script.js styles.css'.split()
if all((pages / f).is_file() for f in [*public, 'admin/index.html', 'app/main.dart.js']):
    site, web, admin = pages, pages / 'app', pages / 'admin'
elif not (web / 'main.dart.js').is_file():
    web = pages / 'app' if (pages / 'app/main.dart.js').is_file() else site / 'app'

class Preview(SimpleHTTPRequestHandler):
    def translate_path(self, path):
        local = Path(super().translate_path(path)).relative_to(site)
        first = local.parts[0] if local.parts else ''
        if first in ('app', 'admin'):
            base = web if first == 'app' else admin
            local = local.relative_to(first)
            if first == 'admin' and local.as_posix() == 'google':
                local = Path('index.html')
        elif first == 'assets' or str(local) in public or not first:
            base = site
        else:
            return ''
        target = (base / local).resolve()
        if base.resolve() not in (target, *target.parents) or target.suffix.lower() in ('.md', '.ps1'):
            return ''
        return str(target)

    def list_directory(self, path):
        self.send_error(404)

    def __init__(self, *args):
        super().__init__(*args, directory=str(site))

url = f'http://127.0.0.1:{sys.argv[2]}'
with ThreadingHTTPServer(('127.0.0.1', int(sys.argv[2])), Preview) as server:
    print(f'{url}/   {url}/app/   {url}/admin/\nFlutter files: {web}', flush=True)
    if sys.argv[3] == 'False':
        webbrowser.open(url + '/')
        webbrowser.open(url + '/app/')
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
'@ | & $python - $PSScriptRoot $Port $NoBrowser.IsPresent
