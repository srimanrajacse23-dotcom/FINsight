"""Owner, period, accounting and privacy regression tests for shared services."""

import base64
import io
from datetime import datetime

import pytest
from fastapi import HTTPException
from PIL import Image
from test_api import account, client, date, entry, login, ok, register

from app import insights
from app.ledger import shift, zone


@pytest.fixture
def owner():
    c = client()
    login(c, register(c))
    return c


def view(c, p="personal"):
    return ok(c.get("insights/" + p))


def search(c, p="personal", **values):
    return ok(c.post(f"insights/{p}/search", json=values))


def post(c, path, key, kind, **values):
    return ok(c.post(path, json=dict(id=key, kind=kind, **values)))


def test_explicit_comparison_and_scope(owner):
    c = owner
    assert client().get("insights/personal").status_code == 401
    assert c.get("insights/all").status_code == 422
    assert c.post("insights/compare", json=dict(includeAll=False)).status_code == 409
    assert c.post("insights/compare", json=dict(includeAll=1)).status_code == 422
    assert c.post("insights/personal/search", json=dict(page=-1)).status_code == 422
    assert (
        c.post("insights/business/search", json=dict(term="x" * 101)).status_code == 422
    )
    personal = account(c)
    entry(c, personal, 912, "income")
    post(
        c,
        "planner/business",
        "inv",
        "invoice",
        amount=600,
        due="2020-01-01",
        name="Work",
    )
    post(c, "planner/business", "pay", "collect", parent="inv", amount=250)
    summary = ok(c.post("insights/compare", json={"includeAll": True}))["profiles"]
    assert {v["profile"]: v["totals"]["income"] for v in summary} == dict(
        personal=912, business=250, freelancer=0, merchant=0
    )
    assert all(
        len(v["months"]) == 6 and v["totals"]["forecastIncome"] is None for v in summary
    )
    assert "Work" not in str(summary)
    for p in ("personal", "business", "freelancer", "merchant"):
        assert len(view(c, p)["coach"]) == 2
    second = client()
    login(second, register(second))
    assert not view(second, "business")["calendar"]
    assert not search(second, "business", term="Work")["items"]
    assert not search(c, term="Work")["items"]


def test_personal_commitments_and_alerts(owner):
    c = owner
    a = account(c)
    entry(c, a, 5000, "income")
    e = entry(c, a, 450)
    entry(c, a, 50, "refund", expense=e["id"])
    reversed_row = entry(c, a, 800)
    ok(c.post("transactions/" + reversed_row["id"] + "/reverse?revision=0"))
    entry(c, a, 200, "transfer", destination=account(c, "Cash"))
    b = ok(
        c.post(
            "bills",
            json=dict(
                name="Streaming",
                amount=100,
                category="Subscriptions",
                frequency="monthly",
                due=date(),
            ),
        )
    )
    g = ok(c.post("goals", json=dict(name="Reserve", target=2000, deadline=date(10))))
    ok(c.post("goals/" + g["id"] + "/contribute", json=dict(amount=500)))
    data = view(c)
    assert data["totals"]["expenses"] == 400 and data["totals"]["net"] == 4600
    assert "₹40.00" in data["coach"][0]["answer"]
    assert [i["amount"] for i in data["calendar"]] == [100, 1500]
    alert = next(a for a in data["alerts"] if a["kind"] == "bill")
    assert not alert["read"]
    for _ in range(2):
        ok(c.post("insights/personal/read", json=dict(id=alert["id"])))
    assert next(a for a in view(c)["alerts"] if a["kind"] == "bill")["read"]
    assert (
        c.post("insights/business/read", json=dict(id=alert["id"])).status_code == 404
    )
    ok(c.post("bills/" + b["id"] + "/pay", json=dict(account=a, id="stream")))
    assert not [a for a in view(c)["alerts"] if a["kind"] == "bill"]
    assert (
        c.post("insights/personal/read", json=dict(id=alert["id"])).status_code == 404
    )
    assert "reversed" in str(search(c, audit=True, term="revision"))


def test_business_accrual_and_overdue(owner):
    c = owner
    path = "planner/business"
    post(c, path, "invoice", "invoice", amount=3200, name="Timber", due="2020-01-01")
    post(c, path, "paid", "collect", parent="invoice", amount=1200)
    post(
        c,
        "business/events",
        "credit",
        "credit",
        parent="invoice",
        name="Correction",
        amount=200,
    )
    post(c, path, "vendor", "payable", amount=500, name="Vendor", due="2020-02-01")
    data = view(c, "business")
    assert "₹18.00" in data["coach"][0]["answer"]
    assert "₹25.00" in data["coach"][1]["answer"]
    assert data["totals"]["net"] == 1200
    assert [v["amount"] for v in data["calendar"]] == [1800, 500]
    assert search(c, "business", term="inv-00001")["items"][0]["title"] == "Timber"
    post(c, path, "remaining", "collect", parent="invoice", amount=1800)
    assert "No overdue" in view(c, "business")["coach"][0]["answer"]


def test_plan_and_vault_search(owner):
    c = owner
    today = datetime.now(zone).date().isoformat()
    ok(
        c.post(
            "personal-plan/debts",
            json=dict(
                id="plan",
                name="Tuition",
                principal=1500,
                payment=1000,
                rate=0,
                due=today,
            ),
        )
    )
    ok(
        c.post(
            "personal-plan/subscriptions",
            json=dict(
                id="monthly", name="Video", amount=200, frequency="monthly", due=today
            ),
        )
    )
    assert [a["amount"] for a in view(c)["calendar"] if a["title"] == "Tuition"] == [
        1000,
        500,
    ]
    assert search(c, term="Original debt")["items"][0]["amount"] == 1500
    assert search(c, term="Original subscription")["items"][0]["amount"] == 200
    assert not search(c, "merchant", term="Tuition")["items"]
    image = io.BytesIO()
    Image.new("RGB", (2, 2), "green").save(image, "PNG")
    ok(
        c.post(
            "vault/merchant",
            json=dict(
                title="Warranty", image=base64.b64encode(image.getvalue()).decode()
            ),
        )
    )
    (item,) = search(c, "merchant", term="warranty")["items"]
    assert item["title"] == "Warranty" and item["kind"] == "document"
    assert not search(c, term="warranty")["items"]
    assert "Warranty" not in str(view(c, "merchant"))


def test_freelancer_cash_ranking(owner):
    c = owner
    path = "planner/freelancer"
    for key, paid, cost in [("A", 2000, 1700), ("B", 1200, 150)]:
        post(
            c,
            "studio/freelancer",
            key,
            "client",
            name="Client " + key,
            contact="hidden@example.com",
        )
        post(
            c,
            path,
            key + "project",
            "project",
            name="Project " + key,
            party=key,
            amount=4000,
            due="2025-01-01",
            hours=8,
        )
        post(c, path, key + "receipt", "collect", parent=key + "project", amount=paid)
        post(c, path, key + "expenses", "expense", parent=key + "project", amount=cost)
    post(
        c,
        "studio/freelancer",
        "task",
        "task",
        name="Deadline",
        parent="Aproject",
        day="2024-01-01",
    )
    post(
        c,
        "studio/freelancer",
        "fixed",
        "fixed",
        name="Unpaid",
        parent="Bproject",
        amount=2000,
        day="2022-01-01",
    )
    data = view(c, "freelancer")
    assert data["calendar"][0]["kind"] == "invoice"
    assert "Client A" in data["coach"][0]["answer"]
    assert "Project B" in data["coach"][1]["answer"]
    assert data["totals"]["net"] == 1350
    assert "hidden@example.com" not in str(search(c, "freelancer"))


def test_merchant_return_stock_and_margin(owner):
    c = owner
    path = "studio/merchant"
    post(c, path, "supplier", "supplier", name="Source")
    for key, cost in [("Red", 10), ("Blue", 100)]:
        post(c, "planner/merchant", key, "product", name=key, units=5, cost=cost)
        post(
            c,
            path,
            key + "cat",
            "catalog",
            parent=key,
            amount=200,
            minimum=1,
            sku=key,
            party="supplier",
        )
    post(
        c,
        path,
        "sale",
        "bill",
        tax=0,
        discount=0,
        lines=[dict(product="Blue", units=4)],
    )
    post(c, path, "po", "order", parent="Blue", units=1)
    post(c, path, "paid", "payment", parent="sale", amount=800, method="Cash")
    post(c, path, "cost", "cost", name="Rent", amount=100)
    data = view(c, "merchant")
    assert "Blue · 3 units" in data["coach"][0]["answer"]
    assert "Red · 95.00%" in data["coach"][1]["answer"]
    assert data["totals"]["net"] == 700
    post(c, path, "returned", "return", parent="sale", restock=True, name="Replacement")
    data = view(c, "merchant")
    assert data["totals"]["net"] == -100
    assert not any(a["kind"] == "restock" for a in data["alerts"])


def test_search_paging_audit_and_forecast(owner, monkeypatch):
    c = owner
    today = datetime.now(zone).date()
    for i in range(1, 22):
        post(
            c,
            "work/business/entries",
            str(i),
            "receipt",
            label="Contract%",
            amount=i * 100,
            day=shift(today, -((i - 1) % 3 + 1), 1).isoformat(),
        )
    first = search(c, "business", term="contract%")
    last = search(c, "business", term="%", page=1)
    assert first["more"] and not last["more"]
    assert len({v["id"] for v in first["items"] + last["items"]}) == 21
    assert not search(c, "business", term="_")["items"]
    assert view(c, "business")["totals"]["forecastIncome"] == 7700
    a = account(c)
    ok(
        c.post(
            "payments",
            json=dict(
                id="shop",
                account=a,
                amount=500,
                recipient="Market",
                description="Fruit",
            ),
        )
    )
    ok(c.post("payments/shop/cancel"))
    history = search(c, term="Market", audit=True)["items"]
    assert len(history) == 2 and "pending" in str(history) and "cancel" in str(history)

    def unavailable(*args):
        raise HTTPException(503, "Unavailable")

    monkeypatch.setattr(insights, "listing", unavailable)
    assert search(c, term="Market")["items"]
