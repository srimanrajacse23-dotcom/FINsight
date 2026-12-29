#!/usr/bin/env bash
# One-off identity, optional connected configuration and a separate application ID for install tests.
set -euo pipefail
cd "$(dirname "$0")/.."
flags=(--dart-define=BACKEND=false)
output=build/FINsight-preview-arm64.apk
if (( $# )); then
  if [[ $# != 2 || $1 != --connected || ! $2 =~ ^https://[a-zA-Z0-9.-]+(:[0-9]{1,5})?$ ]]; then
    echo "Usage: $0 [--connected https://host]" >&2
    exit 2
  fi
  flags=(--dart-define=BACKEND=true --dart-define=CLOSED_BETA=true "--dart-define=API_URL=$2")
  output=build/FINsight-connected-preview-arm64.apk
fi
umask 077
dir=$(mktemp -d)
trap 'rm -f "$dir/preview.p12"; rmdir "$dir"' EXIT
export FINSIGHT_PREVIEW=1 FINSIGHT_KEY_ALIAS=preview FINSIGHT_KEYSTORE="$dir/preview.p12"
FINSIGHT_STORE_PASSWORD=$(openssl rand -hex 24)
export FINSIGHT_STORE_PASSWORD FINSIGHT_KEY_PASSWORD="$FINSIGHT_STORE_PASSWORD"
keytool -genkeypair -storetype PKCS12 -keystore "$FINSIGHT_KEYSTORE" -alias preview \
  -storepass:env FINSIGHT_STORE_PASSWORD -keyalg RSA -keysize 3072 -validity 90 \
  -dname "CN=FINsight disposable preview"
flutter build apk --release --no-pub "${flags[@]}" --target-platform android-arm64
apk=build/app/outputs/flutter-apk/app-release.apk
"${ANDROID_HOME:?Set ANDROID_HOME}/build-tools/${BUILD_TOOLS:-36.0.0}/apksigner" verify --verbose --print-certs "$apk"
cp "$apk" "$output"
