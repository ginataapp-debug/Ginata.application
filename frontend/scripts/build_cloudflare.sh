#!/usr/bin/env bash
set -euo pipefail
export CI=true

# Isolate the GitHub-connected Pages preview even when the project build
# command and variables are inherited from main.
if [[ "${CF_PAGES_BRANCH:-}" == codex/staging-ui && "${1:-}" != --isolated ]]; then
  export STAGING_WEB_ORIGIN="https://staging.ginata.co.ke"
  exec bash "$(dirname "$0")/build_staging.sh"
fi

if [[ "${CF_PAGES_BRANCH:-}" == main ]]; then
  export DIRECT_BOOKING="${DIRECT_BOOKING:-true}"
  export STOREFRONT_SHARING="${STOREFRONT_SHARING:-true}"
fi

FLUTTER_VERSION="3.44.6"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUTPUT_DIR="${REPO_ROOT}/frontend/build/cloudflare-pages"
FLUTTER_ROOT="${HOME}/.cache/ginata/flutter-${FLUTTER_VERSION}"

if ! command -v flutter >/dev/null 2>&1; then
  mkdir -p "$(dirname "$FLUTTER_ROOT")"
  if [ ! -x "${FLUTTER_ROOT}/bin/flutter" ]; then
    git clone --depth 1 --branch "$FLUTTER_VERSION" \
      https://github.com/flutter/flutter.git "$FLUTTER_ROOT"
  fi
  export PATH="${FLUTTER_ROOT}/bin:${PATH}"
fi

mkdir -p "$OUTPUT_DIR"
rm -rf "$OUTPUT_DIR"/*
cp -R "${REPO_ROOT}/ginata property website/assets" "$OUTPUT_DIR/"
cp "${REPO_ROOT}/ginata property website/index.html" \
  "${REPO_ROOT}/ginata property website/download.html" \
  "${REPO_ROOT}/ginata property website/privacy.html" \
  "${REPO_ROOT}/ginata property website/account-deletion.html" \
  "${REPO_ROOT}/ginata property website/robots.txt" \
  "${REPO_ROOT}/ginata property website/sitemap.xml" \
  "${REPO_ROOT}/ginata property website/legal.css" \
  "${REPO_ROOT}/ginata property website/palette.css" \
  "${REPO_ROOT}/ginata property website/script.js" \
  "${REPO_ROOT}/ginata property website/styles.css" "$OUTPUT_DIR/"
# Publish only the connected console. The offline review draft stays outside the web root.
if [[ "${CF_PAGES_BRANCH:-}" == main ]]; then
  mkdir -p "$OUTPUT_DIR/admin"
  cp "${REPO_ROOT}/admin-app/live/"{admin.css,components.js,signin.js,console.js,index.html,live.css,manifest.webmanifest} "$OUTPUT_DIR/admin/"
  mkdir -p "$OUTPUT_DIR/admin/google"
  cp "$OUTPUT_DIR/admin/index.html" "$OUTPUT_DIR/admin/google/index.html"
  printf '/admin /admin/ 302\n' > "$OUTPUT_DIR/_redirects"
else
  printf '/admin /app/?console=admin 302\n' > "$OUTPUT_DIR/_redirects"
fi
cat >> "$OUTPUT_DIR/_redirects" <<'EOF'
/app/admin /app/index.html 200
/app/admin/* /app/index.html 200
EOF
cp "${REPO_ROOT}/frontend/scripts/listing-edge.mjs" "$OUTPUT_DIR/_worker.js"
cat > "$OUTPUT_DIR/_routes.json" <<'EOF'
{"version":1,"include":["/", "/robots.txt", "/sitemap.xml", "/index.html", "/app", "/app/", "/app/index.html", "/admin", "/app/admin", "/app/admin/*", "/host/*", "/stay/*", "/stay-media/*", "/privacy", "/privacy.html", "/privacy/", "/account-deletion", "/account-deletion.html", "/account-deletion/", "/download", "/download.html", "/download/"],"exclude":[]}
EOF
cat > "$OUTPUT_DIR/_headers" <<'EOF'
/admin/*
  Cache-Control: private, no-store, no-transform
  X-Robots-Tag: noindex, nofollow
  X-Content-Type-Options: nosniff
  X-Frame-Options: DENY
  Content-Security-Policy: frame-ancestors 'none'
  Referrer-Policy: no-referrer
/app/ginata-push.js
  Cache-Control: no-cache, no-store, must-revalidate
/app/ginata-alerts.js
  Cache-Control: no-cache, no-store, must-revalidate
/app/*
  X-Robots-Tag: noindex, nofollow
  X-Content-Type-Options: nosniff
  X-Frame-Options: DENY
  Content-Security-Policy: frame-ancestors 'none'
  Referrer-Policy: no-referrer
/app/
  Cache-Control: private, no-store, no-transform
/app/index.html
  Cache-Control: private, no-store, no-transform
/app/main.dart.js
  Cache-Control: private, no-cache, must-revalidate
/app/flutter_bootstrap.js
  Cache-Control: private, no-store, no-transform
/deployment.json
  Cache-Control: private, no-store, no-transform
/app/flutter_service_worker.js
  Cache-Control: no-cache, no-store, must-revalidate
/app/assets/*
  Cache-Control: public, max-age=0, must-revalidate
EOF

cd "${REPO_ROOT}/frontend"
flutter pub get
flutter build web \
  --release \
  --no-web-resources-cdn \
  --base-href=/app/ \
  --dart-define=GINATA_WEB_ORIGIN="${GINATA_WEB_ORIGIN:-https://ginata.co.ke}" \
  --dart-define=API_URL="${GINATA_API_ORIGIN:-https://ginata-backend.onrender.com}/api/v1" \
  --dart-define=DIRECT_BOOKING="${DIRECT_BOOKING:-false}" \
  --dart-define=STOREFRONT_SHARING="${STOREFRONT_SHARING:-false}"
mkdir -p "${OUTPUT_DIR}/app"
cp -R "${REPO_ROOT}/frontend/build/web/." "${OUTPUT_DIR}/app/"
python3 scripts/bundle_web_fonts.py "$OUTPUT_DIR/app/assets"
python3 scripts/fingerprint_host.py "$OUTPUT_DIR"

# Fail the Pages build if the marketing theme or nested app is missing.
test -s "$OUTPUT_DIR/palette.css"
grep -Fq '<base href="/app/">' "$OUTPUT_DIR/app/index.html"

# A partial Flutter SDK can report success while omitting the offline renderer.
for asset in main.dart.js flutter_bootstrap.js canvaskit/{,chromium/}canvaskit.{js,wasm}; do
  test -s "$OUTPUT_DIR/app/$asset" || {
    echo "Missing Flutter runtime file: $asset" >&2
    exit 1
  }
done

python3 -c 'import json, pathlib, subprocess, sys; pathlib.Path(sys.argv[1], "deployment.json").write_text(json.dumps({"revision": subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()}))' "$OUTPUT_DIR"
