#!/usr/bin/env bash
# Exercise the hosted proxy route without public DNS or installing a trust root.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
dir=$(mktemp -d)
trap 'rm -f "$dir/key.pem" "$dir/cert.pem" "$dir/Caddyfile"; rmdir "$dir"' EXIT
openssl req -x509 -nodes -newkey rsa:2048 -days 1 -subj /CN=127.0.0.1 \
  -addext subjectAltName=IP:127.0.0.1 -keyout "$dir/key.pem" -out "$dir/cert.pem"
export FINSIGHT_HOST=https://127.0.0.1:8443 FINSIGHT_PORT=8040
{
  printf '{\n admin off\n auto_https off\n persist_config off\n}\n'
  sed "/^.*FINSIGHT_HOST.*{/a\\
    bind 127.0.0.1\\
    tls $dir/cert.pem $dir/key.pem
" deploy/Caddyfile
} >"$dir/Caddyfile"
echo "Temporary certificate: $dir/cert.pem"
caddy run --config "$dir/Caddyfile"
