from datetime import date
from types import SimpleNamespace

import pytest
from fastapi import HTTPException
from sqlalchemy.orm import Session
from test_api import client, login, ok, register

from app.database import engine
from app.desk import calculate, forms
from app.repository import Store
from app.simulation import worksheets


def test_worksheets():
    a, b = client(), client()
    uid = login(a, register(a))["user"]["id"]
    login(b, register(b))
    with Session(engine) as db:
        worksheets(Store(SimpleNamespace(id=uid), db), date.today())
    for p, kinds in forms.items():
        path = "desk/" + p
        data = ok(a.get(path))
        assert {r["kind"] for r in data["rows"]} == set(kinds)
        assert not ok(b.get(path))["rows"]
        for item in data["rows"]:
            if item["status"] == "Pending":
                body = dict(
                    action="approve",
                    key=item["id"],
                    kind=item["kind"],
                    version=data["version"],
                )
                ok(a.post(path, json=body))
                assert a.post(path, json=body).status_code == 409
                data = ok(a.get(path))
    assert ok(a.get("snapshot"))["transactions"] == []
    assert (
        a.post(
            "desk/business",
            json=dict(
                version=6, kind="Investments", action="add", values=["gold", 10, 11]
            ),
        ).status_code
        == 409
    )


def test_math():
    assert (
        calculate("Foreign receipts", ["A", "USD", 10000, 8200, 1000])["Net after fees"]
        == 738000
    )
    assert calculate("Pricing", ["a", 2, 1234, 0, 2500])["Minimum quote"] == 3291
    assert calculate("Reorder plan", ["a", 86, 30, 7, 8, 5])["Units to order"] == 8
    assert (
        calculate("Attendance", ["a", "2026-09-01", 450, 35000])["Gross pay"] == 262500
    )
    with pytest.raises(HTTPException):
        calculate("Contracts", ["a", "2027-01-01", "2025-01-01", 0, 0])


def test_embedded_multilingual_topics():
    from app.intelligence.embedded import predict

    for work in (True, False):
        assert predict("Berapa baki saya?", work) == "balance"
        assert predict("என் செலவு என்ன?", work) == "spending"
        assert predict("अगले महीने खर्च", work) == "forecast"
        assert predict("എന്റെ വരുമാനം?", work) == "income"
    assert predict("बचत") == "savings"
    assert predict("बचत", True) == "unknown"
    assert predict("स्टॉक", True) == "operations"
    assert predict("स्टॉक") == "unknown"


@pytest.mark.parametrize(
    "kind,values,metric,expected",
    [
        ("Subscriptions", ["Plan", 325, "2027-01-01"], "Annual cost", 3900),
        ("Investments", ["Units", 12300, 9600], "Unrealised change", -2700),
        ("Compare cover", ["A", 400000, 20000000], "Annual cost per ₹1 lakh", 200000),
        ("Savings plan", ["Bike", 10001, 1000, 3000], "Months", 4),
        ("Leave requests", ["A", "2028-02-28", "2028-03-01"], "Calendar days", 3),
        ("Purchase approvals", ["Parts", 3, 101, 1800], "Order total", 358),
        ("Tax worksheet", ["A", 20000, 1800, 5000], "Tax less credit", -1400),
        ("Contracts", ["A", "2026-04-01", "2027-03-31", 700, 300], "Balance due", 400),
        ("Retainers", ["A", 50000, 12, 15, 3000], "Estimated bill", 59000),
        ("Pipeline", ["A", 981, 5000, "2027-04-01"], "Weighted value", 491),
        ("Loyalty", ["A", 50000, 250, 800], "Reward balance", 450),
        ("Promotions", ["A", 2000, 2000, 1700, 15], "Gross margin", -1500),
        (
            "Store closing",
            ["S", "A", "2026-11-10", 10000, 8100, 2500, 15000],
            "Variance",
            -600,
        ),
    ],
)
def test_remaining_worksheet_math(kind, values, metric, expected):
    assert calculate(kind, values)[metric] == expected


def test_linked_workflows():
    a = client()
    uid = login(a, register(a))["user"]["id"]
    with Session(engine) as db:
        worksheets(Store(SimpleNamespace(id=uid), db), date.today())

    def apply(profile, kind, action="link", **details):
        path = "desk/" + profile
        data = ok(a.get(path))
        row = next(r for r in data["rows"] if r["kind"] == kind)
        body = dict(
            action=action, key=row["id"], kind=kind, version=data["version"], **details
        )
        ok(a.post(path, json=body))
        assert a.post(path, json=body).status_code == 409
        if action == "link":
            body["version"] += 1
            assert a.post(path, json=body).status_code == 409

    due = str(date.today())
    apply("personal", "Subscriptions")
    assert len(ok(a.get("snapshot"))["bills"]) == 1
    apply("business", "Purchase approvals", "approve")
    for k in ("Attendance", "Purchase approvals", "Tax worksheet"):
        apply("business", k, due=due)
    assert (
        sum(i["kind"] == "payable" for i in ok(a.get("planner/business"))["items"]) == 3
    )
    for k in ("Pricing", "Pipeline", "Retainers", "Contracts"):
        apply("freelancer", k, due=due, hours=20)
    apply("freelancer", "Foreign receipts")
    ok(
        a.post(
            "planner/merchant",
            json=dict(id="tea", kind="product", name="Tea", units=8, cost=10000),
        )
    )
    apply("merchant", "Promotions", product="tea", quantity=3)
    assert ok(a.get("desk/merchant"))["products"][0]["units"] == 5


@pytest.mark.parametrize(
    "phrase,topic,expected",
    [
        ("baki", "balance", "Bulan"),
        ("செலவு", "spending", "இந்த"),
        ("आय", "income", "इस"),
        ("ചെലവ്", "spending", "ഈ"),
    ],
)
def test_localised_flows(phrase, topic, expected):
    from app.intelligence.analytics import money
    from app.intelligence.embedded import monthly_reply

    response = monthly_reply(
        phrase, topic, dict(income=10001, expenses=12000, net=-1999)
    )
    assert response.startswith(expected)
    assert money(-1999) in response
