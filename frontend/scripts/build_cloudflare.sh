#!/usr/bin/env bash
set -euo pipefail
export CI=true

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
  "${REPO_ROOT}/ginata property website/legal.css" \
  "${REPO_ROOT}/ginata property website/palette.css" \
  "${REPO_ROOT}/ginata property website/android-download.js" \
  "${REPO_ROOT}/ginata property website/script.js" \
  "${REPO_ROOT}/ginata property website/styles.css" "$OUTPUT_DIR/"
cat > "$OUTPUT_DIR/_redirects" <<'EOF'
/admin /app/?console=admin 302
/app/admin /app/index.html 200
/app/admin/* /app/index.html 200
EOF
cat > "$OUTPUT_DIR/_headers" <<'EOF'
/app/
  Cache-Control: no-cache, must-revalidate
/app/index.html
  Cache-Control: no-cache, must-revalidate
/deployment.json
  Cache-Control: no-store
/app/flutter_bootstrap.js
  Cache-Control: no-cache, must-revalidate
/app/main.dart.js
  Cache-Control: no-cache, must-revalidate
/app/release-update.js
  Cache-Control: no-cache, must-revalidate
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
  --pwa-strategy=none \
  --base-href=/app/ \
  --dart-define=API_URL=https://ginata-backend.onrender.com/api/v1
mkdir -p "${OUTPUT_DIR}/app"
cp -R "${REPO_ROOT}/frontend/build/web/." "${OUTPUT_DIR}/app/"

# Fail the Pages build if the marketing theme or nested app is missing.
test -s "$OUTPUT_DIR/palette.css"
grep -Fq '<base href="/app/">' "$OUTPUT_DIR/app/index.html"

python3 - "$OUTPUT_DIR" <<'PY'
import json
from pathlib import Path
import subprocess
import sys

output = Path(sys.argv[1])
revision = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
(output / "deployment.json").write_text(json.dumps({"revision": revision}), encoding="utf-8")
index = output / "app" / "index.html"
html = index.read_text(encoding="utf-8")
index.write_text(html.replace("</head>", f'<meta name="ginata-revision" content="{revision}">\n</head>', 1), encoding="utf-8")
PY
