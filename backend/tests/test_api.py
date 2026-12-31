import base64
import io
import secrets
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta

import jwt
import pytest
from fastapi.testclient import TestClient
from PIL import Image
from sqlalchemy import select

from app.auth import secret
from app.database import engine
from app.main import app
from app.models import users


def client():
    return TestClient(
        app, base_url="https://testserver/api/v1/", headers={"x-client": "native"}
    )


def ok(r):
    assert r.is_success, (r.request.url.path, r.status_code, r.text[:120])
    return r.json()


def register(c):
    credentials = dict(
        email=secrets.token_hex(9) + "@example.com", password=secrets.token_urlsafe(24)
    )
    ok(c.post("auth/register", json=dict(**credentials, name="Fixture")))
    return credentials


def login(c, credentials):
    t = ok(c.post("auth/login", json=credentials))
    c.headers["authorization"] = "Bearer " + t["access"]
    return t


@pytest.fixture
def user():
    c = client()
    cred = register(c)
    login(c, cred)
    return c, cred


def test_auth(user):
    c, cred = user
    assert c.post("auth/register", json=dict(**cred, name="Fixture")).status_code == 409
    assert (
        c.post("auth/login", json=dict(cred, password=secrets.token_hex())).status_code
        == 401
    )
    t = login(c, cred)
    assert "password_hash" not in str(t)
    with engine.connect() as conn:
        assert conn.scalar(
            select(users.c.password_hash).where(users.c.email == cred["email"])
        ).startswith("$argon2id$")
    data = jwt.decode(t["access"], secret, algorithms=["HS256"])
    data["exp"] = 0
    assert (
        c.get(
            "auth/me",
            headers={
                "Authorization": "Bearer " + jwt.encode(data, secret, algorithm="HS256")
            },
        ).status_code
        == 401
    )
    r = {"refresh": t["refresh"]}
    new = ok(c.post("auth/refresh", json=r))
    assert c.post("auth/refresh", json=r).status_code == 401
    ok(c.post("auth/logout"))
    assert c.get("auth/me").status_code == 401
    assert c.post("auth/refresh", json={"refresh": new["refresh"]}).status_code == 401
    login(c, cred)
    ok(
        c.post(
            "auth/change-password",
            json={"password": cred["password"], "new_password": secrets.token_hex()},
        )
    )
    assert c.get("snapshot").status_code == 401
    assert client().get("accounts").status_code == 401


def account(c, name="Bank", opening=0):
    return ok(c.post("accounts", json=dict(name=name, opening=opening)))["id"]


def date(days=0):
    return (datetime.now(UTC) + timedelta(days=days)).isoformat()


def entry(c, a, amount, kind="expense", **extra):
    return ok(
        c.post(
            "transactions",
            json=dict(
                account=a,
                amount=amount,
                kind=kind,
                date=date(),
                category="Other",
                description="Fixture",
                **extra,
            ),
        )
    )


def balance(c, a):
    return ok(c.get("accounts/" + a))["balance"]


def test_workflow(user):
    c, cred = user
    a = account(c)
    entry(c, a, 100000, "income")
    e = entry(c, a, 15000)
    assert balance(c, a) == 85000
    b = ok(c.post("budgets", json=dict(amount=50000, allocations={"Other": 30000})))[
        "id"
    ]
    assert ok(c.get(f"budgets/{b}/summary"))["spent"] == 15000
    bill = ok(
        c.post(
            "bills",
            json=dict(name="Gas", amount=2000, frequency="monthly", due=date(1)),
        )
    )["id"]
    for i in range(2):
        ok(c.post(f"bills/{bill}/pay", json=dict(account=a, id="gas")))
    assert (
        c.post(f"bills/{bill}/pay", json=dict(account=a, id="again")).status_code == 409
    )
    assert len(ok(c.get("bills/upcoming"))) == 1
    g = ok(c.post("goals", json=dict(name="Travel", target=10000, deadline=date(12))))[
        "id"
    ]
    ok(c.post(f"goals/{g}/contribute", json={"amount": 3000}))
    assert balance(c, a) == 83000
    payload = dict(
        id="cafe", account=a, amount=1000, recipient="Cafe", description="Tea"
    )
    ok(c.post("payments", json=payload))

    def confirm(_):
        with client() as d:
            return ok(
                d.post(
                    "payments/cafe/confirm",
                    headers={"authorization": c.headers["authorization"]},
                )
            )["entry"]

    with ThreadPoolExecutor(4) as pool:
        assert len(set(pool.map(confirm, range(4)))) == 1
    assert balance(c, a) == 82000
    for key, action in [("abort", "cancel"), ("large", "confirm")]:
        ok(c.post("payments", json=dict(payload, id=key, amount=999999)))
        ok(c.post(f"payments/{key}/{action}"))
    ok(c.post("auth/logout"))
    login(c, cred)
    assert balance(c, a) == 82000
    assert ok(c.get("snapshot"))["goals"][0]["saved"] == 3000
    d = client()
    login(d, register(d))
    for path in [
        "accounts/" + a,
        "transactions/" + e["id"],
        "goals/" + g,
        "bills/" + bill,
        "budgets/" + b,
        "payments/cafe",
    ]:
        assert d.get(path).status_code == 404
    assert not ok(d.get("snapshot"))["accounts"]


def test_rollback(user):
    c, _ = user
    a = account(c, opening=5000)
    b = account(c, "Other")
    e = entry(c, a, 500)
    key = e["id"]
    edit = dict(
        account="missing",
        kind="expense",
        amount=700,
        date=date(),
        category="Housing",
        description="Rent",
        revision=0,
    )
    assert c.put("transactions/" + key, json=edit).status_code == 404
    assert balance(c, a) == 4500
    ok(c.put("transactions/" + key, json=dict(edit, account=a)))
    entry(c, a, 200, "refund", expense=key)
    assert c.post("transactions/" + key + "/reverse?revision=1").status_code == 409
    entry(c, a, 100, "transfer", destination=b)
    entry(c, a, 500, status="pending")
    assert balance(c, b) == 100 and balance(c, a) == 4400
    assert c.post("transactions", json=dict(edit, amount=0.7)).status_code == 422
    assert c.post("accounts", json={"name": "Bank"}).status_code == 409
    assert len(ok(c.get("transactions?kind=expense&limit=1"))) == 1


def test_document(user):
    c, _ = user
    p = dict(
        provider="Test",
        kind="Car",
        number=secrets.token_hex(),
        premium=100,
        coverage=1000,
        start=date(),
        renewal=date(1),
        expiry=date(2),
    )
    row = ok(c.post("insurance", json=p))
    assert p["number"] not in str(row)
    path = "insurance/" + row["id"] + "/document"
    assert c.post(path, files={"file": ("x", b"fake", "image/png")}).status_code == 422
    img = io.BytesIO()
    Image.new("RGB", (4, 4)).save(img, "PNG")
    ok(c.post(path, files={"file": ("../../x", img.getvalue(), "image/png")}))
    assert c.get(path).content.startswith(b"\x89PNG")
    snapshot = ok(c.get("snapshot"))
    assert snapshot["attachments"] == [row["id"]] and "images" not in snapshot
    other = client()
    login(other, register(other))
    assert other.get(path).status_code == 404


def test_web_rotation():
    c = client()
    del c.headers["x-client"]
    credentials = register(c)
    assert c.post("auth/refresh", json={}).status_code == 204
    session = login(c, credentials)
    assert session["refresh"] is None
    original = c.cookies["fin_refresh"]
    assert ok(c.post("auth/refresh", json={}))["refresh"] is None
    assert c.cookies["fin_refresh"] != original
    ok(c.post("auth/logout"))
    assert "fin_refresh" not in c.cookies


def test_recurring_review_and_reversal(user):
    c, _ = user
    a = account(c, opening=8000)
    b = ok(
        c.post(
            "bills", json=dict(name="Gas", due=date(), frequency="monthly", amount=1000)
        )
    )["id"]
    for i in range(2):
        p = dict(
            account=a,
            id=f"p{i}",
            recipient="Gas",
            description="Gas",
            amount=1000,
            bill=b + "+" * i,
        )
        ok(c.post("payments", json=p))
        receipt = ok(c.post(f"payments/p{i}/confirm"))
        assert receipt["entry"]
    assert balance(c, a) == 6000
    ok(c.post("transactions/" + receipt["entry"] + "/reverse?revision=0"))
    assert balance(c, a) == 7000
    assert ok(c.get("payments/p1"))["status"] == "reversed"
    assert len(ok(c.get("bills/upcoming"))) == 2


def test_management_and_validation(user):
    c, _ = user
    a = account(c)
    other = account(c, "Spare")
    ok(c.put("accounts/" + other, json={"name": "Cash"}))
    ok(c.post("accounts/" + other + "/archive"))
    body = dict(name="Books", target=1000, deadline=date(12))
    goal = ok(c.post("goals", json=body))["id"]
    ok(c.put("goals/" + goal, json=dict(body, target=1500)))
    assert (
        c.post("goals/" + goal + "/contribute", json={"amount": 500}).status_code == 409
    )
    ok(c.post("goals/" + goal + "/archive"))
    b = ok(c.post("budgets", json={"amount": 1000}))["id"]
    ok(c.put("budgets/" + b, json={"amount": 1500, "allocations": {"Other": 200}}))
    assert ok(c.get("budgets/" + b))["allocations"] == {"Other": 200}
    ok(c.post("budgets/" + b + "/archive"))
    e = dict(
        account=a,
        amount=100,
        kind="expense",
        description="Sample",
        merchant="Test",
        category="Other",
        date=date(),
        id="once",
    )
    for _ in range(2):
        ok(c.post("transactions", json=e))
    assert balance(c, a) == -100
    assert c.post("transactions", json=dict(e, amount=1.5)).status_code == 422
    assert c.post("transactions", json=dict(e, uid="foreign")).status_code == 422
    assert len(ok(c.get("transactions?merchant=est&account=" + a))) == 1
    assert not ok(c.get("transactions?offset=1"))
    assert (
        c.post(
            "transactions",
            json=dict(
                e, id="refund", kind="refund", expense="once", amount=101, date=date()
            ),
        ).status_code
        == 409
    )
    assert (
        c.post(
            "insurance",
            json=dict(
                provider="Test",
                number="sample",
                kind="Test",
                premium=100,
                coverage=200,
                start=date(),
                renewal=date(1),
                expiry=date(3),
                image="invalid",
            ),
        ).status_code
        == 409
    )
    assert not ok(c.get("insurance"))


def test_intelligence_lifecycle(user):
    from app.ledger import shift, zone

    c, _ = user
    route = "analytics/overview"
    assert client().get(route).status_code == 401
    assert ok(c.get(route))["health"]["score"] is None
    assert c.get(route + "?period=custom").status_code == 422
    a = account(c)
    b = account(c, "Wallet")
    first = datetime.now(zone).replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    for i in range(1, 4):
        for day, amount, kind in [
            (1, 100000, "income"),
            (4, 2000, "expense"),
            (16, 1000, "expense"),
            (30, 5000, "expense"),
        ]:
            ok(
                c.post(
                    "transactions",
                    json=dict(
                        account=a,
                        kind=kind,
                        amount=amount,
                        date=shift(first, -i, day).isoformat(),
                        category="Shopping",
                        merchant="Cafe",
                        description="Fixture",
                    ),
                )
            )
    entry(c, a, 100000, "income")
    e = entry(c, a, 30000, merchant="Market")
    entry(c, a, 1000, "refund", expense=e["id"])
    entry(c, a, 100, "transfer", destination=b)
    entry(c, a, 2000, status="pending")
    entry(c, a, 2000, status="failed")
    x = entry(c, a, 5000)
    ok(c.post("transactions/" + x["id"] + "/reverse?revision=0"))
    ok(c.post("budgets", json=dict(amount=25000, allocations={"Other": 20000})))
    r = ok(c.get(route))
    assert (
        r["summary"]["expenses"]
        == 29000
        == sum(v["value"] for v in r["categories"])
        == sum(v["value"] for v in r["merchants"])
    )
    assert r["merchants"][0]["label"] == "Market"
    assert r["forecast"]["history"][0]["expenses"] == 8000
    assert r["health"] == ok(c.get(route))["health"]
    alert = next(i for i in r["insights"] if i["level"] == "critical")
    path = "intelligence/insights/" + alert["id"]
    ok(c.post(path + "/save"))
    assert len(ok(c.get("intelligence/saved"))) == 1
    other = client()
    login(other, register(other))
    assert not ok(other.get(route))["summary"]["count"]
    assert not ok(other.get("intelligence/saved"))
    assert other.post(path + "/dismiss").status_code == 404
    ok(c.post(path + "/dismiss"))
    assert alert["id"] not in str(ok(c.get("intelligence/insights")))
    before = ok(c.get("snapshot"))
    for kind in [
        "purchase",
        "recurring",
        "commitment",
        "savings",
        "income_gain",
        "income_loss",
        "unexpected",
    ]:
        assert (
            ok(c.post("what-if/simulate", json=dict(kind=kind, amount=123)))["values"][
                "Balance now"
            ]
            == r["balance"]
        )
    assert ok(c.get("snapshot")) == before
    assert (
        "290.00"
        in ok(c.post("coach/query", json={"question": "How much did I spend?"}))[
            "answer"
        ]
    )
    entry(c, a, 100)
    assert ok(c.get(route))["summary"]["expenses"] == 29100
    for period in ["week", "quarter", "year"]:
        assert ok(c.get(route + "?period=" + period))["summary"]["expenses"] >= 29100


def test_evaluation_and_local_coach(user, monkeypatch):
    import httpx

    from app.intelligence.local import LocalCoach, Plan
    from app.ledger import shift, zone

    c, _ = user
    assert client().get("analytics/backtest").status_code == 401
    a = account(c)
    for i in range(1, 5):
        ok(
            c.post(
                "transactions",
                json=dict(
                    account=a,
                    amount=100,
                    date=shift(datetime.now(zone), -i, 2).isoformat(),
                    kind="expense",
                    merchant="Cafe",
                    category="Food",
                    description="Meal",
                ),
            )
        )
    assert ok(c.get("analytics/backtest"))["folds"][0]["actual"] == 100
    other = client()
    login(other, register(other))
    assert not ok(other.get("analytics/backtest"))["folds"]
    calls = []

    def post(self, url, json):
        calls.append(json)
        assert url == "http://127.0.0.1:11434/api/chat"
        assert "98765" not in str(json) and "Cafe" not in str(json)
        return httpx.Response(
            200,
            request=httpx.Request("POST", url),
            json={
                "message": {
                    "content": Plan(
                        topic="budget", perspective="why", follow_up="bills"
                    ).model_dump_json()
                }
            },
        )

    monkeypatch.setattr(httpx.Client, "post", post)

    # TestClient inherits httpx.Client, so issue requests via request().
    def ask(**kwargs):
        return c.request(
            "POST", "coach/query", json={"question": "Why 98765?", **kwargs}
        )

    plain = ok(ask())
    assert not calls
    assert ask(local_ai="true").status_code == 422
    reply = ok(ask(local_ai=True, previous="forecast"))
    assert len(calls) == 1 and reply["topic"] == "forecast" and reply["follow_up"]

    projected = ok(ask(local_ai=True, question="What is my likely spending next month?"))
    assert projected["topic"] == "forecast"

    def offline(*args):
        raise httpx.ReadTimeout("timeout")

    monkeypatch.setattr(LocalCoach, "plan", offline)
    fallback = ok(ask(local_ai=True))
    assert fallback["answer"] == plain["answer"] and "unavailable" in fallback["source"]


def test_invalid_ollama_output(user, monkeypatch):
    import httpx

    def invalid(self, url, json):
        return httpx.Response(
            200,
            request=httpx.Request("POST", url),
            json={
                "message": {
                    "content": '{"topic":"budget","perspective":"next","follow_up":"health","answer":"fabricated"}'
                }
            },
        )

    monkeypatch.setattr(httpx.Client, "post", invalid)
    c, _ = user
    reply = ok(
        c.request(
            "POST",
            "coach/query",
            json={"question": "What budget remains?", "local_ai": True},
        )
    )
    assert reply["answer"] == "No budget set."
    assert "unavailable" in reply["source"]


def test_history_and_details(user, monkeypatch):
    from app.intelligence import history
    from app.ledger import shift, zone

    c, _ = user
    path = "analytics/history"
    assert client().get(path).status_code == 401
    assert c.post(path).status_code == 409
    a = account(c)
    first = datetime.now(zone).replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    for i in range(1, 4):
        ok(
            c.post(
                "transactions",
                json=dict(
                    account=a,
                    kind="expense",
                    amount=100,
                    date=shift(first, -i, 1).isoformat(),
                    category="Shopping",
                    merchant="Store",
                    description="Fixture",
                ),
            )
        )
    for i in range(11):
        e = entry(c, a, 100 + i, merchant="Cafe")
    entry(c, a, 10, "refund", expense=e["id"])
    entry(c, a, 999, status="pending")
    entry(c, a, 5000, "income")
    ok(
        c.post(
            "bills",
            json=dict(name="Phone", amount=500, due=shift(first, 0, 28).isoformat()),
        )
    )
    assert ok(c.post(path))["created"]
    saved = ok(c.get(path))["items"][0]
    assert saved["actual"] is None and saved["bills"] == 500
    assert saved["spent"] == 1145 and saved["estimate"]["value"] == 1645
    assert saved["score"] is not None
    entry(c, a, 120)
    assert not ok(c.post(path))["created"]
    assert ok(c.get(path))["items"] == [saved]
    today = datetime.now(zone).date()
    detail = f"analytics/entries?start={today}&end={today}"
    assert c.get(detail + "&page=-1").status_code == 422
    one = ok(c.get(detail))
    two = ok(c.get(detail + "&page=1"))
    assert one["more"] and not two["more"] and len(two["items"]) == 4
    assert len({r["amount"] for r in one["items"] + two["items"]}) == 14
    assert not ok(c.get(detail + "&category=Housing"))["items"]
    other = client()
    login(other, register(other))
    assert not ok(other.get(path))["items"] and not ok(other.get(detail))["items"]
    monkeypatch.setattr(history, "now", lambda: shift(first, 1, 1))
    closed = ok(c.get(path))["items"][0]
    assert closed["actual"] == 1265 and closed["error"] == 380 and not closed["inside"]
    entry(c, a, 380)
    assert ok(c.get(path))["items"][0]["inside"]


def test_saved_performance_and_retention(user, monkeypatch):
    from app.intelligence import history
    from app.ledger import shift, zone

    c, _ = user
    a = account(c)
    first = datetime.now(zone).replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    path = "analytics/history"
    for i in range(16, 0, -1):
        for day, amount in [(1, 100), (22, i * 100)]:
            ok(
                c.post(
                    "transactions",
                    json=dict(
                        account=a,
                        kind="expense",
                        amount=amount,
                        date=shift(first, -i, day).isoformat(),
                        category="Shopping",
                        merchant="Store",
                        description="Fixture",
                    ),
                )
            )

    def save(i, day):
        monkeypatch.setattr(history, "now", lambda: shift(first, -i, day))
        assert ok(c.post(path))["created"]

    save(13, 15)
    save(12, 15)
    save(2, 15)
    save(1, 15)
    save(1, 25)
    save(0, 1)
    result = ok(c.get(path))
    p = result["performance"]
    assert len(p["months"]) == 3 and p["coverage"] == 0
    assert p["mae"] == p["rmse"] == p["bias"] == 200
    assert p["months"][0]["day"] == shift(first, -1, 15).date().isoformat()

    def remove(client, day, before=False, confirm=True):
        return client.post(
            path + "/remove", json=dict(day=day, before=before, confirm=confirm)
        )

    other = client()
    login(other, register(other))
    cutoff = result["cutoff"]
    assert ok(remove(other, cutoff, True))["removed"] == 0
    assert remove(c, cutoff, True, False).status_code == 422
    assert remove(c, first.date().isoformat(), True).status_code == 422
    assert ok(remove(c, cutoff, True))["removed"] == 1
    assert ok(c.get(path))["performance"] == p
    day = p["months"][0]["day"]
    assert ok(remove(other, day))["removed"] == 0
    assert ok(remove(c, day))["removed"] == 1
    assert ok(remove(c, day))["removed"] == 0
    after = ok(c.get(path))["performance"]
    assert after["months"][0]["error"] == 0 and after["coverage"] == 3333


def test_work_profiles(user):
    from app.ledger import shift, zone

    c, _ = user
    other = client()
    cred = register(other)
    login(other, cred)
    day = datetime.now(zone).date()

    def add(profile, key, kind, amount, sale=None, owner=c, when=day):
        return owner.post(
            f"work/{profile}/entries",
            json=dict(
                id=key,
                kind=kind,
                amount=amount,
                day=when.isoformat(),
                sale=sale,
                label="Fixture",
            ),
        )

    def read(profile, owner=c):
        return ok(owner.get(f"work/{profile}"))

    assert client().get("work/business").status_code == 401
    assert c.get("work/personal").status_code == 422
    assert add("business", "bad", "sale", 1).status_code == 409
    assert add("business", "bad", "receipt", 1.5).status_code == 422
    ok(add("business", "invoice", "receipt", 12345))
    ok(add("business", "invoice", "receipt", 12345))
    assert add("business", "invoice", "receipt", 9999).status_code == 409
    ok(add("business", "rent", "payment", 345))
    ok(add("freelancer", "job", "receipt", 7700, when=shift(day, -1, 1)))
    ok(add("freelancer", "tool", "expense", 1200))
    ok(add("merchant", "sale", "sale", 500))
    assert add("merchant", "foreign", "refund", 10, "sale", other).status_code == 404
    assert add("merchant", "invalid", "refund", 10, "job").status_code == 409
    assert (
        add(
            "merchant", "early", "refund", 10, "sale", when=shift(day, -1, 1)
        ).status_code
        == 409
    )
    ok(add("merchant", "return", "refund", 200, "sale"))
    assert add("merchant", "over", "refund", 301, "sale").status_code == 409
    assert read("merchant")["daily"] == 300
    assert read("freelancer")["months"][1]["incoming"] == 7700
    assert read("freelancer")["months"][0]["net"] == -1200
    assert read("business")["months"][0]["net"] == 12000
    assert ok(c.get("analytics/overview"))["summary"]["count"] == 0
    for i, p in enumerate(["business", "freelancer", "merchant"], 1):
        ok(c.post(f"work/{p}/target", json={"amount": 100 * i}))
        assert not read(p, other)["entries"]
        assert read(p, other)["target"] is None
    assert read("business")["target"] == 100
    assert not read("business", other)["shared"]
    ok(c.post("work/business/viewer", json={"email": cred["email"]}))
    assert read("business", other)["shared"] == [dict(name="Fixture", net=12000)]
    assert not read("freelancer", other)["shared"]
    assert not read("business", other)["entries"]
    ok(c.post("work/business/viewer", json={"email": None}))
    assert not read("business", other)["shared"]


def test_release_isolation_and_erasure(user, tmp_path, monkeypatch):
    monkeypatch.setenv("ERASURE_DIR", str(tmp_path))
    from app.ledger import zone
    from app.models import metadata

    c, credentials = user
    uid = ok(c.get("auth/me"))["id"]
    alt = client()
    login(alt, credentials)
    other = client()
    login(other, register(other))
    ok(other.post("work/business/viewer", json={"email": credentials["email"]}))
    assert ok(c.get("work/business"))["shared"]
    a = account(c)
    entry(c, a, 250)
    entry(c, a, 300, "income")
    day = datetime.now(zone).date().isoformat()
    ok(
        c.post(
            "work/merchant/entries",
            json=dict(id="shop", day=day, amount=250, kind="sale", label="Store"),
        )
    )
    ok(
        c.post(
            "work/merchant/entries",
            json=dict(
                id="ret",
                day=day,
                amount=150,
                kind="refund",
                sale="shop",
                label="Return",
            ),
        )
    )
    body = dict(password=credentials["password"], confirmation="DELETE")
    assert c.post("auth/erase", json={**body, "confirmation": "no"}).status_code == 422
    assert (
        c.post("auth/erase", json={**body, "password": "wrong-password"}).status_code
        == 409
    )
    assert ok(c.get("auth/me"))["id"] == uid
    ok(c.post("auth/erase", json=body))
    assert (tmp_path / (uid + ".erase")).exists()
    assert alt.get("auth/me").status_code == 401
    assert c.get("snapshot").status_code == 401
    assert ok(other.get("work/business"))["viewer"] is None
    with engine.connect() as db:
        for table in metadata.tables.values():
            key = table.c.uid if "uid" in table.c else table.c.id
            assert db.execute(select(key).where(key == uid)).first() is None


def test_large_history_pages(user):
    from time import perf_counter

    from app.ledger import zone
    from app.models import accounts, transactions, work_entries

    c, _ = user
    uid = ok(c.get("auth/me"))["id"]
    a = account(c)
    day = datetime.now(zone)
    n = 10000
    with engine.begin() as db:
        db.execute(
            work_entries.insert(),
            [
                dict(
                    uid=uid,
                    id=str(i),
                    amount=100,
                    posted=day,
                    profile="merchant",
                    kind="sale",
                    label="Store",
                )
                for i in range(n)
            ],
        )
        db.execute(
            transactions.insert(),
            [
                dict(
                    uid=uid,
                    id=str(i),
                    account=a,
                    kind="income",
                    amount=100,
                    description="Fixture",
                    merchant="Fixture",
                    category="Salary",
                    source="manual",
                    date=day,
                )
                for i in range(405)
            ],
        )
        db.execute(accounts.update().where(accounts.c.uid == uid).values(balance=40500))
    start = perf_counter()
    response = c.get("work/merchant")
    elapsed = perf_counter() - start
    first = ok(response)
    last = ok(c.get("work/merchant?page=499"))
    assert first["more"] and not last["more"]
    assert first["daily"] == last["daily"] == n * 100
    assert len(first["entries"]) == len(last["entries"]) == 20
    assert not {e["id"] for e in first["entries"]}.intersection(
        e["id"] for e in last["entries"]
    )
    print(f"10k profile {elapsed * 1000:.1f} ms {len(response.content)} bytes")
    pages = [
        ok(c.get(path))
        for path in [
            "snapshot",
            "snapshot/history?offset=200",
            "snapshot/history?offset=400",
        ]
    ]
    assert len({p["version"] for p in pages}) == 1
    assert [len(p["transactions"]) for p in pages] == [200, 200, 5]
    assert len({r["id"] for p in pages for r in p["transactions"]}) == 405
    assert not pages[-1]["more"]
    dashboard = ok(c.get("snapshot?compact=true"))
    assert len(dashboard["transactions"]) == 10
    assert dashboard["summary"]["income"] == 40500
    version = dashboard["version"]

    def search(**kwargs):
        return ok(c.post("history/search", json=dict(version=version, **kwargs)))

    page = search(term="fiXTure")
    assert len(page["transactions"]) == 20 and page["more"]
    assert page["total"] == 405
    expected = sorted(str(i) for i in range(405))
    for oldest in (False, True):
        ordered = expected[::-1] if oldest else expected
        for offset in (0, 192, 193, 386, 400, 405, 420):
            result = search(term="fixture", offset=offset, oldest=oldest)
            assert [r["id"] for r in result["transactions"]] == ordered[
                offset : offset + 20
            ]
            assert result["more"] == (offset + 20 < 405)
    assert search(term="absent")["total"] == 0
    assert search(term="Bank", offset=400)["transactions"] == pages[-1]["transactions"]
    assert not search(term="%")["transactions"]
    assert not search(start=(day + timedelta(days=1)).isoformat())["transactions"]
    assert not search(end=day.isoformat())["transactions"]
    assert search(oldest=True)["transactions"][0]["id"] == "99"
    other = client()
    login(other, register(other))
    assert other.post("history/search", json=dict(version=version)).status_code == 409
    b = account(c, "Cash")
    entry(c, a, 100, "transfer", destination=b)
    assert c.post("history/search", json=dict(version=version)).status_code == 409
    expense = entry(c, a, 500)
    entry(c, a, 200, "refund", expense=expense["id"])
    for _ in range(3):
        entry(c, a, 10)
    dashboard = ok(c.get("snapshot?compact=true"))
    version = dashboard["version"]
    assert dashboard["summary"]["balances"] == {a: 40070, b: 100}
    assert dashboard["summary"]["months"][-1]["Other"] == 330
    assert dashboard["summary"]["unusual"] == "Fixture"
    assert len(search(account=b)["transactions"]) == 1
    bill = ok(c.post("bills", json=dict(name="Gas", amount=200, due=date())))["id"]
    ok(c.post(f"bills/{bill}/pay", json=dict(account=a, id="paid-gas")))
    assert ok(c.get("snapshot?compact=true"))["summary"]["paid"] == [bill]
    reversed_row = entry(c, a, 3000)
    ok(c.post(f"transactions/{reversed_row['id']}/reverse?revision=0"))
    assert ok(c.get("snapshot?compact=true"))["summary"]["balances"][a] == 39870
    with engine.begin() as db:
        db.execute(accounts.update().where(accounts.c.uid == uid).values(balance=0))
    assert c.get("snapshot?compact=true").status_code == 409
    with engine.begin() as db:
        db.execute(
            transactions.update()
            .where(transactions.c.uid == uid, transactions.c.kind == "refund")
            .values(amount=501)
        )
    assert c.get("snapshot?compact=true").json()["detail"] == "Invalid refund history"


def test_limits(monkeypatch):
    import app.main as main
    from app.limits import Windows

    windows = Windows()
    assert windows.allow("one", 1, lambda: 0)
    assert not windows.allow("one", 1, lambda: 59)
    assert windows.allow("one", 1, lambda: 60)
    monkeypatch.setattr(main, "windows", windows)
    c = client()
    for _ in range(5):
        assert c.post("auth/erase", json={}).status_code == 401
    assert c.post("auth/erase", json={}).status_code == 429
    assert c.get("auth/me").status_code == 401


def test_paged_payments_and_reopened_schedule(user):
    c, _ = user
    a = account(c, opening=100000)

    def snapshot():
        return ok(c.get("snapshot?compact=true&paged=true"))

    def page(version, **params):
        return ok(c.get("history/payments", params=dict(version=version, **params)))

    bill = ok(
        c.post(
            "bills",
            json=dict(name="Power", amount=500, frequency="monthly", due=date(-40)),
        )
    )["id"]
    payment = dict(
        account=a,
        amount=500,
        recipient="Power",
        description="Power",
        bill=bill,
        id="first",
    )
    ok(c.post("payments", json=payment))
    before = snapshot()
    assert before["payments"][0]["id"] == "first"
    lean = ok(c.get("snapshot?compact=true&paged=true&lean=true"))
    assert not lean["payments"]
    assert lean["bills"][0]["pending_id"] == "first"
    assert "uid" not in lean["bills"][0]
    assert ok(c.get("payments/first/review"))["bill"] == bill
    settled = ok(c.post("payments/first/confirm"))
    assert (
        c.get(
            "history/payments", params={"version": before["payment_version"]}
        ).status_code
        == 409
    )
    second = bill + "+"
    ok(c.post(f"bills/{second}/pay", json=dict(account=a, id="next")))
    view = snapshot()
    assert [b["id"] for b in view["bills"]] == [bill + "++"]
    assert view["summary"]["paid"] == [] and not view["payments"]
    assert view["summary"]["balances"][a] == 99000
    assert len(ok(c.get("snapshot"))["payments"]) == 2
    prior = ok(c.get("analytics/overview"))["reserved"]
    ok(c.post(f"transactions/{settled['entry']}/reverse?revision=0"))
    reopened = ok(c.get("snapshot?paged=true&schedules=true"))
    assert reopened["schedule"]["reserved"] == prior + 500
    assert ok(c.get("analytics/overview"))["reserved"] == prior + 500
    for i in range(21):
        ok(
            c.post(
                "payments",
                json=dict(
                    account=a,
                    amount=100,
                    recipient="Cafe",
                    description="Tea",
                    id=f"order{i}",
                ),
            )
        )
    view = snapshot()
    assert not view["payments"]
    assert next(b for b in view["bills"] if b["id"] == bill)["has_successor"]
    assert view["summary"]["balances"][a] == 99500
    version = view["payment_version"]
    first = page(version)
    last = page(version, offset=20)
    assert (
        first["total"] == 23
        and len(first["payments"]) == 20
        and len(last["payments"]) == 3
    )
    assert len({p["id"] for p in first["payments"] + last["payments"]}) == 23
    assert last["payments"][0]["status"] == "pending"
    scheduled = page(version, bills_only=True)
    assert scheduled["total"] == 2
    assert {p["status"] for p in scheduled["payments"]} == {"successful", "reversed"}
    assert all(p["frequency"] == "monthly" and p["due"] for p in scheduled["payments"])
    other = client()
    login(other, register(other))
    empty = ok(other.get("snapshot?paged=true"))
    assert (
        ok(
            other.get("history/payments", params=dict(version=empty["payment_version"]))
        )["total"]
        == 0
    )
    assert other.get("payments/first/review").status_code == 404
    assert (
        c.get("history/payments", params=dict(version=version, offset=-1)).status_code
        == 409
    )
    ok(c.post("payments/order0/cancel"))
    assert ok(c.get("payments/order0/review"))["status"] == "cancelled"
    assert balance(c, a) == 99500


def test_grouped_month_boundaries_and_cross_month_refund(user):
    from app.ledger import period, shift

    c, _ = user
    a = account(c, opening=5000)
    start, _ = period()

    def post(at, amount, kind="expense", **extra):
        return ok(
            c.post(
                "transactions",
                json=dict(
                    date=at.isoformat(),
                    kind=kind,
                    account=a,
                    category="Other",
                    amount=amount,
                    description="Boundary",
                    **extra,
                ),
            )
        )

    # A paid schedule selects server reconciliation even for a short ledger.
    bill = ok(c.post("bills", json=dict(name="Gas", amount=100, due=date())))["id"]
    ok(c.post(f"bills/{bill}/pay", json=dict(account=a, id="gas")))
    original = post(shift(start, -3, 1) - timedelta(microseconds=1), 400)
    for i in range(3):
        post(shift(start, i - 3, 1), 100 + i)
    post(start - timedelta(microseconds=1), 50)
    post(start, 200, "refund", expense=original["id"])
    post(start, 250, "income")
    post(start, 100, "income")
    summary = ok(c.get("snapshot?compact=true&paged=true&lean=true"))["summary"]
    assert summary["income"] == 350
    assert [m["Other"] for m in summary["months"]] == [100, 101, 152, -200]
    assert summary["balances"][a] == 4697
    assert balance(c, a) == 4697


def test_schedule_pages_and_competing_reviews(user):
    c, cred = user
    other = client()
    login(other, cred)
    a = account(c, opening=100000)
    bill = dict(name="Power", amount=100, frequency="once", due=date())
    ids = sorted(ok(c.post("bills", json=bill))["id"] for _ in range(21))
    view = ok(c.get("snapshot?compact=true&paged=true&schedules=true"))
    summary = view["schedule"]
    assert summary["total"] == 21 and summary["reserved"] == 2100
    params = dict(version=summary["version"], offset=10)
    rows = ok(other.get("history/schedules", params=params))["bills"]
    assert [b["id"] for b in view["bills"] + rows] == ids[:20]
    key = ids[10]

    def compete(pair):
        session, order = pair
        return session.post(
            "payments",
            json=dict(
                id=order,
                account=a,
                amount=100,
                description="Power",
                recipient="Power",
                bill=key,
            ),
        )

    with ThreadPoolExecutor(2) as pool:
        results = list(pool.map(compete, [(c, "order1"), (other, "order2")]))
        winner, loser = sorted(results, key=lambda r: r.status_code)
        assert loser.status_code == 409
        order = ok(winner)["id"]
        assert c.put(f"bills/{key}", json=bill).status_code == 409
        assert c.get("history/schedules", params=params).status_code == 409
        settled = list(
            pool.map(lambda s: ok(s.post(f"payments/{order}/confirm")), [c, other])
        )
        assert settled[0]["entry"] == settled[1]["entry"]
    final = ok(c.get("snapshot?compact=true&paged=true&schedules=true"))
    assert final["summary"]["balances"][a] == 99900
    assert final["schedule"]["reserved"] == 2000


def test_private_planning_ledgers(user):
    c, _ = user

    def post(profile, key, kind, **values):
        return c.post(f"planner/{profile}", json=dict(id=key, kind=kind, **values))

    ok(post("personal", "g1", "buy", mg=1000, price=50001))
    ok(post("personal", "g1", "buy", mg=1000, price=50001))
    assert post("personal", "g2", "sell", mg=1001, price=80000).status_code == 409
    ok(post("personal", "g2", "sell", mg=500, price=80000))
    prices = ok(c.get("continuity/gold"))["prices"]
    assert [(r["kind"], r["price"]) for r in prices] == [
        ("sell", 80000),
        ("buy", 50001),
    ]
    gold = ok(c.get("planner/personal"))["gold"]
    assert (gold["cost"], gold["value"], gold["realised"]) == (25000, 40000, 14999)
    ok(post("business", "b1", "invoice", amount=200, name="Demo", due=date()[:10]))
    ok(post("business", "b2", "collect", parent="b1", amount=150))
    ok(post("business", "b2", "collect", parent="b1", amount=150))
    assert post("business", "b3", "collect", parent="b1", amount=51).status_code == 409
    assert (
        post("freelancer", "b3", "collect", parent="b1", amount=50).status_code == 409
    )
    assert len(ok(c.get("work/business"))["entries"]) == 1
    ok(post("merchant", "p", "product", units=3, name="Sample", cost=25))
    ok(post("merchant", "s", "sale", parent="p", units=2, price=50))
    assert (
        post("merchant", "t", "sale", parent="p", units=2, price=50).status_code == 409
    )
    product = ok(c.get("planner/merchant"))["items"][0]
    assert (
        product["units"] == 1 and product["paid"] == 100 and product["expenses"] == 50
    )
    ok(
        post(
            "freelancer",
            "f",
            "project",
            amount=300,
            hours=6,
            name="Sample",
            due=date()[:10],
        )
    )
    ok(post("freelancer", "e", "expense", amount=40, parent="f"))
    assert ok(c.get("planner/freelancer"))["items"][0]["expenses"] == 40
    other = client()
    login(other, register(other))
    assert not ok(other.get("planner/business"))["items"]
    assert (
        other.post(
            "planner/business",
            json=dict(id="z", kind="collect", parent="b1", amount=10),
        ).status_code
        == 404
    )


def test_schedule_controls_and_claims(user):
    c, _ = user
    bill = ok(
        c.post(
            "bills", json=dict(name="Power", amount=100, frequency="weekly", due=date())
        )
    )["id"]

    def action(name):
        return ok(c.post(f"schedule/{bill}/{name}"))

    action("pause")
    assert ok(c.get("snapshot?paged=true&schedules=true"))["schedule"]["reserved"] == 0
    action("resume")
    action("skip")
    assert ok(c.get("schedule/calendar"))["bills"][0]["id"] == bill + "+"
    bill += "+"
    action("end")
    assert not ok(c.get("schedule/calendar"))["bills"]
    policy = ok(
        c.post(
            "insurance",
            json=dict(
                provider="Test",
                kind="Car",
                number="FAKE123",
                premium=100,
                coverage=900,
                start=date(-1),
                renewal=date(1),
                expiry=date(2),
            ),
        )
    )["id"]
    for _ in range(2):
        ok(c.post(f"insurance/{policy}/premium"))
    assert len(ok(c.get("schedule/calendar"))["bills"]) == 1
    ok(
        c.post(
            f"insurance/{policy}/renew",
            json=dict(premium=200, renewal=date(20), expiry=date(21)),
        )
    )
    ok(
        c.post(
            "planner/personal",
            json=dict(kind="claim", id="one", parent=policy, amount=100, name="Sample"),
        )
    )
    ok(
        c.post(
            "planner/personal",
            json=dict(kind="reimbursed", id="two", parent="one", amount=50),
        )
    )
    assert (
        c.post(
            "planner/personal", json=dict(kind="declined", id="three", parent="one")
        ).status_code
        == 409
    )
    assert ok(c.get("planner/personal"))["items"][0]["closed"]


def test_session_controls_and_batch_export(user):
    c, cred = user
    other = client()
    login(other, cred)
    assert len(ok(c.get("auth/sessions"))["items"]) == 2
    ok(c.post("auth/sessions/end-others"))
    assert other.get("auth/me").status_code == 401
    assert ok(c.put("auth/me", json={"name": "Renamed"}))["name"] == "Renamed"
    a = account(c)
    body = [
        dict(
            id=str(i),
            kind="expense",
            description="Sample",
            merchant="=1",
            amount=300,
            category="Other",
            account=a,
            date=date(-1),
        )
        for i in range(12)
    ]
    assert (
        c.post(
            "transactions/batch/add",
            json=body + [dict(body[0], id="bad", account="foreign")],
        ).status_code
        == 404
    )
    assert not ok(c.get("snapshot"))["transactions"]
    for _ in range(2):
        ok(c.post("transactions/batch/add", json=body))
    result = ok(
        c.get("analytics/export", params=dict(start=date(-2)[:10], end=date()[:10]))
    )
    assert len(result["items"]) == 12 and not result["more"]


def test_coach_evidence_and_followup(user):
    from app.ledger import shift, zone

    c, _ = user
    a = account(c)
    ok(
        c.post(
            "transactions",
            json=dict(
                account=a,
                kind="expense",
                description="Lunch",
                category="Dining",
                amount=31400,
                date=shift(datetime.now(zone), -1, 2).isoformat(),
            ),
        )
    )

    def ask(question, **args):
        return ok(c.post("coach/query", json=dict(question=question, **args)))

    reply = ask("How much did I spend?")
    assert reply["topic"] == "spending"
    assert "314" in ask("What about last month?", previous=reply["topic"])["answer"]
    assert (
        "314"
        in ask("How much did I spend on Dining last month?", local_ai=True)["answer"]
    )
    assert "Choose" in ask("How much did I spend on Unknown last month?")["answer"]
    detail = ask("How much did I spend on Dining last month?")
    assert detail["evidence"]["category"] == "Dining"
    assert detail["evidence"]["start"].endswith("-01")
    assert detail == ask("How much did I spend on Dining last month?", local_ai=True)
    assert "314" in ask("Expenses last month?", previous="income")["answer"]
    page = ok(c.get("analytics/entries", params=detail["evidence"]))
    assert page["items"][0]["amount"] == 31400


def test_refundable_sales_search_is_private_and_paged(user):
    c, _ = user
    from app.ledger import zone

    today = datetime.now(zone).date().isoformat()
    for i in range(21):
        ok(
            c.post(
                "work/merchant/entries",
                json=dict(
                    day=today, kind="sale", id=f"s{i}", amount=300, label="Tea 5%"
                ),
            )
        )
    ok(
        c.post(
            "work/merchant/entries",
            json=dict(
                day=today,
                kind="refund",
                id="return",
                amount=150,
                sale="s1",
                label="Partial",
            ),
        )
    )
    url = "work/merchant/lookup"
    assert ok(c.post(url, json={"term": "Tea"}))["more"]
    assert len(ok(c.post(url, json={"term": "%", "page": 1}))["items"]) == 1
    assert ok(c.post(url, json={"term": "s1"}))["items"][0]["remaining"] == 150
    other = client()
    login(other, register(other))
    assert not ok(other.post(url, json={"term": today}))["items"]


def test_position_and_statement_close(user):
    from app.ledger import zone

    c, _ = user
    a = account(c, opening=5000)
    b = account(c, "Cash", opening=100)
    day = datetime.now(zone).date()
    ok(
        c.post(
            "transactions",
            json=dict(
                account=a,
                destination=b,
                description="Move",
                category="Transfer",
                kind="transfer",
                date=date(),
                amount=2000,
            ),
        )
    )

    def closing(key, d):
        return ok(c.get(f"reconcile/{key}", params=dict(day=d.isoformat())))["total"]

    assert closing(a, day) == 3000 and closing(b, day) == 2100
    assert closing(a, day - timedelta(days=1)) == 5000
    record = dict(id="position", kind="worth", cash=5100, assets=2000, debts=1000)
    ok(c.post("planner/personal", json=record))
    assert (
        c.post("planner/personal", json=dict(record, id="bad", cash=5101)).status_code
        == 409
    )
    assert ok(c.get("planner/personal"))["worth"][0]["cash"] == 5100


def test_transfer_replay_and_available_funds(user):
    c, _ = user
    a = account(c, opening=500)
    b = account(c, "Reserve")
    other = client()
    login(other, register(other))
    foreign = account(other)
    move = dict(
        id="move",
        account=a,
        destination=b,
        kind="transfer",
        amount=400,
        description="Reserve",
        category="Transfer",
        date=date(),
    )
    for dest, code in [(a, 409), (foreign, 404)]:
        assert (
            c.post("transactions", json=dict(move, destination=dest)).status_code
            == code
        )
    for _ in range(2):
        ok(c.post("transactions", json=move))
    assert c.post("transactions", json=dict(move, id="again")).status_code == 409
    assert (balance(c, a), balance(c, b)) == (100, 400)
    summary = ok(c.get("analytics/overview"))["summary"]
    assert summary["expenses"] == summary["income"] == 0
    entry(c, b, 100)
    assert c.post("transactions/move/reverse?revision=0").status_code == 409
    entry(c, b, 100, "income")
    ok(c.post("transactions/move/reverse?revision=0"))
    assert (balance(c, a), balance(c, b)) == (500, 0)


def test_qr_wallet(user):
    c, cred = user
    a = account(c, opening=50000)
    receiver = client()
    login(receiver, register(receiver))
    b = account(receiver)

    def generate(**kw):
        return ok(receiver.post("wallet/receive", json=dict(note="Test", **kw)))

    code = generate(account=b, profile="personal", amount=3000)
    status = "wallet/request/" + code["reference"]
    assert ok(receiver.get(status))["state"] == "pending"
    assert c.get(status).status_code == 404
    for invalid in [
        "upi://pay",
        "http://example.org",
        code["code"] + "0",
        code["code"].replace(":INR:", ":USD:"),
    ]:
        assert c.post("wallet/lookup", json=dict(code=invalid)).status_code == 409
    public = ok(c.post("wallet/lookup", json=dict(code=code["code"])))
    assert public["amount"] == 3000 and "account" not in public and "uid" not in public
    assert (
        receiver.post("wallet/lookup", json=dict(code=code["code"])).status_code == 409
    )
    saved = dict(handle=code["handle"], label="Sam", action="favourite")
    ok(c.post("wallet/contact", json=saved))
    assert ok(c.get("wallet/home"))["contacts"][0]["favourite"]
    assert not ok(receiver.get("wallet/home"))["contacts"]
    order = dict(kind="recipient", account=a, code=code["code"], amount=3000, id="qr1")
    assert c.post("wallet/review", json=dict(order, amount=1)).status_code == 409
    for key in ["qr1", "qr2"]:
        ok(c.post("wallet/review", json=dict(order, id=key)))
    assert balance(c, a) == 50000 and balance(receiver, b) == 0
    second = client()
    login(second, cred)
    with ThreadPoolExecutor(2) as pool:
        results = list(pool.map(lambda x: x.post("payments/qr1/confirm"), [c, second]))
    assert all(ok(r)["status"] == "successful" for r in results)
    assert c.post("payments/qr2/confirm").status_code == 409
    assert ok(receiver.get(status))["state"] == "paid"
    assert balance(c, a) == 47000 and balance(receiver, b) == 3000
    receipt = ok(c.get("wallet/receipt/qr1"))
    assert [r["status"] for r in receipt["timeline"]] == ["pending", "successful"]
    assert receiver.get("wallet/receipt/qr1").status_code == 404
    assert (
        c.post("transactions/" + receipt["entry"] + "/reverse?revision=0").status_code
        == 409
    )
    assert ok(c.get("wallet/home"))["recent"][0]["count"] == 1
    ok(c.post("wallet/contact", json=dict(saved, action="remove")))
    merchant = generate(profile="merchant")
    ok(c.post("wallet/review", json=dict(order, id="store", code=merchant["code"])))
    ok(c.post("payments/store/confirm"))
    assert ok(receiver.get("work/merchant"))["daily"] == 3000
    assert balance(receiver, b) == 3000


def test_recharges_and_bills(user):
    c, _ = user
    a = account(c, opening=22000)
    order = dict(
        kind="recharge",
        account=a,
        id="phone",
        customer="9999999999",
        provider="Vi",
        service="Prepaid",
        plan="Starter",
        amount=19900,
    )
    for changes in [dict(amount=10), dict(provider="unknown"), dict(customer="123")]:
        assert c.post("wallet/review", json=order | changes).status_code == 409
    ok(c.post("wallet/review", json=order))
    ok(c.post("payments/phone/confirm"))
    assert balance(c, a) == 2100
    assert len(ok(c.get("wallet/history?term=Vi&status=successful"))["items"]) == 1
    bill = dict(
        kind="bill",
        id="power",
        account=a,
        provider="Electricity",
        amount=3000,
        customer="AC-1",
        due=date(1),
    )
    ok(c.post("wallet/review", json=bill))
    ok(c.post("wallet/review", json=bill))
    assert ok(c.post("payments/power/confirm"))["status"] == "failed"
    assert balance(c, a) == 2100
    assert len(ok(c.get("schedule/calendar"))["bills"]) == 1


def test_wallet_expiry_contact_and_competing_payers(user, monkeypatch):
    from app import wallet

    payer, _ = user
    payee = client()
    login(payee, register(payee))
    b = account(payee)
    a = account(payer, opening=501)
    request = ok(
        payee.post(
            "wallet/receive",
            json=dict(profile="personal", account=b, note="Movie", hours=1),
        )
    )
    body = dict(
        kind="recipient", code=request["code"], amount=500, id="expired", account=a
    )
    ok(payer.post("wallet/review", json=body))
    with monkeypatch.context() as patch:
        later = datetime.now(UTC) + timedelta(hours=2)
        patch.setattr(wallet, "now", lambda: later)
        assert ok(payee.get("wallet/request/" + request["reference"]))["state"] == "expired"
        assert payer.post("payments/expired/confirm").status_code == 409
    assert balance(payer, a) == 501
    ok(payer.post("payments/expired/cancel"))
    other = client()
    login(other, register(other))
    d = account(other, opening=501)
    for x, k in [(payer, a), (other, d)]:
        ok(x.post("wallet/review", json=dict(body, id="race", account=k)))
    with ThreadPoolExecutor(2) as pool:
        results = list(
            pool.map(lambda x: x.post("payments/race/confirm"), [payer, other])
        )
    assert sum(r.status_code == 200 for r in results) == 1
    assert balance(payee, b) == 500
    assert balance(other, d) + balance(payer, a) == 502
    receipts = ok(payee.get("wallet/incoming/personal"))["items"]
    assert len(receipts) == 1 and receipts[0]["amount"] == 500
    assert not ok(payee.get("wallet/incoming/merchant"))["items"]
    assert not ok(other.get("wallet/incoming/personal"))["items"]
    assert (
        payee.post(
            "transactions/" + receipts[0]["entry"] + "/reverse?revision=0"
        ).status_code
        == 409
    )
    ok(
        payer.post(
            "wallet/review",
            json=dict(body, id="byid", amount=1, code=request["handle"]),
        )
    )
    ok(payer.post("payments/byid/confirm"))
    assert balance(payee, b) == 501


def test_business_books(user):
    c, _ = user

    def add(key, kind, **kw):
        route = (
            "planner/business"
            if kind in ("collect", "pay", "invoice", "payable")
            else "business/events"
        )
        return c.post(route, json=dict(id=key, kind=kind, **kw))

    def books():
        return ok(c.get("business/books"))

    ok(add("a", "customer", name="Test", contact="test@example.com"))
    ok(add("v", "vendor", name="Vendor"))
    ok(add("d", "draft", name="Work", party="a", amount=900, due="2025-01-01"))
    assert books()["revenue"] == 0
    assert add("p", "collect", amount=1, parent="d").status_code == 409
    revised = dict(parent="d", party="a", amount=900, due="2025-02-01", name="Revised")
    ok(add("rev", "revise", **revised))
    ok(add("i", "issue", parent="d"))
    assert add("rev2", "revise", **revised).status_code == 409
    assert books()["documents"][0]["name"] == "Revised"
    ok(add("p", "collect", amount=200, parent="d", method="Cash", reference="X"))
    assert (
        add("dup", "collect", amount=200, parent="d", reference="X").status_code == 409
    )
    assert add("void", "cancel", parent="d").status_code == 409
    ok(add("cn", "credit", parent="d", name="Adjustment", amount=100))
    assert add("over", "collect", parent="d", amount=601).status_code == 409
    ok(
        add(
            "b",
            "payable",
            name="Stock",
            amount=300,
            party="v",
            category="Direct costs",
            due="2025-02-01",
        )
    )
    ok(add("pay", "pay", parent="b", amount=100))
    ok(add("other", "invoice", name="Cancelled", amount=500, due="2025-01-01"))
    ok(add("cancel", "cancel", parent="other"))
    assert add("late", "collect", parent="other", amount=1).status_code == 409
    b = books()
    assert (b["revenue"], b["gross"], b["assets"], b["liabilities"], b["funds"]) == (
        800,
        500,
        700,
        200,
        100,
    )
    assert not b["errors"] and b["matched"] == 2
    assert sum(t["balance"] for t in b["trial"]) == 0
    payer = client()
    login(payer, register(payer))
    assert not ok(payer.get("business/books"))["documents"]
    assert (
        payer.post(
            "business/events", json=dict(kind="cancel", id="x", parent="d")
        ).status_code
        == 409
    )
    a = account(payer, opening=1900)
    for key in ("first", "second"):
        qr = ok(
            c.post(
                "wallet/receive",
                json=dict(profile="business", invoice="d", note="Invoice", amount=600),
            )
        )
        ok(
            payer.post(
                "wallet/review",
                json=dict(
                    kind="recipient", id=key, code=qr["code"], amount=600, account=a
                ),
            )
        )
    ok(payer.post("payments/first/confirm"))
    assert payer.post("payments/second/confirm").status_code == 409
    assert balance(payer, a) == 1300
    b = books()
    assert b["matched"] == 3 and not b["errors"] and b["funds"] == 700
    assert b["net"] == 500


@pytest.mark.parametrize("profile", ["merchant", "freelancer"])
def test_studio(user, profile):
    c, _ = user

    def add(id, kind, **kw):
        path = (
            "planner" if kind in ("project", "product", "sale", "collect") else "studio"
        )
        return c.post(f"{path}/{profile}", json=dict(id=id, kind=kind, **kw))

    def view():
        return ok(c.get("studio/" + profile))

    day = "2025-01-01"
    if profile == "freelancer":
        ok(add("c", "client", name="Agency"))
        ok(add("p", "project", name="Site", hours=8, due=day, amount=3000))
        ok(add("a", "assign", parent="p", party="c"))
        ok(add("t", "time", parent="p", day=day, minutes=90, billable=True))
        ok(add("u", "time", parent="p", day=day, minutes=30, billable=False))
        ok(add("start", "start", parent="p", billable=False))
        assert add("start2", "start", parent="p", billable=False).status_code == 409
        ok(add("stop", "stop", parent="start"))
        hourly = dict(parent="p", name="Hours", amount=1000, day=day)
        assert add("doc", "hourly", expected=1499, **hourly).status_code == 409
        assert view()["items"]["p"]["unbilled"] == 90
        ok(add("doc", "hourly", expected=1500, **hourly))
        assert (
            add(
                "dup", "hourly", parent="p", name="Hours", amount=1000, day=day
            ).status_code
            == 409
        )
        assert add("over", "collect", parent="p", amount=1501).status_code == 409
        ok(add("m", "milestone", parent="p", name="Signoff", amount=500, day=day))
        ok(add("done", "done", parent="m"))
        ok(add("stage", "stage", parent="m", day=day))
        assert add("again", "stage", parent="m", day=day).status_code == 409
        total = 1500
    else:
        ok(add("s", "supplier", name="Warehouse"))
        for key in ("p", "q"):
            ok(add(key, "product", name=key, cost=100, units=5))
            ok(
                add(
                    key + "cat",
                    "catalog",
                    parent=key,
                    sku=key,
                    minimum=2,
                    amount=500,
                    party="s",
                )
            )
        ok(add("po", "order", parent="p", units=3))
        ok(add("in", "receive", parent="po"))
        assert add("dup", "receive", parent="po").status_code == 409
        ok(add("x", "transfer", parent="p", units=2))
        lines = [dict(product="p", units=4), dict(product="q", units=1)]
        assert (
            add(
                "doc", "bill", lines=lines, discount=100, tax=1000, expected=2639
            ).status_code
            == 409
        )
        assert view()["items"]["p"]["units"] == 6
        ok(add("doc", "bill", lines=lines, discount=100, tax=1000, expected=2640))
        assert add("over", "sale", parent="p", units=3, price=50).status_code == 409
        assert add("dup2", "bill", lines=lines, discount=100, tax=0).status_code == 409
        total = 2640
    assert view()["docs"]["doc"]["amount"] == total
    ok(add("part", "payment", parent="doc", method="Cash", amount=500))
    ok(add("part", "payment", parent="doc", method="Cash", amount=500))
    payer = client()
    login(payer, register(payer))
    assert not ok(payer.get("studio/" + profile))["docs"]
    a = account(payer, opening=10000)
    qr = ok(
        c.post(
            "wallet/receive",
            json=dict(profile=profile, invoice="doc", amount=total - 500, note="Demo"),
        )
    )
    assert payer.post("wallet/lookup", json=dict(code=qr["handle"])).status_code == 409
    assert ok(payer.post("wallet/lookup", json=dict(code=qr["code"])))["invoiceOnly"]
    assert (
        payer.post(
            "wallet/contact",
            json=dict(handle=qr["handle"], label="Invoice", action="save"),
        ).status_code
        == 409
    )
    ok(
        payer.post(
            "wallet/review",
            json=dict(
                kind="recipient",
                account=a,
                id="pay",
                amount=total - 500,
                code=qr["code"],
            ),
        )
    )
    ok(payer.post("payments/pay/confirm"))
    assert view()["docs"]["doc"]["paid"] == total
    assert not ok(payer.get("wallet/home"))["recent"]
    assert (
        add("extra", "payment", parent="doc", method="Cash", amount=1).status_code
        == 409
    )
    if profile == "merchant":
        ok(add("ret", "return", parent="doc", restock=True, name="Return"))
        assert (
            add("ret2", "return", parent="doc", restock=True, name="Return").status_code
            == 409
        )
        assert view()["items"]["p"]["units"] == 6
        assert view()["daily"] == 0
        ok(add("close", "close", counted=0))
        assert view()["history"][-1]["difference"] == 0
    else:
        assert view()["items"]["p"]["paid"] == total


def _studio(c, profile, key, kind, **kw):
    route = (
        "planner"
        if kind in {"product", "restock", "sale", "project", "collect", "expense"}
        else "studio"
    )
    return c.post(f"{route}/{profile}", json=dict(id=key, kind=kind, **kw))


def test_studio_contact_and_project_ownership(user):
    owner, _ = user
    other = client()
    login(other, register(other))

    def add(key, kind, **kw):
        return _studio(owner, "freelancer", key, kind, **kw)

    ok(add("c", "client", name="Client"))
    ok(add("edit", "edit", parent="c", name="New client", contact="test@example.com"))
    # Same operation is replayable but its ID cannot represent a different edit.
    ok(add("edit", "edit", parent="c", name="New client", contact="test@example.com"))
    assert add("edit", "edit", parent="c", name="Another").status_code == 409
    assert (
        _studio(
            other, "freelancer", "edit", "edit", parent="c", name="Other"
        ).status_code
        == 409
    )
    assert (
        _studio(
            owner, "merchant", "change", "edit", parent="c", name="Other"
        ).status_code
        == 409
    )
    project = dict(name="Review", hours=10, due="2025-04-01", amount=5000)
    assert (
        _studio(
            other, "freelancer", "foreign", "project", party="c", **project
        ).status_code
        == 409
    )
    ok(add("p", "project", **project))
    ok(add("link", "assign", party="c", parent="p"))
    ok(add("prev", "collect", parent="p", amount=200))
    ok(add("cost", "expense", parent="p", amount=75))
    ok(add("fixed", "fixed", parent="p", name="Phase", amount=4000, day="2025-03-01"))
    assert add("over", "collect", parent="p", amount=801).status_code == 409
    assert (
        add(
            "over2", "fixed", parent="p", name="More", amount=801, day="2025-03-01"
        ).status_code
        == 409
    )
    assert (
        _studio(
            other,
            "freelancer",
            "part",
            "payment",
            parent="fixed",
            amount=1,
            method="Cash",
        ).status_code
        == 409
    )
    assert (
        other.post(
            "wallet/receive",
            json=dict(profile="freelancer", invoice="fixed", amount=1, note="Demo"),
        ).status_code
        == 409
    )
    assert (
        _studio(
            other,
            "freelancer",
            "task",
            "task",
            parent="p",
            name="Another",
            day="2025-01-01",
        ).status_code
        == 409
    )
    assert (
        add(
            "future", "time", day="2199-01-01", minutes=5, billable=True, parent="p"
        ).status_code
        == 409
    )
    ok(
        add(
            "part",
            "payment",
            parent="fixed",
            amount=1000,
            method="Bank",
            reference="Bank-1",
        )
    )
    assert (
        add(
            "repeat",
            "payment",
            parent="fixed",
            amount=1000,
            method="Bank",
            reference="Bank-1",
        ).status_code
        == 409
    )
    book = ok(owner.get("studio/freelancer"))
    assert book["people"]["c"]["contact"] == "test@example.com"
    assert not ok(other.get("studio/freelancer"))["people"]
    item = book["items"]["p"]
    assert (item["available"], item["reserved"], item["paid"], item["expenses"]) == (
        800,
        3000,
        1200,
        75,
    )
    legacy = ok(owner.get("planner/freelancer"))["items"][0]
    assert (legacy["paid"], legacy["expenses"]) == (1200, 75)


def test_studio_catalog_adjustments_and_legacy_stock(user):
    owner, _ = user

    def add(key, kind, **kw):
        return _studio(owner, "merchant", key, kind, **kw)

    ok(add("p", "product", name="Mug", units=4, cost=50))
    ok(add("q", "product", name="Cup", units=1, cost=10))
    ok(add("vendor", "supplier", name="Studio"))
    ok(add("buyer", "customer", name="Cafe"))
    catalog = dict(
        parent="p", sku="M100", barcode="101", minimum=2, amount=150, party="vendor"
    )
    assert add("wrong", "catalog", **dict(catalog, party="buyer")).status_code == 409
    assert add("broken", "catalog", **catalog, image="not-an-image").status_code == 409
    raw = io.BytesIO()
    Image.new("RGB", (256, 192), "green").save(raw, format="PNG")
    encoded = base64.b64encode(raw.getvalue()).decode()
    for _ in range(2):
        ok(add("card", "catalog", image=encoded, **catalog))
    assert (
        add("badsku", "catalog", **dict(catalog, parent="q", barcode="102")).status_code
        == 409
    )
    assert (
        add("badcode", "catalog", **dict(catalog, parent="q", sku="M101")).status_code
        == 409
    )
    assert (
        add(
            "collision",
            "catalog",
            **dict(catalog, parent="q", sku="101", barcode="m100"),
        ).status_code
        == 409
    )
    ok(add("in", "restock", parent="p", units=5))
    ok(add("adj", "adjust", parent="p", units=1, name="Count correction"))
    ok(add("lost", "damage", parent="p", units=2, name="Cracked"))
    ok(add("move", "transfer", parent="p", units=3))
    assert add("bad", "restore", parent="p", units=4).status_code == 409
    ok(add("back", "restore", parent="p", units=1))
    # Six available and two in storage. A repeated bill line must check their sum.
    repeated = [dict(product="p", units=4)] * 2
    assert add("tooMany", "bill", lines=repeated, discount=0, tax=0).status_code == 409
    book = ok(owner.get("studio/merchant"))
    item = book["items"]["p"]
    assert (item["units"], item["stored"], book["stock"], book["costs"]) == (
        6,
        2,
        410,
        100,
    )
    with Image.open(io.BytesIO(base64.b64decode(item["image"]))) as image:
        assert image.format == "JPEG" and image.size == (128, 96)
    assert all("image" not in h and "_input" not in h for h in book["history"])
    ok(add("expired", "catalog", day="2020-01-01", **catalog))
    assert add("old", "sale", parent="p", price=20, units=1).status_code == 409
    assert (
        add(
            "pos", "bill", lines=[dict(product="p", units=1)], discount=0, tax=0
        ).status_code
        == 409
    )
    assert (
        next(i for i in ok(owner.get("planner/merchant"))["items"] if i["id"] == "p")[
            "units"
        ]
        == 6
    )


def test_studio_merchant_qr_and_legacy_refund_guards(user):
    owner, _ = user

    def add(key, kind, **kw):
        return _studio(owner, "merchant", key, kind, **kw)

    ok(add("p", "product", name="Cup", units=2, cost=25))
    ok(add("c", "catalog", parent="p", sku="C", minimum=1, amount=101))
    ok(add("buyer", "customer", name="Guest"))
    ok(
        add(
            "doc",
            "bill",
            party="buyer",
            lines=[dict(product="p", units=1)],
            discount=1,
            tax=50,
        )
    )
    bill = ok(owner.get("studio/merchant"))["docs"]["doc"]
    assert (bill["taxAmount"], bill["amount"]) == (1, 101)
    payer = client()
    login(payer, register(payer))
    a = account(payer, opening=1000)
    code = ok(
        owner.post(
            "wallet/receive",
            json=dict(profile="merchant", invoice="doc", amount=101, note="Test"),
        )
    )["code"]
    ok(
        payer.post(
            "wallet/review",
            json=dict(kind="recipient", account=a, id="review", amount=101, code=code),
        )
    )
    ok(add("part", "payment", parent="doc", method="Cash", amount=50))
    assert payer.post("payments/review/confirm").status_code == 409
    assert balance(payer, a) == 1000
    assert (
        add("early", "return", parent="doc", name="Early", restock=True).status_code
        == 409
    )
    ok(add("paid", "payment", parent="doc", method="Cash", amount=51))
    work = ok(owner.get("work/merchant"))
    assert work["daily"] == 101 and len(work["entries"]) == 2
    assert all(row["remaining"] is None for row in work["entries"])
    assert not ok(owner.post("work/merchant/lookup", json=dict(term=bill["number"])))[
        "items"
    ]
    sale = work["entries"][0]["id"]
    assert (
        owner.post(
            "work/merchant/entries",
            json=dict(
                id="extra",
                kind="refund",
                day=work["today"],
                label="Duplicate",
                amount=1,
                sale=sale,
            ),
        ).status_code
        == 409
    )
    ok(add("open-day", "open", counted=50000))
    assert add("open-again", "open", counted=100).status_code == 409
    ok(add("day", "close", counted=100))
    book = ok(owner.get("studio/merchant"))
    assert (book["history"][-1]["expected"], book["history"][-1]["difference"]) == (
        101,
        -1,
    )
    ok(add("return", "return", parent="doc", name="Broken", restock=False))
    book = ok(owner.get("studio/merchant"))
    assert book["history"][-2]["expected"] == 101
    assert (book["stock"], book["costs"], book["daily"], book["refunds"]) == (
        25,
        25,
        0,
        101,
    )
    assert book["items"]["p"]["units"] == 1
