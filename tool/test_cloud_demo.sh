#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../backend"
umask 077
tmp=$(mktemp -d /tmp/fincloud.XXXXXXXX)
trap 'if [[ -f "$tmp/db/postmaster.pid" ]]; then pg_ctl -D "$tmp/db" -m fast -w stop; fi; rm -rf "$tmp"' EXIT
unset PGHOSTADDR PGSERVICE PGDATABASE PGUSER PGOPTIONS PGPASSWORD
export PGHOST="$tmp" PGPORT=55482 ERASURE_DIR="$tmp" WEB_DIR="$PWD/../build/phone-current"
export DATABASE_URL="postgresql:///fsphones_cloud?host=$tmp&port=$PGPORT" RENDER_EXTERNAL_URL=https://demo.example.org
initdb -D "$tmp/db" --auth-local=trust --auth-host=reject --encoding=UTF8 --locale=C >/dev/null
pg_ctl -D "$tmp/db" -l "$tmp/db.log" -o "-h '' -k $tmp -p $PGPORT" -w start
createdb -h "$tmp" -p "$PGPORT" fsphones_cloud
python - <<'PY'
import os, secrets
from cloud_demo import configure, prepare
from sqlalchemy import text
from fastapi.testclient import TestClient
for key in ["JWT_SECRET","POLICY_SECRET","PERSONAL_DEMO_PASSWORD","BUSINESS_DEMO_PASSWORD","MERCHANT_DEMO_PASSWORD"]:
    os.environ[key]=secrets.token_hex(24)
passwords=configure()
from app.database import engine
from app.main import app
with engine.begin() as c:
    c.execute(text("CREATE TABLE existing_records (id integer)"))
try:
    prepare(engine,passwords)
except RuntimeError as e:
    assert "existing database" in str(e)
else:
    raise AssertionError("Unexpected initialization")
with engine.begin() as c:
    c.execute(text("DROP TABLE existing_records"))
prepare(engine,passwords)
prepare(engine,{})
with TestClient(app,base_url=os.environ["WEB_ORIGIN"]) as c:
    assert c.get("/ready").status_code==200
    assert c.post("/api/v1/auth/register",json={}).status_code==403
    native={"X-Client":"native"}
    endpoint="/api/v1/auth/register"
    login={"email":"fresh@example.com","password":secrets.token_hex(20)}
    form=dict(login,name="New user")
    assert c.post(endpoint,json=form).status_code==403
    assert c.post(endpoint,json=form,headers={**native,"Origin":os.environ["WEB_ORIGIN"]}).status_code==403
    assert c.post(endpoint,json=form,headers=native).status_code==201
    assert c.post(endpoint,json=form,headers=native).status_code==409
    tokens=c.post("/api/v1/auth/login",json=login,headers=native).json()
    assert tokens["refresh"]
    private={**native,"Authorization":"Bearer "+tokens["access"]}
    assert c.get("/api/v1/pulse",headers=private).json()["count"]==0
    assert not c.get("/api/v1/snapshot",headers=private).json()["transactions"]
    owners=set()
    for role,password in passwords.items():
        auth=c.post("/api/v1/auth/login",json={"email":role+"@example.com","password":password}).json()
        owners.add(auth["user"]["id"])
        headers={"Authorization":"Bearer "+auth["access"]}
        assert c.get("/api/v1/pulse",headers=headers).json()["build"]
        assert c.get("/api/v1/insights/"+role,headers=headers).json()["profile"]==role
    assert len(owners)==3 and tokens["user"]["id"] not in owners
print("Existing database refused, three accounts verified after repeat startup")
PY
