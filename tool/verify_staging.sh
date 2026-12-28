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
for path in auth/me export/ledger demo/summary work-coach/models/local; do
  protected=$(curl "${options[@]}" -D - -o /dev/null "$origin/api/v1/$path" | tr -d '\r')
  grep -Eq '^HTTP/[^ ]+ 401' <<<"$protected"
  for header in 'cache-control: no-store' 'cross-origin-resource-policy: same-origin' "default-src 'none'" 'x-content-type-options: nosniff'; do
    grep -iqF "$header" <<<"$protected"
  done
done
echo "HTTPS readiness, response headers, authentication and foreign origin rejection passed"
