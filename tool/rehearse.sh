#!/usr/bin/env bash
# Run only on a trusted, extracted package. All database commands use a new private cluster.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
export WEB_DIR="$PWD/build/qualified" WEB_ORIGIN=https://127.0.0.1:8467
export FINSIGHT_REGISTRATION=closed COOKIE_SECURE=true FINSIGHT_DEPLOYMENT=hosted
export FINSIGHT_DEMO_ADMINS='' PYTHONDONTWRITEBYTECODE=1
unset PGHOSTADDR PGSERVICE PGDATABASE PGUSER PGOPTIONS PGPASSWORD
tmp=$(mktemp -d /tmp/finsight-rehearsal.XXXXXXXX)
export PGHOST="$tmp" PGPORT=55479 ERASURE_DIR="$tmp/journal"
export DATABASE_URL="postgresql+psycopg:///finsight?host=$tmp&port=$PGPORT"
JWT_SECRET=$(openssl rand -hex 32)
POLICY_SECRET=$(openssl rand -hex 32)
export JWT_SECRET POLICY_SECRET
pid=
cleanup() {
  if [[ -n "$pid" ]]; then kill -TERM "$pid" 2>/dev/null || true; wait "$pid" || true; fi
  if [[ -f "$tmp/db/postmaster.pid" ]]; then pg_ctl -D "$tmp/db" -m fast -w stop; fi
  rm -rf "$tmp"
}
trap cleanup EXIT
mkdir "$ERASURE_DIR"
python tool/preflight.py
initdb -D "$tmp/db" --auth-local=trust --auth-host=reject --encoding=UTF8 --locale=C >/dev/null
start() { pg_ctl -D "$tmp/db" -l "$tmp/db.log" -o "-h '' -k $tmp -p $PGPORT" -w start; }
start
createdb -h "$tmp" -p "$PGPORT" finsight
(cd backend && alembic upgrade head && alembic check)
openssl req -x509 -nodes -newkey rsa:2048 -days 1 -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 -keyout "$tmp/key" -out "$tmp/crt" 2>"$tmp/tls.log"
(cd backend && exec python -m uvicorn app.main:app --workers 2 --host 127.0.0.1 --port 8467 --ssl-keyfile "$tmp/key" --ssl-certfile "$tmp/crt" --no-access-log) >"$tmp/server.log" 2>&1 &
pid=$!
ready() {
  for i in {1..60}; do
    kill -0 "$pid"
    if curl -fs --max-time 3 --cacert "$tmp/crt" "$WEB_ORIGIN/ready" >/dev/null; then return; fi
    sleep 1
  done
  return 1
}
ready
tool/verify_staging.sh "$WEB_ORIGIN" "$tmp/crt"
curl -fsS --cacert "$tmp/crt" "$WEB_ORIGIN/release.txt" | cmp - "$WEB_DIR/release.txt"
pg_ctl -D "$tmp/db" -m fast -w stop
for i in {1..4}; do
  [[ $(curl -sS --max-time 5 --cacert "$tmp/crt" -o /dev/null -w '%{http_code}' "$WEB_ORIGIN/ready") == 503 ]]
done
start
ready
tool/verify_staging.sh "$WEB_ORIGIN" "$tmp/crt"
echo "Two-worker hosted rehearsal, outage and recovery passed"
