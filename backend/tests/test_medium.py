import base64
import io
from datetime import date

from PIL import Image
from test_api import ok
from test_high import person

from app import review_tools as rt


def add(a, p, k, v, version=0):
    ok(a.post("desk/" + p, json=dict(kind=k, action="add", version=version, values=v)))


def test_contract():
    a, owner = person()
    b, guest = person()
    c, _ = person()
    add(
        a,
        "freelancer",
        "Contracts",
        ["Site design", "2026-01-01", "2026-05-01", 100000, 5000],
    )
    path = "review-tools/contracts"
    key = ok(a.get(path))["own"][0]["id"]
    body = dict(
        owner=owner, id=key, action="offer", name="Asha", member=guest, version=0
    )
    ok(a.post(path, json=body))
    assert not ok(c.get(path))["incoming"]
    assert ok(b.get(path))["incoming"][0]["terms"][3] == 100000
    body.update(action="sign", name="Sam", version=1)
    assert c.post(path, json=body).status_code == 409
    assert (
        a.post(
            "desk/freelancer",
            json=dict(kind="Contracts", key=key, action="accept", version=2),
        ).status_code
        == 409
    )
    ok(b.post(path, json=body))
    assert b.post(path, json=body).status_code == 409
    assert ok(a.get(path))["own"][0]["status"] == "Accepted"


def test_year(monkeypatch):
    a, _ = person()
    add(a, "business", "Tax worksheet", ["A", 10000, 1800, 500])
    now = rt.today()
    y = now.year - int(now.month < 4)
    path = f"review-tools/year/{y}"
    report = ok(a.get(path))["report"]
    assert report["taxNet"] == 1300
    body = dict(report=report, note="Reviewed", version=0, action="close")
    assert a.post(path, json=body).status_code == 409
    monkeypatch.setattr(rt, "today", lambda: date(y + 1, 4, 2))
    ok(a.post(path, json=body))
    assert a.post(path, json=body).status_code == 409
    assert ok(a.get(path))["archived"] == report
    ok(a.post(path, json=dict(body, version=1, action="reopen")))


def test_portfolio(monkeypatch):
    a, _ = person()
    add(a, "personal", "Investments", ["Fund", 500, 700])
    add(a, "personal", "Investments", ["fund", 200, 300], 1)
    monkeypatch.setattr(rt.market, "quote", lambda: dict(status="unavailable"))
    data = ok(a.get("review-tools/portfolio"))
    assert data["gain"] == 300 and data["largest"] == 10000


def test_doc():
    a, _ = person()
    img = io.BytesIO()
    Image.new("RGB", (100, 100)).save(img, "PNG")
    k = ok(
        a.post(
            "vault/merchant",
            json=dict(title="Device", image=base64.b64encode(img.getvalue()).decode()),
        )
    )["id"]
    path = "merchant/" + k
    d = ok(
        a.post(
            "review-tools/extract/" + path,
            json={"text": "Shop\n2024-02-29\nWarranty 12 months"},
        )
    )
    assert d["expiry"] == "2025-02-28"
    url = "review-tools/warranty/" + path
    body = dict(expiry=d["expiry"], previous=None)
    ok(a.post(url, json=body))
    assert ok(a.get(url))["expiry"] == d["expiry"]
    assert any(
        x["kind"] == "warranty" and x["day"] == d["expiry"]
        for x in ok(a.get("insights/merchant"))["calendar"]
    )
    assert a.post(url, json=body).status_code == 409
    ok(a.delete("vault/" + path))
    assert a.get(url).status_code == 404


def test_conflicting_expiry_is_not_suggested():
    assert (
        rt.extract("Warranty expires 2028-01-02\nExpiry 2029-02-03")["expiry"] is None
    )
    assert rt.extract("Warranty from 2025-01-02")["expiry"] is None
    assert rt.extract("Expiry 9999-01-01")["expiry"] is None


def test_market_ranges_exclude_user_entries(monkeypatch):
    a, _ = person()
    points = [
        dict(time=rt.now() - rt.timedelta(days=n), kind="Gold API · observed", price=p)
        for n, p in [(0, 110), (1, 80), (2, 100), (10, 130)]
    ]
    points.append(dict(time=rt.now(), kind="buy", price=10000))
    monkeypatch.setattr(rt.continuity, "prices", lambda s: dict(prices=points))
    monkeypatch.setattr(rt.market, "quote", lambda: dict(status="unavailable"))
    ranges = ok(a.get("review-tools/portfolio"))["ranges"]
    assert ranges[0] == dict(
        days=7, count=3, low=80, high=110, change=10, drawdown=2000
    )
    assert ranges[1]["high"] == 130
