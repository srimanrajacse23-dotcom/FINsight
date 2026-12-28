import pytest
from test_api import client, login, ok, register
from test_insights import post

from app.work_coach import Intent, WorkRouter, evaluate


@pytest.fixture
def c():
    session = client()
    login(session, register(session))
    return session


def test_delivery_and_till(c):
    path = "studio/merchant"
    post(c, path, "s", "supplier", name="Market")
    post(c, "planner/merchant", "p", "product", name="Tea", units=2, cost=50)
    post(
        c,
        path,
        "cat",
        "catalog",
        parent="p",
        amount=100,
        minimum=3,
        sku="Tea",
        party="s",
    )
    post(c, path, "po", "order", parent="p", units=10)
    partial = dict(id="part", parent="po", kind="receive", units=4, expectedUnits=10)
    for _ in range(2):
        ok(c.post(path, json=partial))
    assert c.post(path, json=dict(partial, id="retry")).status_code == 409
    assert (
        c.post(
            path, json=dict(partial, id="more", units=7, expectedUnits=6)
        ).status_code
        == 409
    )
    assert "6 units on order" in ok(c.post("work-coach/merchant", json={}))["health"]
    post(
        c, path, "cancel", "cancel_order", parent="po", expectedUnits=6, name="Delayed"
    )
    assert (
        c.post(path, json=dict(id="late", kind="receive", parent="po")).status_code
        == 409
    )
    stock = ok(c.get(path))
    assert stock["items"]["p"]["units"] == 6 and stock["orders"]["po"]["cancelled"] == 6
    count = dict(
        id="new", kind="count", parent="p", counted=3, expectedUnits=6, name="Audit"
    )
    ok(c.post(path, json=count))
    assert c.post(path, json=dict(count, id="repeat")).status_code == 409
    post(c, path, "bill", "bill", lines=[dict(product="p", units=2)], discount=0, tax=0)
    payment = dict(
        id="cash", kind="payment", parent="bill", amount=200, method="Cash", tender=500
    )
    for kw in [dict(tender=50), dict(method="Bank")]:
        assert c.post(path, json=payment | kw).status_code == 409
    ok(c.post(path, json=payment))
    stock = ok(c.get(path))
    assert stock["items"]["p"]["units"] == 1
    assert stock["docs"]["bill"]["payments"][0]["change"] == 300
    assert ok(c.post("work-coach/merchant", json={}))["income"] == 200
    assert ok(c.post("work-coach/business", json={}))["income"] == 0


def test_conversation(c, monkeypatch):
    path = "work-coach/freelancer"
    assert client().post(path, json={}).status_code == 401
    assert c.post("work-coach/personal", json={}).status_code == 422
    calls = []

    def model(self, text, prev, signals):
        calls.append((text, prev, signals))
        if len(calls) > 1:
            raise RuntimeError
        return Intent(topic="balance")

    monkeypatch.setattr(WorkRouter, "plan", model)

    def ask(q, **kw):
        return ok(c.post(path, json=dict(question=q, **kw)))

    assert "Limited records" in ask("health")["reply"]
    assert "Evidence" in ask("why?", previous="health")["reply"]
    assert "unbilled" in ask("operations")["reply"]
    assert ask("transfer money", local=True)["topic"] == "unknown"
    assert ask("my funds")["topic"] == "unknown"
    assert (
        c.post(
            path,
            json={"question": "my funds", "local": True, "model": "unapproved:cloud"},
        ).status_code
        == 422
    )
    assert not calls
    assert ask("my funds", local=True)["topic"] == "balance"
    assert calls == [("my funds", None, [])]
    assert "unavailable" in ask("my funds", local=True)["source"]


def test_rolling_origin():
    def m(n):
        return dict(income=n, expenses=0, net=n)

    periods = list(map(m, [99999, 500, 400, 300, 200, 100]))
    result = evaluate(periods)
    assert "₹4.00 net" in result and "2 rolling tests" in result
    assert "₹2.00 vs repeating last month ₹1.00" in result
    periods[0] = m(10)
    assert evaluate(periods) == result
    periods[2] = m(0)
    assert "Forecast needs" in evaluate(periods) and "Backtesting needs" in evaluate(
        periods
    )
