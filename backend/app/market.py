"""Indicative INR quotes only. The feed never receives account information."""

import json
from datetime import UTC, datetime
from decimal import ROUND_HALF_UP, Decimal
from threading import Lock
from time import monotonic

import httpx
from fastapi import APIRouter, Depends
from sqlalchemy import text

from .auth import current
from .database import database
from .demo_scope import room_enabled

router = APIRouter()
_lock = Lock()
_last = None
_failed = False
_retry = 0
_url = "https://api.gold-api.com/price/XAU/INR"


def parse(raw, now):
    data = json.loads(raw, parse_float=Decimal, parse_constant=lambda _: None)
    if data["symbol"] != "XAU" or data["currency"] != "INR":
        raise ValueError
    stamp = datetime.fromisoformat(data["updatedAt"])
    if stamp.tzinfo is None or (stamp - now).total_seconds() > 30:
        raise ValueError
    value = data["price"]
    if type(value) not in (int, Decimal) or not 0 < value < 100000000:
        raise ValueError
    price = int(
        (Decimal(value) * 100 / Decimal("31.1034768")).quantize(
            Decimal(1), rounding=ROUND_HALF_UP
        )
    )
    if not price:
        raise ValueError
    return price, stamp


def quote():
    global _last, _retry, _failed
    with _lock:
        if monotonic() >= _retry:
            try:
                response = httpx.get(_url, timeout=4, follow_redirects=False)
                response.raise_for_status()
                candidate = parse(response.content, datetime.now(UTC))
                if _last and candidate[1] < _last[1]:
                    raise ValueError
                _last = candidate
                _failed = False
            except (
                httpx.HTTPError,
                ArithmeticError,
                ValueError,
                KeyError,
                TypeError,
                OverflowError,
            ):
                _failed = True
            _retry = monotonic() + 60
        if not _last:
            return {"status": "unavailable"}
        price, stamp = _last
        age = (datetime.now(UTC) - stamp).total_seconds()
        return dict(
            price=price,
            asOf=stamp,
            status="recent" if not _failed and -30 <= age <= 300 else "stale",
        )


@router.get("/market/gold")
def gold(user=Depends(current), db=Depends(database)):
    result = quote()
    if room_enabled() and result["status"] == "recent":
        stamp = result["asOf"]
        db.execute(
            text("""INSERT INTO phone_demo.gold_daily(day,as_of,price) VALUES(:day,:stamp,:price)
        ON CONFLICT(day) DO UPDATE SET as_of=excluded.as_of,price=excluded.price
        WHERE phone_demo.gold_daily.as_of < excluded.as_of"""),
            dict(day=stamp.astimezone(UTC).date(), stamp=stamp, price=result["price"]),
        )
        db.commit()
    return result
