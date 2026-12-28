"""Read-only Personal expense suggestions. Neither images nor OCR text are stored."""

import base64
import re
import shutil
import subprocess
import sys
from datetime import date, timedelta
from pathlib import Path
from threading import BoundedSemaphore

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import AwareDatetime, Field
from sqlalchemy import func, or_, select

from .auth import now
from .documents import storage
from .ledger import zone
from .limits import windows
from .models import transactions
from .repository import Store, require
from .schemas import Amount, Input, Name

router = APIRouter(prefix="/receipts")
max_bytes = 2_000_000
ocr_slots = BoundedSemaphore(2)


class Receipt(Input):
    text: str | None = Field(default=None, max_length=12000)
    image: str | None = Field(default=None, max_length=2_666_668)


class ExpenseLabel(Input):
    merchant: str = Field(default="", max_length=80, pattern=r"^[^\x00]*$")
    description: Name


class Check(ExpenseLabel):
    date: AwareDatetime
    amount: Amount


def recognize(image):
    try:
        raw = base64.b64decode(image, validate=True)
    except ValueError:
        raise HTTPException(422, "Invalid image")
    if len(raw) > max_bytes:
        raise HTTPException(413, "Image too large")
    mime = "image/png" if raw.startswith(b"\x89PNG") else "image/jpeg"
    clean = storage.validate(raw, mime)
    if shutil.which("tesseract"):
        command = ["tesseract", "stdin", "stdout", "-l", "eng", "--psm", "6"]
    elif sys.platform == "darwin":
        command = ["/usr/bin/swift", str(Path(__file__).with_name("receipt_ocr.swift"))]
    else:
        raise HTTPException(409, "OCR unavailable. Paste the receipt text instead.")
    try:
        result = subprocess.run(
            command,
            input=clean,
            capture_output=True,
            timeout=12,
            check=True,
        )
    except (OSError, subprocess.SubprocessError):
        raise HTTPException(409, "OCR unavailable. Paste the receipt text instead.")
    return result.stdout.decode("utf-8", errors="replace")[:12000]


# Accept only explicit total lines. Item prices, tax, change and subtotals must
# never become expense amounts in the absence of a reliable total.
total_label = re.compile(
    r"^(grand\s*total|total\s+(?:amount|paid|due|payable)|net\s+(?:amount|total|payable)|amount\s+(?:paid|due|payable)|to\s+pay|total)\b",
    re.I,
)
price = re.compile(
    r"[:=\s]*(?:₹|INR|Rs\.?)?\s*([0-9]{1,10}|[0-9]{1,3}(?:,[0-9]{3}){1,3}|[0-9]{1,2}(?:,[0-9]{2}){1,3},[0-9]{3})(?:\.([0-9]{1,2}))?\s*(?:INR|/-)?",
    re.I,
)
day_pattern = re.compile(
    r"\b([0-9]{4}|[0-9]{1,2})[-/.]([0-9]{1,2})[-/.]([0-9]{4}|[0-9]{1,2})\b"
)
metadata = re.compile(
    r"^(?:tax|invoice|receipt|gst(?:in)?|bill|cash\s+memo|date|order|payment|phone|address|tel|time|subtotal|total|customer|email|www|https?)\b",
    re.I,
)


def extract_fields(text):
    merchant = ""
    day = None
    totals = {}
    lines = [" ".join(line.split()) for line in text.splitlines() if line.strip()]
    for index, line in enumerate(lines):
        if match := total_label.match(line):
            value = line[match.end() :].strip(" :=")
            if not value and index + 1 < len(lines):
                value = lines[index + 1]
            amount = price.fullmatch(value)
            if amount:
                minor = int(amount[1].replace(",", "")) * 100 + int(
                    (amount[2] or "").ljust(2, "0")
                )
                if 0 < minor <= 999999999999:
                    priority = 0 if match[1].lower() == "total" else 1
                    totals.setdefault(priority, set()).add(minor)
            continue
        if found := day_pattern.search(line):
            first, month, last = map(int, found.groups())
            year, number = (first, last) if len(found[1]) == 4 else (last, first)
            try:
                parsed = date(year, month, number)
                if (
                    day is None
                    and 1900 <= year
                    and parsed <= now().astimezone(zone).date()
                ):
                    day = parsed
            except ValueError:
                pass
            continue
        if index < 5 and not merchant:
            candidate = re.sub(
                r"^(?:merchant|store|seller)\s*:\s*", "", line, flags=re.I
            )
            if (
                len(candidate) <= 80
                and not metadata.match(candidate)
                and sum(char.isalpha() for char in candidate) >= 2
                and "@" not in candidate
                and not re.search(r"\d{6}|\d\.\d\d$", candidate)
            ):
                merchant = candidate
    best = totals[max(totals)] if totals else set()
    return merchant, day, next(iter(best)) if len(best) == 1 else None


categories = {
    "Food & Dining": "cafe|bakery|coffee|restaurant|dining|pizza|zomato|swiggy|food|starbucks|lunch|dinner",
    "Transport": "metro|railways|irctc|uber|ola|rapido|taxi|fuel|petrol|parking|bus",
    "Health": "clinic|pharmacy|hospital|medical|medicines|dental|chemist",
    "Utilities": "electricity|broadband|telecom|recharge|internet|airtel|jio",
    "Shopping": "supermarket|groceries|mart|grocery|amazon|flipkart|shopping|clothing",
    "Housing": "rent|housing",
    "Entertainment": "cinema|netflix|spotify|movies|theatre",
}


def expense_rows(s):
    c = transactions.c
    return s.query(transactions).where(c.status == "posted", c.kind == "expense")


def suggest(s, merchant, description=""):
    if merchant:
        c = transactions.c
        previous = s.db.execute(
            expense_rows(s)
            .with_only_columns(c.merchant, c.category)
            .where(func.lower(func.trim(c.merchant)) == merchant.strip().lower())
            .order_by(c.date.desc(), c.id)
            .limit(1)
        ).first()
        if previous and previous.category != "Other":
            return dict(
                merchant=previous.merchant,
                category=previous.category,
                reason="Last expense at this merchant",
            )
    for label in (merchant, description):
        for category, pattern in categories.items():
            if re.search(rf"\b(?:{pattern})\b", label, re.I):
                return dict(
                    merchant=merchant,
                    category=category,
                    reason="Matched a spending keyword",
                )
    return dict(merchant=merchant, category="Other", reason="Choose a category")


@router.post("/extract")
def extract(body: Receipt, s=Depends(Store)):
    merchant, day, amount = parse_receipt(body, s)
    return dict(**suggest(s, merchant), day=day, amount=amount)


def parse_receipt(body, s):
    if (body.text is None) == (body.image is None):
        raise HTTPException(422, "Choose one receipt source")
    if body.image is not None:
        if not windows.allow((s.uid, "receipts"), 10) or not ocr_slots.acquire(
            blocking=False
        ):
            raise HTTPException(429, "Try again later")
        try:
            text = recognize(body.image)
        finally:
            ocr_slots.release()
    else:
        text = body.text
    if "\x00" in text:
        raise HTTPException(422, "Invalid receipt text")
    merchant, day, amount = extract_fields(text)
    require(
        merchant or day or amount,
        "No fields found. Try a clearer image or paste the text.",
    )
    return merchant, day, amount


def expense_label():
    c = transactions.c
    return func.lower(
        func.coalesce(func.nullif(func.trim(c.merchant), ""), func.trim(c.description))
    )


@router.post("/check")
def check(body: Check, s=Depends(Store)):
    """Same accounting day and merchant fallback as the full review inbox."""
    require(1900 <= body.date.year < 9999, "Check receipt date")
    start = body.date.astimezone(zone).replace(
        hour=0, minute=0, second=0, microsecond=0
    )
    c = transactions.c
    match = expense_rows(s).where(
        c.date >= start,
        c.date < start + timedelta(days=1),
        c.amount == body.amount,
        expense_label() == func.lower(body.merchant.strip() or body.description),
    )
    return dict(duplicate=s.db.scalar(match.exists().select()))


@router.post("/suggest")
def category(body: ExpenseLabel, s=Depends(Store)):
    return suggest(s, body.merchant.strip(), body.description)


@router.get("/review")
def inbox(page: int = Query(0, ge=0, le=1000000), s=Depends(Store)):
    """Owner's editable expenses to review, not automatic changes to the ledger."""
    c = transactions.c
    day = func.date(func.timezone(zone.key, c.date))
    matches = func.count().over(partition_by=(day, c.amount, expense_label()))
    entries = (
        expense_rows(s)
        .with_only_columns(
            c.id,
            c.date,
            day.label("day"),
            c.description,
            c.amount,
            c.category,
            c.source,
            (matches > 1).label("duplicate"),
        )
        .subquery()
    )
    row = entries.c
    query = (
        select(
            row.id, row.day, row.description, row.amount, row.category, row.duplicate
        )
        .where(
            row.source.not_in(("payment", "recurring")),
            or_(
                row.duplicate,
                func.lower(row.category).in_(
                    ("other", "uncategorised", "uncategorized")
                ),
            ),
        )
        .order_by(row.date.desc(), row.id)
        .offset(page * 10)
        .limit(11)
    )
    rows = s.db.execute(query).mappings().all()
    return dict(items=rows[:10], more=len(rows) > 10)
