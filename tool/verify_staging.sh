#!/usr/bin/env bash
set -euo pipefail
origin=${1:?Supply the staging HTTPS origin}
[[ $origin =~ ^https://[a-zA-Z0-9.-]+(:[0-9]+)?$ ]] || exit 2
options=(-sS --max-time 15)
if [[ -n ${2:-} ]]; then options+=(--cacert "$2"); fi
[[ $(curl "${options[@]}" -f "$origin/ready") == '{"status":"ready"}' ]]
headers=$(curl "${options[@]}" -fD - -o /dev/null "$origin/" | tr -d '\r')
for line in 'strict-transport-security: max-age=31536000' 'x-frame-options: DENY' 'cache-control: no-store' "content-security-policy: frame-ancestors 'none'"; do
  grep -iqF "$line" <<<"$headers"
done
[[ $(curl "${options[@]}" -o /dev/null -w '%{http_code}' -H 'Origin: https://foreign.invalid' -d '{}' "$origin/api/v1/auth/login") == 403 ]]
echo "HTTPS readiness, browser headers and foreign origin rejection passed"
