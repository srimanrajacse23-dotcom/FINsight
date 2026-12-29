from test_api import account, balance, client, date, login, ok, register

from app import ledger


def test_drafts_are_private_idempotent_and_non_posting():
    c = client()
    login(c, register(c))
    a = account(c, opening=5000)
    data = dict(
        id="testdraft",
        account=a,
        amount=1250,
        kind="expense",
        date=date(),
        category="Lunch",
        description="Draft test",
    )
    other = client()
    login(other, register(other))
    assert other.post("continuity/drafts", json=data).status_code == 404
    for _ in range(2):
        ok(c.post("continuity/drafts", json=data))
    assert c.post("continuity/drafts", json=data | {"amount": 1}).status_code == 409
    assert len(ok(c.get("continuity"))["drafts"]) == 1
    assert not ok(other.get("continuity"))["drafts"]
    assert balance(c, a) == 5000
    row = ok(c.post("transactions", json=data))
    assert not ok(c.get("continuity"))["drafts"]
    assert balance(c, a) == 3750
    ok(c.post("transactions/testdraft/reverse", params={"revision": row["revision"]}))
    assert balance(c, a) == 5000
    query = dict(term="testdraft", audit=True)
    results = ok(c.post("insights/personal/search", json=query))["items"]
    assert any("Reversed" in item["detail"] for item in results)
    assert not ok(other.post("insights/personal/search", json=query))["items"]


def test_budget_renewal_opt_in_copies_only_plan(monkeypatch):
    c = client()
    cred = register(c)
    login(c, cred)
    start, end = ledger.period()
    ok(c.post("budgets", json=dict(amount=50000, allocations={"Other": 30000})))
    monkeypatch.setattr(ledger, "period", lambda: (end, ledger.shift(end, 1, 1)))
    login(c, cred)
    assert len(ok(c.get("budgets"))) == 1
    ok(c.post("continuity/renew", json={"enabled": True}))
    login(c, cred)
    login(c, cred)
    plans = ok(c.get("budgets"))
    assert len(plans) == 2
    assert all(
        b["amount"] == 50000 and b["allocations"] == {"Other": 30000} for b in plans
    )
    new = next(b for b in plans if b["start"] > min(r["start"] for r in plans))
    ok(c.post("budgets/" + new["id"] + "/archive"))
    login(c, cred)
    assert len(ok(c.get("budgets"))) == 2
