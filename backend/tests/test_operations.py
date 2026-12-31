from uuid import uuid4

import pytest
from test_api import client, login, ok, register


def owner():
    c = client()
    login(c, register(c))
    return c


@pytest.fixture
def ops():
    c = owner()

    def send(p, k, parent=None, **values):
        path = "operations/" + p
        return c.post(
            path,
            json=dict(
                version=ok(c.get(path))["version"],
                id=uuid4().hex,
                kind=k,
                parent=parent,
                values=values,
            ),
        )

    return c, send


def test_payroll(ops):
    c, send = ops
    p = "business"
    path = "operations/" + p
    assert client().get(path).status_code == 401
    assert c.get("operations/merchant").status_code == 422
    emp = ok(send(p, "employee", name="Sample", department="Design", base="50000"))[
        "id"
    ]
    data = dict(
        period="2026-12-01",
        due="2026-12-30",
        bonus="1000",
        deduction="500",
        advance="2000",
    )
    assert send(p, "payroll", emp, **dict(data, advance="90000")).status_code == 409
    run = ok(send(p, "payroll", emp, **data))["id"]
    assert send(p, "payroll", emp, **data).status_code == 409
    assert not ok(c.get("business/books"))["documents"]
    other = owner()
    v = ok(other.get(path))
    assert "Sample" not in str(v)
    assert (
        other.post(
            path, json=dict(version=v["version"], kind="approve", parent=run, id="test")
        ).status_code
        == 409
    )
    ok(send(p, "approve", run))
    assert send(p, "approve", run).status_code == 409
    book = ok(c.get("business/books"))
    (bill,) = book["documents"]
    assert bill["remaining"] == 48500 and book["net"] == -48500 and not book["errors"]
    ok(
        c.post(
            "planner/business",
            json=dict(id="settle", kind="pay", parent=bill["id"], amount=48500),
        )
    )
    assert ok(c.get("business/books"))["funds"] == -48500
    claim = ok(send(p, "claim", emp, name="Taxi", amount="700", due="2026-12-02"))["id"]
    ok(send(p, "reject", claim, note="Already reimbursed"))
    assert send(p, "approve", claim).status_code == 409
    assert len(ok(c.get("business/books"))["documents"]) == 1


def test_billing(ops):
    c, send = ops
    p = "business"
    ok(
        c.post(
            "business/events", json=dict(id="customer", kind="customer", name="Sample")
        )
    )
    q = ok(
        send(
            p,
            "quote",
            "customer",
            name="Monthly",
            due="2026-01-31",
            cycle="Monthly",
            discount="100",
            tax="500",
        )
    )["id"]
    assert send(p, "issue", q).status_code == 409
    ok(send(p, "line", q, name="Hours", units="2", amount="1000"))
    v = ok(c.get("operations/business"))["version"]
    body = dict(id="issue", parent=q, version=v, kind="issue")
    ok(c.post("operations/business", json=body))
    ok(c.post("operations/business", json=body))
    assert c.post("operations/business", json=dict(body, id="retry")).status_code == 409
    ok(send(p, "issue", q))
    b = ok(c.get("business/books"))
    assert b["revenue"] == 3990 and b["documents"][0]["due"] == "2026-02-28"
    ok(send(p, "stop", q))
    assert send(p, "issue", q).status_code == 409


def test_projects(ops):
    c, send = ops
    p = "freelancer"
    lead = ok(send(p, "lead", name="Example", contact="Sample"))["id"]
    ok(send(p, "convert", lead))
    path = "studio/freelancer"
    b = ok(c.get(path))
    (client_id,) = b["people"]
    day = b["today"]
    proposal = ok(
        send(
            p, "proposal", client_id, name="Design", amount="20000", hours="3", due=day
        )
    )["id"]
    ok(send(p, "approve", proposal))
    (key,) = ok(c.get(path))["items"]
    update = ok(
        send(p, "change", key, name="Extra", amount="2000", hours="1", due=day)
    )["id"]
    ok(send(p, "approve", update))
    for i in ["a", "b", "c"]:
        ok(
            c.post(
                path,
                json=dict(
                    kind="time", id=i, parent=key, minutes=60, day=day, billable=True
                ),
            )
        )
    order = dict(
        kind="hourly",
        id="h",
        parent=key,
        entries=["a"],
        day=day,
        name="Test",
        amount=2000,
        expected=2000,
    )
    assert c.post(path, json=dict(order, entries=["a", "a"])).status_code == 409
    ok(c.post(path, json=order))
    assert c.post(path, json=dict(order, id="again")).status_code == 409
    r = ok(send(p, "retainer", key, amount="5000", hours="1", rate="1000", due=day))[
        "id"
    ]
    ok(send(p, "bill", r, due=day))
    assert send(p, "bill", r, due=day).status_code == 409
    b = ok(c.get(path))
    assert b["items"][key]["unbilled"] == 0 and b["items"][key]["available"] == 14000
    assert len(b["docs"]) == 2
    page = ok(c.get("operations/freelancer"))
    assert "Billing opens" in str(page) and "Issue cycle" not in str(page)
    ok(send(p, "stop", r))
    assert (
        send(
            p, "retainer", key, amount="5000", hours="1", rate="1000", due=day
        ).status_code
        == 409
    )
    ok(send(p, "reserve", amount="2000", tax="1000"))
    ok(send(p, "follow", "h", status="Contacted", note="Discussed", day=day))
    assert "Discussed" in str(ok(c.get("operations/freelancer")))


def test_salary_batch(ops):
    c, send = ops
    p = "business"
    for name in ("A", "B"):
        ok(send(p, "employee", name=name, department="Sales", base="20000"))
    day = ok(c.get("operations/business"))["today"]
    ok(send(p, "batch", due=day))
    assert send(p, "batch", due=day).status_code == 409
    data = ok(c.get("operations/business"))
    assert len([r for r in data["cards"] if r["title"].startswith("Pay ")]) == 2
    assert not ok(c.get("business/books"))["documents"]


@pytest.mark.parametrize("shortfall", [False, True])
def test_invoice_batch(ops, shortfall):
    c, send = ops
    p = "freelancer"
    lead = ok(send(p, "lead", name="Example", contact="Sample"))["id"]
    ok(send(p, "convert", lead))
    path = "studio/freelancer"
    b = ok(c.get(path))
    (client_id,) = b["people"]
    day = b["today"]
    for n in ("Design", "Print"):
        proposal = ok(
            send(
                p,
                "proposal",
                client_id,
                name=n,
                amount="2000" if shortfall and n == "Print" else "20000",
                hours="3",
                due=day,
            )
        )["id"]
        ok(send(p, "approve", proposal))
        key = next(k for k, i in ok(c.get(path))["items"].items() if i["name"] == n)
        ok(send(p, "retainer", key, amount="5000", hours="1", rate="1000", due=day))
    if shortfall:
        assert send(p, "batch", due=day).status_code == 409
        assert not ok(c.get(path))["docs"]
        return
    ok(send(p, "batch", due=day))
    assert send(p, "batch", due=day).status_code == 409
    assert len(ok(c.get(path))["docs"]) == 2
