import pytest
from fastapi import HTTPException
from test_api import client, login, ok, register

from app.scenarios import calculate


def account():
    a = client()
    return a, login(a, register(a))["user"]["id"]


def test_stores():
    a, _ = account()
    b, member = account()
    path = "team/merchant"
    ok(
        a.post(
            "planner/merchant",
            json=dict(id="tea", name="Tea", kind="product", units=10, cost=300),
        )
    )

    def move(src, dst, n):
        i = ok(a.get(path))["inventory"]
        cmd = dict(
            source=src,
            destination=dst,
            units=n,
            item="tea",
            version=i["version"],
            expected=i["main"]["tea"],
        )
        ok(a.post(path + "/transfer", json=cmd))
        assert a.post(path + "/transfer", json=cmd).status_code == 409

    move("main", "North", 7)
    move("north", "West", 3)
    assert (
        a.post(
            "studio/merchant",
            json=dict(id="steal", parent="tea", kind="restore", units=1),
        ).status_code
        == 409
    )
    ok(
        a.post(
            path + "/grant",
            json=dict(
                member=member,
                label="Sales",
                outlet="West",
                item="tea",
                price=50000,
                rate=1,
                restock=True,
            ),
        )
    )
    g = ok(b.get(path))["assignments"][0]
    cmd = dict(
        grant=g["grant"]["id"],
        owner=g["owner"],
        revision=0,
        action="sale",
        amount=4,
        customer="Sam",
    )
    assert b.post(path + "/act", json=cmd).status_code == 409
    ok(b.post(path + "/act", json=dict(cmd, amount=2)))
    ok(
        b.post(
            path + "/act",
            json=dict(cmd, revision=1, action="restock", amount=2, customer=None),
        )
    )
    move("north", "main", 1)
    d = ok(a.get(path))
    assert d["inventory"]["main"]["tea"] == 4
    assert d["inventory"]["bins"] == {"north": {"tea": 3}, "west": {"tea": 3}}
    assert d["customers"]["sam"]["tier"] == "Silver"


def test_delivery_and_return():
    a, _ = account()
    path = "desk/business"

    def apply(action, n=None):
        d = ok(a.get(path))
        return a.post(
            path,
            json=dict(
                version=d["version"],
                kind="Purchase approvals",
                action=action,
                quantity=n,
                key=d["rows"][0]["id"] if d["rows"] else None,
                values=["Order", 10, 100, 0] if action == "add" else [],
                due="2027-08-01",
            ),
        )

    for k in ("add", "approve", "link", "order"):
        ok(apply(k))
    ok(apply("receive", 4))
    assert apply("return", 5).status_code == 409
    assert apply("close").status_code == 409
    ok(apply("return", 2))
    ok(apply("receive", 8))
    ok(apply("close"))
    assert len(ok(a.get(path))["rows"][0]["deliveries"]) == 3


def test_calculations():
    assert calculate("Group split", ["Food", 100, 3]) == {
        "Base share": 33,
        "People paying one extra paise": 1,
    }
    assert (
        calculate("Recurring investment", ["Fund", 500, 100, 0, 0, 1])["Future value"]
        == 1700
    )
    assert (
        calculate("Retirement", ["Plan", 100, 10, 0, 400, 0, 0, 0])["Shortfall"]
        == 30000
    )
    assert (
        calculate("Debt strategies", ["Debt", 100, 0, 200, 0, 100])["Avalanche months"]
        == 3
    )
    with pytest.raises(HTTPException):
        calculate("Debt strategies", ["Debt", 100000, 1000, 100000, 2000, 50])


def test_payment_limits_and_review():
    from test_api import account as create

    a, _ = account()
    b, _ = account()
    key = create(a, opening=10000)
    limits = "wallet/limits"
    ok(a.post(limits, json=dict(single=900, daily=1000, revision=0)))
    assert a.post(limits, json=dict(revision=0)).status_code == 409
    assert ok(b.get(limits))["single"] is None
    for name, amount in [("large", 901), ("one", 800), ("two", 201), ("three", 200)]:
        ok(
            a.post(
                "payments",
                json=dict(
                    id=name,
                    amount=amount,
                    recipient="Test",
                    description="Check",
                    account=key,
                ),
            )
        )
        r = a.post("payments/" + name + "/confirm")
        if name in ("one", "three"):
            assert ok(r)["status"] == "successful"
            assert ok(a.post("payments/" + name + "/confirm"))["status"] == "successful"
        else:
            assert r.status_code == 409
    assert ok(a.get(limits))["spent"] == 1000
    for version in [0, 1]:
        body = dict(version=version, note="Test")
        assert b.post("wallet/issue/one", json=body).status_code == 404
        ok(a.post("wallet/issue/one", json=body))
        assert a.post("wallet/issue/one", json=body).status_code == 409
    assert ok(a.get("wallet/receipt/one"))["issues"][-1]["status"] == "Resolved"
    assert ok(a.get(limits))["spent"] == 1000


def test_draft_replay_and_contract():
    a, _ = account()
    path = "desk/freelancer"
    payload = dict(
        version=0,
        action="add",
        kind="Contracts",
        key="draft1",
        values=["Demo", "2026-01-01", "2026-02-01", 20000, 10000],
    )
    for _ in range(2):
        ok(a.post(path, json=payload))
    data = ok(a.get(path))
    assert len(data["rows"]) == 1
    for i, stage in enumerate(["submit", "accept", "finish"], 1):
        ok(
            a.post(
                path,
                json=dict(
                    action=stage, kind="Contracts", key=data["rows"][0]["id"], version=i
                ),
            )
        )
    assert ok(a.get(path))["rows"][0]["status"] == "Completed"


def test_slow_month():
    from datetime import date

    from app.insights import diagnostics

    months = [
        dict(month=str(i), income=i * 1000, expenses=200 if i else 500)
        for i in range(4)
    ]
    alerts = []
    result = diagnostics("freelancer", months, date.today(), alerts)
    assert "33/100" in result[0]["answer"]
    assert alerts[0]["amount"] == 300


def test_share_integrity():
    a, _ = account()
    path = "desk/personal"
    ok(
        a.post(
            path,
            json=dict(
                kind="Group split", version=0, action="add", values=["Food", 101, 3]
            ),
        )
    )
    key = ok(a.get(path))["rows"][0]["id"]

    def settle(n):
        return a.post(
            path,
            json=dict(
                kind="Group split",
                version=ok(a.get(path))["version"],
                action="share",
                key=key,
                quantity=n,
            ),
        )

    assert (
        a.post(
            path, json=dict(kind="Group split", version=1, action="settle", key=key)
        ).status_code
        == 422
    )
    ok(settle(1))
    assert settle(1).status_code == 409
    assert settle(4).status_code == 409
    ok(settle(2))
    ok(settle(3))
    assert ok(a.get(path))["rows"][0]["status"] == "Settled"
    assert (
        calculate("Gold accumulation", ["Gold", 1001, 2, 2000, 2000])["Gain or loss"]
        == 0
    )


@pytest.mark.parametrize(
    "profile,kind,values,steps",
    [
        (
            "personal",
            "Subscriptions",
            ["Radio", 900, "2029-01-20"],
            [("pause", "Paused"), ("resume", "Saved"), ("cancel", "Cancelled")],
        ),
        (
            "freelancer",
            "Pipeline",
            ["Radio", 900, 5000, "2029-01-20"],
            [("submit", "Sent"), ("accept", "Won")],
        ),
    ],
)
def test_worksheet_transitions(profile, kind, values, steps):
    a, _ = account()
    path = "desk/" + profile
    ok(a.post(path, json=dict(kind=kind, version=0, action="add", values=values)))
    key = ok(a.get(path))["rows"][0]["id"]
    for version, (action, status) in enumerate(steps, 1):
        cmd = dict(kind=kind, version=version, action=action, key=key)
        ok(a.post(path, json=cmd))
        assert a.post(path, json=cmd).status_code == 409
        assert ok(a.get(path))["rows"][0]["status"] == status
    assert not ok(a.get("snapshot"))["transactions"]


@pytest.mark.parametrize(
    "kind,values,label,expected",
    [
        ("Net worth", [100, 200, 300, 400, 600, 500], "Net worth", -100),
        ("Investment benchmark", [1000, 1120, 1000], "Excess over benchmark", 20),
        ("Life change", [500, 300, 150, 200, 50, 80, 6], "End balance", -180),
        ("Warranty", ["2028-02-28", "2028-03-01", 400], "Calendar days", 2),
        ("Financial milestone", [200, 250, "2029-01-01"], "Progress %", 10000),
        ("Emergency reserve", [300, 6, 400, 300], "Months", 5),
        ("Household budget", [100, 200, 150, 80, 90], "Unallocated", -20),
        ("Savings challenge", [1000, 3, 200], "Weekly deposit", 267),
        ("Credit usage", [500, 450, 3000], "Pay down to target", 300),
        ("Break even", [500, 90, 60, 20], "Break-even units", 17),
        ("Cash runway", [1400, 200, 350, 50, 300], "Full months covered", 5),
        ("Working capital", [100, 200, 300, 700], "Net working capital", -100),
        ("Client risk", [300, 200, 100, 30, 10], "Client share %", 6667),
        ("Capacity", [40, 25, 31, 10, 1200, 200], "Weeks required", 4),
        ("Supplier comparison", [20, 100, 150, 80, 200], "Savings with second", 350),
        ("Price change", [60, 100, 70, 70, 30], "Profit change", -200),
    ],
)
def test_projection_outputs(kind, values, label, expected):
    assert calculate(kind, ["Example", *values])[label] == expected
