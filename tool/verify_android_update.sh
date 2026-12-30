#!/usr/bin/env bash
# Check the candidate against an independently trusted previous APK before sharing.
set -euo pipefail
old=${1:?Supply previous signed FINsight APK}
new=${2:?Supply candidate signed FINsight APK}
sdk="${ANDROID_HOME:?}/build-tools/${BUILD_TOOLS:-36.0.0}"
inspect() {
  local signature metadata code
  signature=$("$sdk/apksigner" verify --print-certs "$1" | awk '/^Signer #[0-9]+ certificate SHA-256 digest:/ {print $NF}')
  [[ "$signature" =~ ^[0-9a-f]{64}$ ]] || return 1
  metadata=$("$sdk/aapt" dump badging "$1" | sed -n '1p')
  [[ $metadata == "package: name='com.finsight.app.finsight' "* ]] || return 1
  code=$(sed -n "s/.*versionCode='\([0-9]*\)'.*/\1/p" <<<"$metadata")
  [[ $code =~ ^[1-9][0-9]*$ ]] || return 1
  printf '%s %s\n' "$signature" "$code"
}
previous=$(inspect "$old")
candidate=$(inspect "$new")
[[ ${previous% *} == "${candidate% *}" ]] || { echo 'Signing certificate changed' >&2; exit 1; }
(( ${candidate##* } > ${previous##* } )) || { echo 'Version must increase' >&2; exit 1; }
echo "Verified FINsight upgrade ${previous##* } to ${candidate##* }"
shasum -a 256 "$new"
