#!/usr/bin/env bash
# Dedicated staging project or Ginata staging branch only. Refuse production or ambiguous origins.
set -euo pipefail
cd "$(dirname "$0")/../.."
export GINATA_API_ORIGIN=https://ginata-staging-api.onrender.com
: "${STAGING_WEB_ORIGIN:?Set the dedicated staging Pages HTTPS origin without a trailing slash}"
preview=https://codex-staging-ui.ginata-application.pages.dev
custom=https://staging.ginata.co.ke
if [[ "$STAGING_WEB_ORIGIN" == "$preview" || "$STAGING_WEB_ORIGIN" == "$custom" ]]; then
  [[ "${CF_PAGES_BRANCH:-}" == codex/staging-ui ]]
  [[ "${CF_PAGES_URL:-}" =~ ^https://[a-z0-9-]+\.ginata-application\.pages\.dev$ ]]
  export DIRECT_BOOKING=true STOREFRONT_SHARING=true
elif [[ ! "$STAGING_WEB_ORIGIN" =~ ^https://[a-z0-9-]*staging[a-z0-9-]*\.pages\.dev$ ]]; then
  echo 'Use an independent staging Pages project.' >&2
  exit 1
fi
if [[ "$STAGING_WEB_ORIGIN" != "$preview" && "$STAGING_WEB_ORIGIN" != "$custom" && -n "${CF_PAGES_URL:-}" && "$CF_PAGES_URL" != "$STAGING_WEB_ORIGIN" && "$CF_PAGES_URL" != *".${STAGING_WEB_ORIGIN#https://}" ]]; then
  echo 'Wrong Pages project.' >&2
  exit 1
fi
export GINATA_WEB_ORIGIN="$STAGING_WEB_ORIGIN"
if [[ -n "${CF_PAGES_BRANCH:-}" && "$CF_PAGES_BRANCH" != codex/staging-ui ]]; then
  echo "Unexpected staging branch" >&2
  exit 1
fi
bash frontend/scripts/build_cloudflare.sh --isolated
python3 - <<'PY'
from pathlib import Path
import os
import re
root = Path('frontend/build/cloudflare-pages')
web = os.environ['STAGING_WEB_ORIGIN']
api = os.environ['GINATA_API_ORIGIN']
worker = root / '_worker.js'
source = worker.read_text()
assert 'const apiOrigin = env.GINATA_API_ORIGIN || origin;' in source
source = source.replace('https://ginata-backend.onrender.com', api)
source = source.replace('const apiOrigin = env.GINATA_API_ORIGIN || origin;',
    'if (env.GINATA_API_ORIGIN && env.GINATA_API_ORIGIN !== origin) return error(503); const apiOrigin = origin;')
gate = Path('frontend/scripts/staging-gate.mjs').read_text()
marker = 'async fetch(request, env, context) {'
if source.count(marker) != 1:
    raise SystemExit('Unexpected Worker entry point')
preview = web == 'https://codex-staging-ui.ginata-application.pages.dev'
guard = f"""
    const checked = await stagingGate(request, env, '{web}');
    if (checked instanceof Response) return checked;
    request = checked;
"""
if web == 'https://staging.ginata.co.ke':
    # Old bookmarks should move to the protected host without forwarding credentials.
    guard = """
    const legacy = new URL(request.url);
    if (legacy.origin === 'https://codex-staging-ui.ginata-application.pages.dev' &&
        ['GET', 'HEAD'].includes(request.method)) {
      legacy.hostname = 'staging.ginata.co.ke';
      return Response.redirect(legacy.href, 302);
    }
""" + guard
if preview or web == 'https://staging.ginata.co.ke':
    guard += "\n    env = {ASSETS: env.ASSETS, DIRECT_BOOKING: 'true', STOREFRONT_SHARING: 'true'};\n"
worker.write_text(gate + '\n' + source.replace(marker, marker + guard))
(root / '_routes.json').write_text('{"version":1,"include":["/*"],"exclude":[]}')
for page in [*root.glob('*.html'), root/'app/index.html']:
    html = page.read_text().replace('.ginata-application.pages.dev', '.' + web.removeprefix('https://'))
    html = html.replace('https://ginata-application.pages.dev', web).replace('https://ginata.co.ke', web)
    if page.name == 'download.html':
        html, count = re.subn(r'<a [^>]*id="apk-download"[^>]*>.*?</a>',
            '<span>Staging APK available only to testers</span>', html, flags=re.S)
        assert count == 1
        html, count = re.subn(r'<p [^>]*id="release-info"[^>]*>.*?</p>', '', html, flags=re.S)
        assert count == 1
    page.write_text(html)
(root / 'robots.txt').write_text('User-agent: *\nDisallow: /\n')
(root / 'sitemap.xml').write_text('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"/>')
with (root / '_headers').open('a') as f:
    f.write('\n/*\n  X-Robots-Tag: noindex, nofollow\n')
assert api in (root / 'app/main.dart.js').read_text()
for path in [worker, *root.glob('*.html'), root/'app/index.html', root/'app/main.dart.js']:
    source = path.read_text()
    for forbidden in ('ginata-backend.onrender.com', 'https://ginata.co.ke', 'https://ginata-application.pages.dev', 'releases/latest/download', 'releases/download/', 'releases/tag/'):
        if forbidden in source:
            raise SystemExit(f'Unexpected production reference in {path.name}: {forbidden}')
PY
