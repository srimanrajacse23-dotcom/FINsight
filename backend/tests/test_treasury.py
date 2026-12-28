import pytest
from test_api import client, login, ok, register


def owner():
    c = client()
    login(c, register(c))
    return c


@pytest.mark.parametrize("p", ["business", "freelancer", "merchant"])
def test_allocations(p):
    c = owner()
    path = "treasury/" + p

    def book():
        return ok(c.get(path))

    def post(id, action, account="Main", **kw):
        return c.post(path, json=dict(id=id, action=action, account=account, **kw))

    day = book()["today"]
    ok(post("a", "account", "Reserve", amount=5000))
    ok(post("b", "transfer", "Reserve", target="Main", amount=2000))
    ok(post("b", "transfer", "Reserve", target="Main", amount=2000))
    assert (
        post("c", "transfer", "Reserve", target="Main", amount=3001).status_code == 409
    )
    ok(post("d", "budget", category="Food", amount=200))
    row = dict(
        account="Main",
        category="Food",
        day=day,
        amount=150,
        label="Cafe",
        kind="expense",
    )
    ok(post("e", "post", row=row))
    assert post("f", "post", row=row).status_code == 409
    data = book()
    assert data["accounts"] == {"Main": 1850, "Reserve": 3000}
    assert data["budgets"] == [dict(category="Food", limit=200, spent=150)]
    key = data["items"][0]["key"]
    ok(post("g", "match", target=key, row=dict(row, reference="bank1")))
    assert (
        post("h", "post", row=dict(row, reference="bank1"), confirm=True).status_code
        == 409
    )
    assert post("i", "allocate", target=key).status_code == 409
    ok(post("j", "reconcile", amount=1800))
    assert book()["checks"]["Main"]["expected"] == 1850
    assert ok(c.get("insights/" + p))["totals"]["expenses"] == 150
    assert ok(owner().get(path))["items"] == []
    assert (
        ok(c.get("treasury/" + ("business" if p != "business" else "merchant")))[
            "items"
        ]
        == []
    )
    assert (
        ok(c.post(path + "/extract", json={"text": "Forest Cafe\nTotal INR 1.50"}))[
            "amount"
        ]
        == 150
    )
    assert client().get(path).status_code == 401
    assert c.get("treasury/personal").status_code == 422
    if p == "merchant":
        assert ok(c.get("studio/merchant"))["expenses"] == 150
