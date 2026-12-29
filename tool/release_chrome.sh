#!/usr/bin/env bash
# Self-contained local qualification. No remote credentials or public listener.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
dir=$(mktemp -d)
pid=
cleanup() {
  if [[ -n $pid ]]; then
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" || true
  fi
  rm -f "$dir/key.pem" "$dir/cert.pem" "$dir/server.log"
  rmdir "$dir"
}
trap cleanup EXIT
node -e 'require("playwright-core")'
openssl req -x509 -nodes -newkey rsa:2048 -days 1 -subj /CN=127.0.0.1 \
  -addext subjectAltName=IP:127.0.0.1 -keyout "$dir/key.pem" -out "$dir/cert.pem" 2>"$dir/server.log"
(
  cd backend
  if [[ -d .venv ]]; then source .venv/bin/activate; fi
  exec python -u showcase.py --port 8458 --large --history --web-dir ../build/qualified --tls "$dir/cert.pem" "$dir/key.pem"
) >"$dir/server.log" 2>&1 &
pid=$!
for i in {1..120}; do
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "Showcase startup failed. Check PostgreSQL, build/qualified and port 8458." >&2
    exit 1
  fi
  grep -q 'Uvicorn running' "$dir/server.log" && break
  sleep 1
done
grep -q 'Uvicorn running' "$dir/server.log"
login=$(sed -n 's/.*Temporary sign-in file //p' "$dir/server.log")
test -s "$login"
tool/verify_staging.sh https://127.0.0.1:8458 "$dir/cert.pem"
python3 tool/check_beta.py "$dir/cert.pem"
node tool/profile_chrome.cjs "$dir/cert.pem" "$login" --release
