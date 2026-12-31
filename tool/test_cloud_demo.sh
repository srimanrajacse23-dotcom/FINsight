#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../backend"
umask 077
tmp=$(mktemp -d /tmp/fincloud.XXXXXXXX)
trap 'if [[ -f "$tmp/db/postmaster.pid" ]]; then pg_ctl -D "$tmp/db" -m fast -w stop; fi; rm -rf "$tmp"' EXIT
unset PGHOSTADDR PGSERVICE PGDATABASE PGUSER PGOPTIONS PGPASSWORD
mkdir -m 700 "$tmp/journal" "$tmp/archives"
export PGHOST="$tmp" PGPORT=55482 ERASURE_DIR="$tmp/journal" WEB_DIR="$PWD/../build/phone-current"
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
    def invite():
        return c.post("/api/v1/demo/invite",headers=isolated,json={}).json()
    def guest(role):
        login={"email":role+"@example.com","password":passwords[role]}
        token=c.post("/api/v1/auth/login",json=login,headers=native).json()["access"]
        h={**native,"Authorization":"Bearer "+token}
        code=invite()
        joined=c.post("/api/v1/demo/join",headers=h,json=code)
        assert joined.status_code==200,joined.text[:90]
        assert joined.json()["generation"]!=generation
        h["X-Finsight-Demo"]=joined.json()["generation"]
        assert c.post("/api/v1/demo/invite",headers=h,json={}).status_code==409
        assert c.post(start,headers=h,json={"reset":True}).status_code==409
        return h,code
    shop,used=guest("merchant")
    before_shop=c.get("/api/v1/pulse",headers=shop).json()["count"]
    qr=c.post("/api/v1/wallet/receive",headers=shop,json={"profile":"merchant","amount":27500,"note":"Demo sale"}).json()
    source=max(c.get("/api/v1/wallet/home",headers=isolated).json()["accounts"],key=lambda a:a["balance"])
    pid=secrets.token_hex(16)
    order=dict(kind="recipient",code=qr["code"],amount=27500,account=source["key"],id=pid)
    assert c.post("/api/v1/wallet/review",headers=isolated,json=order).status_code==200
    for _ in range(2):
        assert c.post("/api/v1/payments/"+pid+"/confirm",headers=isolated,json={}).status_code==200
    assert c.get("/api/v1/pulse",headers=shop).json()["count"]==before_shop+1
    assert c.post("/api/v1/demo/clear",headers=shop).status_code==200
    del shop["X-Finsight-Demo"]
    assert c.post("/api/v1/demo/join",headers=shop,json=used).status_code==409
    other,_=guest("business")
    before=c.get("/api/v1/pulse",headers=isolated).json()["revision"]
    assert c.post("/api/v1/continuity/renew",headers=isolated,json={"enabled":True}).status_code==200
    assert before!=c.get("/api/v1/pulse",headers=isolated).json()["revision"]
    reset=c.post(start,headers=isolated,json={"reset":True})
    assert reset.status_code==200 and reset.json()["generation"]!=generation
    assert c.get("/api/v1/snapshot",headers=isolated).status_code==409
    assert c.get("/api/v1/snapshot",headers=other).status_code==409
    del other["X-Finsight-Demo"]
    assert c.get("/api/v1/snapshot",headers=other).status_code==200
    print("Shared QR reconciled, replay, guest exit and host reset checked")
    isolated["X-Finsight-Demo"]=reset.json()["generation"]
    assert c.post("/api/v1/demo/clear",headers=private).status_code==409
    assert c.post("/api/v1/demo/clear",headers=isolated).status_code==200
    assert c.get("/api/v1/snapshot",headers=isolated).status_code==409
    assert not c.get("/api/v1/snapshot",headers=private).json()["transactions"]
    other_token=c.post("/api/v1/auth/login",json=login,headers=native).json()["access"]
    extra={**native,"Authorization":"Bearer "+other_token}
    def trust(h,action):
        return c.post("/api/v1/auth/trust",headers=h,json=dict(action=action,label="Test phone",password=login["password"]))
    assert trust(extra,"trust").status_code==200
    assert trust(private,"endUnknown").status_code==200
    assert c.get("/api/v1/release").json()["androidBuild"]==c.get("/api/v1/pulse",headers=private).json()["androidBuild"]
    active=c.get("/api/v1/auth/sessions",headers=private).json()["items"]
    assert any(i.get("trusted")=="Test phone" for i in active)
    assert trust(extra,"forget").status_code==200
    key=next(i["key"] for i in active if not i["current"])
    assert c.post("/api/v1/auth/sessions/end",headers=private,json=dict(key=key)).status_code==200
    assert c.get("/api/v1/pulse",headers=extra).status_code==401
    def make_code():
        return c.post("/api/v1/auth/recovery-code",headers=private,json={"password":login["password"]}).json()["code"]
    old=make_code()
    import base64,time
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.twofactor.totp import TOTP
    def factor(action,**args):
        return c.post("/api/v1/auth/factor",headers=private,json=dict(password=login["password"],action=action,**args))
    secret=base64.b32decode(factor("begin").json()["key"])
    gen=TOTP(secret,6,hashes.SHA1(),30)
    one=gen.generate(int(time.time())-30).decode()
    assert factor("enable",code=one).status_code==200
    assert c.post("/api/v1/auth/login",headers=native,json=login).status_code==409
    otp=gen.generate(int(time.time())).decode()
    assert c.post("/api/v1/auth/login",headers=native,json=dict(login,code=otp)).status_code==200
    assert c.post("/api/v1/auth/login",headers=native,json=dict(login,code=otp)).status_code==409
    assert c.post("/api/v1/auth/recovery-code",headers=private,json=dict(password=login["password"])).status_code==409
    assert c.get("/api/v1/auth/factor",headers=private).json()["recoveryAvailable"] is True
    fresh=gen.generate(int(time.time())+30).decode()
    code=c.post("/api/v1/auth/recovery-code",headers=private,json=dict(password=login["password"],code=fresh)).json()["code"]
    assert code!=old
    print("Authenticator challenge, protected recovery code rotation and replay checks passed")
    replacement=secrets.token_hex(21)
    def recover(key):
        return c.post("/api/v1/auth/recover",headers=native,json=dict(email=login["email"],code=key,new_password=replacement)).status_code
    assert recover(old)==401 and recover(code)==200 and recover(code)==401
    assert c.get("/api/v1/pulse",headers=private).status_code==401
    assert c.post("/api/v1/auth/login",headers=native,json=dict(login,password=replacement)).status_code==200
    print("Session revocation, recovery, rotation and replay checked")
    signed=c.post("/api/v1/auth/login",json=dict(login,password=replacement),headers=native).json()
    restored_headers={**native,"Authorization":"Bearer "+signed["access"]}
    assert c.get("/api/v1/auth/factor",headers=restored_headers).json()["recoveryAvailable"] is False
    before_change=c.post("/api/v1/auth/recovery-code",headers=restored_headers,json={"password":replacement}).json()["code"]
    updated=dict(login,email="changed@example.com",password=replacement)
    assert c.post("/api/v1/auth/change-email",headers=restored_headers,json=updated).status_code==200
    assert c.get("/api/v1/pulse",headers=restored_headers).status_code==401
    assert c.post("/api/v1/auth/recover",headers=native,json=dict(email=updated["email"],code=before_change,new_password=secrets.token_hex(20))).status_code==401
    signed=c.post("/api/v1/auth/login",json=updated,headers=native).json()
    restored_headers={**native,"Authorization":"Bearer "+signed["access"]}
    assert c.post("/api/v1/auth/recovery-code",headers=restored_headers,json={"password":replacement}).status_code==200
    assert c.get("/api/v1/auth/factor",headers=restored_headers).json()["recoveryAvailable"] is True
    from app import market
    from datetime import datetime,timezone
    market.quote=lambda:dict(status="recent",price=800000,asOf=datetime.now(timezone.utc))
    for _ in range(2):
        assert c.get("/api/v1/market/gold",headers=restored_headers).status_code==200
    observed=c.get("/api/v1/continuity/gold",headers=restored_headers).json()["prices"]
    assert len(observed)==1 and observed[0]["price"]==800000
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
python backup_watch.py run fsphones_cloud "$tmp/archives"
python backup_watch.py run fsphones_cloud "$tmp/archives"
python backup_watch.py status fsphones_cloud "$tmp/archives"
archives=("$tmp/archives/"*.dump)
test "${#archives[@]}" = 1
archive=${archives[0]}
restored=$(python backup.py restore "$archive")
[[ $restored =~ ^fs_restore_[0-9a-f]{32}$ ]]
for table in users profiles phone_demo.gold_daily; do
  expected=$(psql -XAt -d fsphones_cloud -c "SELECT count(*) FROM $table")
  test "$expected" -gt 0
  test "$(psql -XAt -d "$restored" -c "SELECT count(*) FROM $table")" = "$expected"
done
test "$(psql -XAt -d fsphones_cloud -c 'SELECT count(*) FROM phone_demo.recovery')" = 1
for table in sessions phone_demo.recovery phone_demo.invites; do
  test "$(psql -XAt -d "$restored" -c "SELECT count(*) FROM $table")" = 0
done
echo 'Restore verified with accounts and observed prices preserved, sessions and recovery codes invalidated'
printf 'test-corruption' >> "$archive"
if python backup_watch.py status fsphones_cloud "$tmp/archives"; then exit 1; fi
echo 'Altered disposable archive detected'
