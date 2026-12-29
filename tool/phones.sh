#!/usr/bin/env bash
# Start on loopback by default. An explicit private host and trusted cert enable LAN.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
export PGHOST="${PGHOST:-$PWD/backend/.pgdata}" PGPORT="${PGPORT:-55438}"
source backend/.venv/bin/activate
current="$PWD/build/phone-current"
publish() {
  mkdir -p build
  target=$(mktemp -d "$PWD/build/phone-release.XXXXXXXX")
  flutter build web --release --no-pub --no-wasm-dry-run --no-web-resources-cdn \
    --dart-define=BACKEND=true --dart-define=LIVE_DEMO=true --dart-define=CLOSED_BETA=true \
    --output="build/${target##*/}"
  test -s "$target/main.dart.js"
  echo "${target##*/}" >"$target/release.txt"
  ln -s "$target" "$target.next"
  python -c 'import os,sys; os.replace(*sys.argv[1:])' "$target.next" "$current"
}
case "${1:-start}" in
  publish) publish; exit ;;
  start) [[ -s "$current/index.html" ]] || publish ;;
  *) echo 'Usage: tool/phones.sh [start|publish]' >&2; exit 2 ;;
esac
host=${PHONE_HOST:-127.0.0.1}
tls=$(mktemp -d)
trap 'rm -f "$tls/key.pem" "$tls/cert.pem"; rmdir "$tls"' EXIT
if [[ "$host" == 127.0.0.1 && -z ${PHONE_CERT:-} ]]; then
  PHONE_CERT="$tls/cert.pem"
  PHONE_KEY="$tls/key.pem"
  openssl req -x509 -nodes -newkey rsa:2048 -days 1 -subj /CN=127.0.0.1 \
    -addext subjectAltName=IP:127.0.0.1 -keyout "$PHONE_KEY" -out "$PHONE_CERT" 2>/dev/null
fi
cert=${PHONE_CERT:?Supply an absolute path to a trusted LAN certificate}
key=${PHONE_KEY:?Supply an absolute path to its private key}
[[ "$cert" = /* && "$key" = /* ]] || exit 2
echo "Certificate: $cert"
cd backend
while true; do
  python -u live_demo.py --web-dir "$current" --host "$host" --tls "$cert" "$key" &
  pid=$!
  trap 'kill -TERM "$pid" 2>/dev/null || true; wait "$pid" || true; exit' INT TERM
  if [[ -t 0 ]]; then
    echo "Type RESET to replace the whole disposable session, or STOP to finish."
    while kill -0 "$pid" 2>/dev/null; do
      if read -r -t 2 answer && [[ "$answer" == RESET || "$answer" == STOP ]]; then
        kill -TERM "$pid"
        wait "$pid"
        [[ "$answer" == RESET ]] || exit
        break
      fi
    done
    if [[ ${answer:-} == RESET ]]; then answer=; continue; fi
  fi
  wait "$pid"
  exit
done
