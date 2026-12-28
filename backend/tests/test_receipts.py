import base64
import io
import subprocess
from datetime import date

from PIL import Image, PngImagePlugin
from test_api import account, balance, client, login, ok, register

from app import receipts

sample = "TAX INVOICE\nForest Cafe\nDate 22/05/2025\nSubtotal 240.00\nGST 12.00\nGrand Total INR 252.00"


def test_receipt_amount_and_date_rules():
    assert receipts.extract_fields(sample) == ("Forest Cafe", date(2025, 5, 22), 25200)
    assert receipts.extract_fields(
        "Merchant: Aster\n2025-04-17\nTotal\nRs. 1,23,456.5"
    ) == ("Aster", date(2025, 4, 17), 12345650)
    assert receipts.extract_fields("Total 9999999999.99")[2] == 999999999999
    assert receipts.extract_fields("29/02/2025\n31-12-2999")[1] is None
    for total in (
        "Total 0",
        "Total -5",
        "Total 0.005",
        "Total 10000000000.00",
        "Total 12,34",
        "Total 1\nTotal 2",
        "Total $12",
        "Subtotal 33",
        "Total tax 30",
        "Total 123 USD",
    ):
        assert receipts.extract_fields(total)[2] is None


def test_authenticated_sanitised_ocr(monkeypatch):
    c = client()
    path = "receipts/extract"
    assert c.post(path, json={"text": sample}).status_code == 401
    login(c, register(c))
    for body in (
        {},
        {"image": "bad"},
        {"image": "SGk="},
        {"text": sample, "image": "SGk="},
        {"text": "x" * 12001},
        {"text": "\x00"},
    ):
        assert c.post(path, json=body).status_code == 422
    raw = io.BytesIO()
    info = PngImagePlugin.PngInfo()
    info.add_text("secret", "private metadata")
    Image.new("RGB", (32, 32)).save(raw, format="PNG", pnginfo=info)
    encoded = dict(image=base64.b64encode(raw.getvalue()).decode())
    monkeypatch.setattr(receipts.shutil, "which", lambda _: "/bin/tesseract")

    def fake(command, **kw):
        assert command[0] == "tesseract"
        assert b"private metadata" not in kw["input"]
        assert kw["timeout"] <= 15
        return subprocess.CompletedProcess(command, 0, stdout=sample.encode())

    monkeypatch.setattr(receipts.subprocess, "run", fake)
    result = ok(c.post(path, json=encoded))
    assert result == dict(
        merchant="Forest Cafe",
        amount=25200,
        day="2025-05-22",
        category="Food & Dining",
        reason="Matched a spending keyword",
    )
    assert not ok(c.get("transactions"))

    def timeout(*args, **kw):
        raise subprocess.TimeoutExpired("tesseract", 12)

    monkeypatch.setattr(receipts.subprocess, "run", timeout)
    assert c.post(path, json=encoded).status_code == 409
    assert ok(c.post(path, json=dict(text=sample))) == result


def test_receipt_review_scoped_to_owner_and_posted_expenses():
    c, other = client(), client()
    login(c, register(c))
    login(other, register(other))
    bank = account(c, opening=100000)
    expense = dict(
        account=bank,
        amount=25200,
        kind="expense",
        category="Catering",
        merchant="FOREST CAFE",
        description="Lunch",
        date="2025-05-22T14:30:00Z",
    )
    query = dict(
        merchant="Forest Cafe",
        description="Dinner",
        amount=25200,
        date="2025-05-21T18:30:00Z",
    )
    original = ok(c.post("transactions", json=expense))
    ok(c.post("transactions", json=dict(expense, status="pending")))
    assert not ok(c.get("receipts/review"))["items"]
    assert ok(c.post("receipts/check", json=query))["duplicate"]
    assert not ok(c.post("receipts/check", json=dict(query, amount=1)))["duplicate"]
    assert not ok(
        c.post(
            "receipts/check",
            json=dict(query, date="2025-05-22T18:30:00Z"),
        )
    )["duplicate"]
    assert not ok(
        c.post(
            "receipts/check",
            json=dict(query, merchant="Different cafe", description="Lunch"),
        )
    )["duplicate"]
    assert ok(
        c.post(
            "receipts/check", json=dict(query, merchant="", description="Forest Cafe")
        )
    )["duplicate"]
    assert not ok(other.post("receipts/check", json=query))["duplicate"]
    assert (
        ok(c.post("receipts/extract", json=dict(text=sample)))["category"] == "Catering"
    )
    assert (
        ok(other.post("receipts/extract", json=dict(text=sample)))["category"]
        == "Food & Dining"
    )
    assert (
        ok(c.post("receipts/suggest", json=dict(description="Taxi fare")))["category"]
        == "Transport"
    )
    assert balance(c, bank) == 74800

    repeat = ok(c.post("transactions", json=dict(expense, date=query["date"])))
    rows = ok(c.get("receipts/review"))["items"]
    assert {row["day"] for row in rows} == {"2025-05-22"}
    assert {row["id"] for row in rows if row["duplicate"]} == {
        original["id"],
        repeat["id"],
    }
    assert not ok(other.get("receipts/review"))["items"]
    for row in rows:
        ok(c.post(f"transactions/{row['id']}/reverse?revision=0"))
    assert not ok(c.post("receipts/check", json=query))["duplicate"]
    assert not ok(c.get("receipts/review"))["items"]
    assert balance(c, bank) == 100000
    for n in range(11):
        ok(c.post("transactions", json=dict(expense, amount=n + 1, category="Other")))
    first = ok(c.get("receipts/review"))
    second = ok(c.get("receipts/review?page=1"))
    assert first["more"] and len(first["items"]) == 10
    assert not second["more"] and len(second["items"]) == 1
    assert not any(r["duplicate"] for r in first["items"])


def test_review_uses_india_day_and_merchant_before_description():
    c = client()
    login(c, register(c))
    base = dict(
        account=account(c, opening=10000),
        amount=100,
        kind="expense",
        category="Dining",
        merchant="Cafe One",
        description="Lunch",
        date="2025-05-21T18:29:59Z",
    )
    for item in (
        base,
        dict(base, merchant="Cafe Two"),
        dict(base, date="2025-05-21T18:30:00Z"),
    ):
        ok(c.post("transactions", json=item))
    assert not ok(c.get("receipts/review"))["items"]
    ok(c.post("transactions", json=dict(base, merchant="", description="Cafe One")))
    items = ok(c.get("receipts/review"))["items"]
    assert len(items) == 2 and all(
        r["duplicate"] and r["day"] == "2025-05-21" for r in items
    )
