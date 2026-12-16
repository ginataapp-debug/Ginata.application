#!/usr/bin/env bash
# Run from either checkout. The API directory must be supplied explicitly.
set -euo pipefail
web=$(cd "$(dirname "$0")/.." && pwd)
api=$(cd "${2:?Pass the xjijou/Ginata checkout as argument 2}" && pwd)
[[ "$web" != "$api" && -f "$web/frontend/pubspec.lock" &&
   -f "$api/backend/tests/test_staff_workspace.py" &&
   -f "$api/backend/tests/test_runtime_safety.py" ]] ||
  { echo 'Use separate Ginata.application (web) and Ginata (API) checkouts.' >&2; exit 2; }

cache="${HOME}/.cache/ginata-dev"
flutter="$cache/flutter-3.44.6"
venv="$cache/api311"
export FLUTTER_SUPPRESS_ANALYTICS=true CI=true
export PATH="$flutter/bin:$venv/bin:$PATH"

case "${1:-}" in
  paths)
    printf 'Frontend %s\nAPI %s\n' "$web" "$api"
    ;;
  setup)
    mkdir -p "$cache"
    if [[ ! -d "$flutter/.git" ]]; then
      git clone --depth 1 --branch 3.44.6 https://github.com/flutter/flutter.git "$flutter"
    fi
    [[ "$(git -C "$flutter" rev-parse HEAD)" = ee80f08bbf97172ec030b8751ceab557177a34a6 ]] ||
      { echo 'Unexpected Flutter revision' >&2; exit 1; }
    flutter precache --linux --web
    (cd "$web/frontend" && flutter pub get --enforce-lockfile)
    python3.11 -m venv "$venv"
    (cd "$api" && "$venv/bin/python" -m pip install -r requirements.txt pytest)
    ;;
  test)
    export DATABASE_URL='sqlite:///:memory:'
    unset TEST_POSTGRES_URL TEST_DATABASE_URL GINATA_TEST_POSTGRES_URL
    (cd "$api" && "$venv/bin/python" -m pytest -q backend/tests/test_{runtime_safety,staff_workspace,booking_review}.py)
    (cd "$web/frontend" && dart analyze lib test &&
      flutter test --no-pub --concurrency=2 --dart-define=DIRECT_BOOKING=true --dart-define=STOREFRONT_SHARING=true)
    ;;
  *) echo 'Usage: bash scripts/codex-cloud.sh paths|setup|test /path/to/Ginata' >&2; exit 2 ;;
esac
