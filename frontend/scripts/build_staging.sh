#!/usr/bin/env bash
# Dedicated staging Pages project only. Refuse production or ambiguous origins.
set -euo pipefail
cd "$(dirname "$0")/../.."
export GINATA_API_ORIGIN=https://ginata-staging-api.onrender.com
: "${STAGING_WEB_ORIGIN:?Set the dedicated staging Pages HTTPS origin without a trailing slash}"
if [[ ! "$STAGING_WEB_ORIGIN" =~ ^https://[a-z0-9-]*staging[a-z0-9-]*\.pages\.dev$ ]]; then
  echo 'Use an independent staging Pages project.' >&2
  exit 1
fi
if [[ -n "${CF_PAGES_URL:-}" && "$CF_PAGES_URL" != "$STAGING_WEB_ORIGIN" && "$CF_PAGES_URL" != *".${STAGING_WEB_ORIGIN#https://}" ]]; then
  echo 'Wrong Pages project.' >&2
  exit 1
fi
export GINATA_WEB_ORIGIN="$STAGING_WEB_ORIGIN"
bash frontend/scripts/build_cloudflare.sh
python3 - <<'PY'
from pathlib import Path
import os
root = Path('frontend/build/cloudflare-pages')
web = os.environ['STAGING_WEB_ORIGIN']
api = os.environ['GINATA_API_ORIGIN']
worker = root / '_worker.js'
source = worker.read_text()
assert 'const apiOrigin = env.GINATA_API_ORIGIN || origin;' in source
source = source.replace('https://ginata-backend.onrender.com', api)
source = source.replace('const apiOrigin = env.GINATA_API_ORIGIN || origin;',
    'if (env.GINATA_API_ORIGIN && env.GINATA_API_ORIGIN !== origin) return error(503); const apiOrigin = origin;')
worker.write_text(source)
for page in [*root.glob('*.html'), root/'app/index.html']:
    html = page.read_text().replace('https://ginata-application.pages.dev', web)
    page.write_text(html)
(root / 'robots.txt').write_text('User-agent: *\nDisallow: /\n')
(root / 'sitemap.xml').write_text('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"/>')
with (root / '_headers').open('a') as f:
    f.write('\n/*\n  X-Robots-Tag: noindex, nofollow\n')
assert api in (root / 'app/main.dart.js').read_text()
PY
