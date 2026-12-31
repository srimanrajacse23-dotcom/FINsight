from datetime import date

import pytest
from test_api import client, login, ok, register


@pytest.mark.parametrize(
    "p,op", [("business", "approve"), ("merchant", "sale"), ("freelancer", "time")]
)
def test_team(p, op):
    a, b, c = client(), client(), client()
    uid, member, _ = [login(x, register(x))["user"]["id"] for x in (a, b, c)]
    path = "team/" + p
    grant = dict(member=member, label="Front")
    if p == "business":
        ok(
            a.post(
                "desk/business",
                json=dict(
                    action="add",
                    version=0,
                    kind="Purchase approvals",
                    values=["Order", 4, 1000, 500],
                ),
            )
        )
    elif p == "merchant":
        ok(
            a.post(
                "planner/merchant",
                json=dict(id="p1", kind="product", name="Tea", units=11, cost=6000),
            )
        )
        grant.update(item="p1", price=10000, rate=3, restock=True, outlet="Main")
    else:
        ok(
            a.post(
                "planner/freelancer",
                json=dict(
                    id="p1",
                    kind="project",
                    name="Site",
                    hours=30,
                    due=str(date.today()),
                    amount=250000,
                ),
            )
        )
        grant.update(item="p1")
    ok(a.post(path + "/grant", json=grant))
    assert not ok(c.get(path))["assignments"]
    work = ok(b.get(path))["assignments"][0]
    cmd = dict(owner=uid, grant=work["grant"]["id"], revision=0, action=op)
    if p == "business":
        cmd.update(request=work["pending"][0]["id"])
    else:
        cmd.update(amount=2)
    if p == "merchant":
        cmd.update(customer="Sample")

    def denied(who, **kw):
        assert who.post(path + "/act", json=cmd | kw).status_code == 409

    denied(c)
    denied(b, action="revoke")
    denied(b, action="decline" if p != "business" else "sale")
    ok(b.post(path + "/act", json=cmd))
    denied(b)
    overview = ok(a.get(path))
    assert len(overview["events"]) == 2
    if p == "merchant":
        assert overview["rewards"] == {"sample": 6}
        assert overview["outlets"]["main"]["sales"] == 20000
        redeem = dict(customer="Sample", benefit="Tea", version=0, points=2)
        ok(a.post(path + "/redeem", json=redeem))
        assert a.post(path + "/redeem", json=redeem).status_code == 409
        assert ok(a.get(path))["rewards"] == {"sample": 4}
        assert ok(a.get("desk/merchant"))["products"][0]["units"] == 9
    if p == "business":
        assert ok(a.get("desk/business"))["rows"][0]["status"] == "Approved"
    if p == "merchant":
        ok(
            b.post(
                path + "/act",
                json=cmd | dict(action="restock", customer=None, revision=1),
            )
        )
        assert ok(a.get(path))["outlets"]["main"]["received"] == 2
    if p == "business":
        row = ok(a.get("desk/business"))["rows"][0]
        for action in ["link", "order", "receive", "close"]:
            d = ok(a.get("desk/business"))
            data = dict(
                version=d["version"], kind=row["kind"], action=action, key=row["id"]
            )
            if action == "link":
                data.update(due="2027-05-01")
            ok(a.post("desk/business", json=data))
        assert ok(a.get("desk/business"))["rows"][0]["status"] == "Closed"
    ok(a.post(path + "/act", json=cmd | dict(action="revoke")))
    denied(b, revision=1)
    assert not ok(b.get(path))["assignments"]
