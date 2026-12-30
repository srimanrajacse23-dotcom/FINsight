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
    assert tokens["demo"] == {}
    start="/api/v1/demo/start"
    r=c.post(start,headers=private,json={"months":6})
    assert r.status_code==200,r.text[:120]
    generation=r.json()["generation"]
    assert c.post(start,headers=private,json={}).json()==r.json()
    isolated={**private,"X-Finsight-Demo":generation}
    assert c.get("/api/v1/snapshot",headers=private).status_code==409
    summary=c.get("/api/v1/demo/summary",headers=isolated).json()
    for profile in ("personal","business","merchant","freelancer"):
        assert summary["counts"][profile]>0
    print("Isolated activity",summary["counts"])
    reply=c.post("/api/v1/coach/query",headers=isolated,json={"question":"What is my daily allowance?","local_ai":True})
    assert "Daily allowance" in reply.json()["source"],reply.text[:120]
    for profile,query in [("business","receivables"),("merchant","restock"),("freelancer","unbilled hours")]:
        result=c.post("/api/v1/work-coach/"+profile,headers=isolated,json={"question":query,"local":True})
        assert result.json()["topic"]=="operations",result.text[:120]
    before=c.get("/api/v1/pulse",headers=isolated).json()["revision"]
    assert c.post("/api/v1/continuity/renew",headers=isolated,json={"enabled":True}).status_code==200
    assert before!=c.get("/api/v1/pulse",headers=isolated).json()["revision"]
    reset=c.post(start,headers=isolated,json={"reset":True})
    assert reset.status_code==200 and reset.json()["generation"]!=generation
    assert c.get("/api/v1/snapshot",headers=isolated).status_code==409
    isolated["X-Finsight-Demo"]=reset.json()["generation"]
    assert c.post("/api/v1/demo/clear",headers=private).status_code==409
    assert c.post("/api/v1/demo/clear",headers=isolated).status_code==200
    assert c.get("/api/v1/snapshot",headers=isolated).status_code==409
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
