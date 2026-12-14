#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${STAGING_WEB_ORIGIN:-}" != https://staging.ginata.co.ke && "${STAGING_WEB_ORIGIN:-}" != https://codex-staging-ui.ginata-application.pages.dev && ! "${STAGING_WEB_ORIGIN:-}" =~ ^https://[a-z0-9-]*staging[a-z0-9-]*\.pages\.dev$ ]]; then
  echo 'Set the dedicated staging Pages origin.' >&2
  exit 1
fi
export ORG_GRADLE_PROJECT_ginataStaging=true
flutter build apk --debug \
  --dart-define=API_URL=https://ginata-staging-api.onrender.com/api/v1 \
  --dart-define=GINATA_WEB_ORIGIN="$STAGING_WEB_ORIGIN" \
  --dart-define=GINATA_ANDROID_CALLBACK=com.ginata.app.staging://login-callback \
  --dart-define=DIRECT_BOOKING=true --dart-define=STOREFRONT_SHARING=true
apk=build/app/outputs/flutter-apk/app-debug.apk
analyzer="${ANDROID_HOME:?Set ANDROID_HOME}/cmdline-tools/latest/bin/apkanalyzer"
[[ "$("$analyzer" manifest application-id "$apk")" == com.ginata.app.ginata_app.staging ]]
manifest=$("$analyzer" manifest print "$apk")
grep -Fq 'android:scheme="com.ginata.app.staging"' <<< "$manifest"
grep -Fq 'android:host="login-callback"' <<< "$manifest"
sha256sum "$apk"
