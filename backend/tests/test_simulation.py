from fastapi import HTTPException
from sqlalchemy import func, select
from test_api import client, login, ok, register

from app import demo, models
from app.database import engine
from app.demo_scope import select_demo


def test_workspace(monkeypatch):
    c = client()
    credentials = register(c)
    me = login(c, credentials)["user"]
    assert c.post("demo/start").status_code == 403
    assert c.get("demo/summary").status_code == 403
    assert ok(c.get("auth/sign-ins"))["items"]
    original = ok(c.post("accounts", json={"name": "Unchanged", "opening": 25000}))
    monkeypatch.setenv("FINSIGHT_DEMO_ADMINS", me["id"])
    assert login(c, credentials)["demo"] == {}
    result = ok(c.post("demo/start"))
    assert ok(c.post("demo/start")) == result
    assert c.get("snapshot").status_code == 409
    c.headers["x-finsight-demo"] = result["generation"]
    try:
        assert login(c, credentials)["demo"] == result
        assert c.put("auth/me", json={"name": "Unexpected"}).status_code == 409
        with engine.begin() as db:
            select_demo(db, me["id"])
            counts = {
                t.name: db.scalar(select(func.count()).select_from(t))
                for t in models.metadata.sorted_tables
            }
            print("Simulation counts", counts)
            assert counts["sessions"] == 0
            assert all(
                v > 0
                for k, v in counts.items()
                if k not in ("sessions", "insight_history")
            )
        snap = ok(c.get("snapshot"))
        assert snap["uid"] == result["generation"]
        summary = ok(c.get("demo/summary"))
        assert len(summary["counts"]) == 4 and summary["handle"]
        export = ok(c.get("export/ledger"))
        assert "sessions" not in export and len(export["accounts"]) == 2
        assert all("uid" not in r for r in export["transactions"])
        found = ok(
            c.post(
                "insights/personal/search", json={"term": "show expenses last month"}
            )
        )
        assert found["items"] and all(i["kind"] == "expense" for i in found["items"])
        assert len(snap["accounts"]) == 2
        assert len(snap["budgets"]) >= 6
        assert snap["attachments"] and snap["policies"] and snap["payments"]
        assert ok(c.get("business/books"))["errors"] == []
        rows = []
        while True:
            page = ok(c.get(f"transactions?limit=200&offset={len(rows)}"))
            rows.extend(page)
            if len(page) < 200:
                break
        assert len(rows) > 200 and len({row["date"][:10] for row in rows}) > 130
        purchases = {r["id"]: r for r in rows if r["kind"] == "expense"}
        assert len({r["merchant"] for r in purchases.values()}) >= 18
        credits = [r for r in rows if r["kind"] == "refund"]
        assert len(credits) >= 3
        for credit in credits:
            purchase = purchases[credit["expense"]]
            assert purchase["date"][:10] < credit["date"][:10]
            assert purchase["merchant"] == credit["merchant"]
            assert purchase["amount"] > credit["amount"]
        balances = {a["id"]: a["opening"] for a in snap["accounts"]}
        for row in rows:
            assert row["uid"] == result["generation"]
            balances[row["account"]] += row["amount"] * (
                1 if row["kind"] in ("income", "refund") else -1
            )
            if row["destination"]:
                balances[row["destination"]] += row["amount"]
        assert balances == {a["id"]: a["balance"] for a in snap["accounts"]}
        outsider = client()
        login(outsider, register(outsider))
        outsider.headers["x-finsight-demo"] = result["generation"]
        assert outsider.get("snapshot").status_code == 409
        assert outsider.post("demo/clear").status_code == 403
        assert (
            c.post("demo/clear", headers={"x-finsight-demo": "stale"}).status_code
            == 409
        )
        contact = ok(c.get("wallet/home"))["contacts"][0]["handle"]
        assert ok(c.post("wallet/lookup", json={"code": contact}))["handle"] == contact
        for path in [
            "snapshot?compact=true&paged=true&lean=true&schedules=true",
            "business/books",
            "wallet/home",
            "wallet/history",
            "analytics/history",
            "analytics/overview",
            "personal-plan",
            "studio/merchant",
            "studio/freelancer",
            "operations/business",
            "operations/freelancer",
        ]:
            r = c.get(path)
            assert r.status_code == 200, (path, r.status_code, r.text[:100])
        for p in ("personal", "business", "freelancer", "merchant"):
            view = ok(c.get(f"insights/{p}"))
            today = view["today"]
            path = f"insights/{p}/review?start={today[:7]}-01&end={today}"
            report = ok(c.get(path))
            for i, key in enumerate(["income", "expenses"]):
                assert (
                    sum(x[i] for x in report["days"].values()) == view["totals"][key]
                ), p
            assert sum(report["groups"].values()) == view["totals"]["expenses"]
            assert (
                c.get(f"insights/{p}/review?start=2000-01-01&end={today}").status_code
                == 422
            )
            for prefix in ["insights/", "planner/", "vault/"]:
                ok(c.get(prefix + p))
            if p != "personal":
                ok(c.get("treasury/" + p))
                ok(c.post("work-coach/" + p, json={}))
    finally:
        ok(c.post("demo/clear"))
    assert c.post("accounts", json={"name": "Stale"}).status_code == 409
    del c.headers["x-finsight-demo"]
    assert ok(c.get("snapshot"))["accounts"] == [original]
    assert c.post("wallet/lookup", json={"code": contact}).status_code == 409
    assert ok(c.get("transactions")) == []


def test_seed_failure_rolls_back(monkeypatch):
    c = client()
    me = login(c, register(c))["user"]
    monkeypatch.setenv("FINSIGHT_DEMO_ADMINS", me["id"])

    def fail(s, *args):
        raise HTTPException(409, "Injected generation failure")

    monkeypatch.setattr(demo, "populate", fail)
    assert c.post("demo/start").json()["detail"] == "Injected generation failure"
    assert ok(c.get("snapshot"))["uid"] == me["id"]
    monkeypatch.setenv("FINSIGHT_DEPLOYMENT", "hosted")
    assert c.post("demo/start").status_code == 403


def test_replace(monkeypatch):
    c = client()
    uid = login(c, register(c))["user"]["id"]
    monkeypatch.setenv("FINSIGHT_DEMO_ADMINS", uid)
    assert c.post("demo/start", json={"months": 18}).status_code == 422
    for months, pace, trend in [
        (3, "Conservative", "Growth"),
        (12, "High spending", "Declining"),
    ]:
        body = dict(months=months, pace=pace, trend=trend, reset=months == 12)
        g = ok(c.post("demo/start", json=body))["generation"]
        if months == 12:
            assert c.post("demo/start", json=body).status_code == 409
        c.headers["x-finsight-demo"] = g
        assert len(ok(c.get("snapshot"))["budgets"]) >= months
        assert not ok(c.get("business/books"))["errors"]
    ok(c.post("demo/clear"))
