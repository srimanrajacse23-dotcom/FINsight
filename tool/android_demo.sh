#!/usr/bin/env bash
# Keep the same identity across direct Android updates.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
version=${1:?Supply a version name}
code=${2:?Supply a higher Android version code}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $code =~ ^[1-9][0-9]*$ ]] || exit 2
keys="${FINSIGHT_SIGNING_DIR:-$HOME/Developer/.finsight-android-signing}"
export FINSIGHT_KEYSTORE="$keys/demo.p12" FINSIGHT_KEY_ALIAS=finsight
unset FINSIGHT_PREVIEW
if [[ ! -e "$keys" ]]; then
  mkdir -m 700 "$keys"
  openssl rand -hex 32 > "$keys/password"
  keytool -genkeypair -storetype PKCS12 -keystore "$FINSIGHT_KEYSTORE" \
    -alias "$FINSIGHT_KEY_ALIAS" -storepass:file "$keys/password" \
    -keyalg RSA -keysize 3072 -validity 12000 -dname "CN=FINsight Android Demo"
fi
test -s "$FINSIGHT_KEYSTORE"
export FINSIGHT_STORE_PASSWORD="$(cat "$keys/password")"
export FINSIGHT_KEY_PASSWORD="$FINSIGHT_STORE_PASSWORD"
flutter build apk --release --no-pub --build-name="$version" --build-number="$code" \
  --dart-define=ANDROID_BUILD="$code" --dart-define=BACKEND=true --dart-define=CLOSED_BETA=false --dart-define=LIVE_DEMO=true \
  --dart-define=API_URL=https://finsight-three-phones.onrender.com
apk=build/app/outputs/flutter-apk/app-release.apk
"${ANDROID_HOME:?}/build-tools/${BUILD_TOOLS:-36.0.0}/apksigner" verify --verbose --print-certs "$apk"
mkdir -p ../FINsight-APK
cp "$apk" "../FINsight-APK/FINsight-$version.apk"
(cd ../FINsight-APK && shasum -a 256 "FINsight-$version.apk" >"FINsight-$version.apk.sha256")
