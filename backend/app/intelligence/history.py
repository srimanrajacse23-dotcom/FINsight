"""Explicit daily observations, with actuals recomputed from the current ledger."""

from datetime import date, datetime, time
from math import isqrt
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import StrictBool
from sqlalchemy import case, func, select

from ..auth import now
from ..ledger import shift, zone
from ..models import forecast_history as snapshots
from ..models import transactions as ledger
from ..repository import Store
from ..schemas import Input
from .analytics import ratio, window
from .context import build

router = APIRouter(prefix="/analytics")
Page = Annotated[int, Query(ge=0, le=1000000)]
SIZE = 10


def boundary(day):
    return datetime.combine(day, time.min, zone)


@router.post("/history")
def capture(s: Store = Depends()):
    instant = now()
    key = instant.astimezone(zone).date().isoformat()
    if s.one(snapshots, key, True):
        return s.save(dict(day=key, created=False))
    data = build(s, as_of=instant)
    score = data["health"]["score"]
    estimate = data["forecast"]["estimates"].get("Monthly expenses")
    if score is None and not estimate:
        raise HTTPException(409, "Record income or spending first")
    s.add(
        snapshots,
        id=key,
        payload=dict(
            score=score,
            estimate=estimate,
            bills=data["reserved"],
            spent=data["summary"]["expenses"],
        ),
    )
    return s.save(dict(day=key, created=True))


def actuals(s, months):
    if not months:
        return {}
    c = ledger.c
    month = func.date_trunc("month", func.timezone(str(zone), c.date))
    query = (
        select(month, func.sum(case((c.kind == "refund", -c.amount), else_=c.amount)))
        .where(
            c.uid == s.uid,
            c.status == "posted",
            c.kind.in_(["expense", "refund"]),
            c.date >= boundary(min(months)),
            c.date < boundary(shift(max(months), 1, 1)),
        )
        .group_by(month)
    )
    return {day.date(): int(total) for day, total in s.db.execute(query)}


def performance(s, first):
    # One observation per month regardless of how frequently the user saves.
    start = shift(first, -12, 1)
    query = (
        s.query(snapshots)
        .where(snapshots.c.id >= start.isoformat(), snapshots.c.id < first.isoformat())
        .order_by(snapshots.c.id)
    )
    selected = {}
    for row in s.db.execute(query).mappings():
        if row.payload["estimate"] is not None:
            selected.setdefault(date.fromisoformat(row.id).replace(day=1), row)
    totals = actuals(s, list(selected))
    months = []
    for month, row in selected.items():
        actual = totals.get(month, 0)
        f = row.payload["estimate"]
        months.append(
            dict(
                day=row.id,
                forecast=f["value"],
                actual=actual,
                error=f["value"] - actual,
                inside=f["low"] <= actual <= f["high"],
            )
        )
    n = len(months)
    if not n:
        return dict(months=[])
    errors = [row["error"] for row in months]
    return dict(
        months=months[::-1],
        mae=sum(map(abs, errors)) // n,
        rmse=isqrt(sum(e * e for e in errors) // n),
        bias=sum(errors) // n,
        coverage=ratio(sum(row["inside"] for row in months), n),
    )


class Removal(Input):
    day: date
    before: StrictBool
    confirm: StrictBool


@router.post("/history/remove")
def remove(body: Removal, s: Store = Depends()):
    today = now().astimezone(zone).date()
    if (
        not body.confirm
        or body.day > today
        or (body.before and body.day > shift(today.replace(day=1), -12, 1))
    ):
        raise HTTPException(422, "Confirm a valid snapshot date")
    key = body.day.isoformat()
    c = snapshots.c
    scope = c.id < key if body.before else c.id == key
    result = s.db.execute(snapshots.delete().where(c.uid == s.uid, scope))
    return s.save(dict(removed=result.rowcount))


@router.get("/history")
def history(page: Page = 0, s: Store = Depends()):
    rows = (
        s.db.execute(
            s.query(snapshots)
            .order_by(snapshots.c.id.desc())
            .offset(page * SIZE)
            .limit(SIZE + 1)
        )
        .mappings()
        .all()
    )
    first = now().astimezone(zone).date().replace(day=1)
    months = [date.fromisoformat(r.id).replace(day=1) for r in rows[:SIZE]]
    totals = actuals(s, [m for m in months if m < first])
    items = []
    for row, month in zip(rows, months):
        p = row.payload
        actual = totals.get(month, 0) if month < first else None
        estimate = p["estimate"]
        error = inside = None
        if actual is not None and estimate:
            error = estimate["value"] - actual
            inside = estimate["low"] <= actual <= estimate["high"]
        items.append(dict(day=row.id, **p, actual=actual, error=error, inside=inside))
    return dict(
        items=items,
        more=len(rows) > SIZE,
        performance=performance(s, first) if page == 0 else None,
        cutoff=shift(first, -12, 1),
    )


def entry_rows(
    start: date,
    end: date,
    page: int,
    category: str | None,
    s: Store,
    size: int,
):
    try:
        a, b, _ = window(now().astimezone(zone).date(), "custom", start, end)
    except ValueError as e:
        raise HTTPException(422, str(e)) from e
    c = ledger.c
    original = ledger.alias()
    label = func.coalesce(original.c.category, c.category)
    query = (
        select(c.date, c.kind, c.amount, c.merchant, label.label("category"))
        .select_from(
            ledger.outerjoin(
                original, (original.c.uid == c.uid) & (original.c.id == c.expense)
            )
        )
        .where(
            c.uid == s.uid,
            c.status == "posted",
            c.kind != "transfer",
            c.date >= boundary(a),
            c.date < boundary(b),
        )
    )
    if category is not None:
        query = query.where(label == category, c.kind != "income")
    rows = s.db.execute(
        query.order_by(c.date.desc(), c.id).offset(page * size).limit(size + 1)
    ).all()
    return dict(
        items=[
            dict(
                day=r.date.astimezone(zone).date(),
                kind=r.kind,
                amount=r.amount,
                merchant=r.merchant,
                category=r.category,
            )
            for r in rows[:size]
        ],
        more=len(rows) > size,
    )


@router.get("/entries")
def entries(
    start: date,
    end: date,
    page: Page = 0,
    category: Annotated[str | None, Query(max_length=120)] = None,
    s: Store = Depends(),
):
    return entry_rows(start, end, page, category, s, SIZE)


@router.get("/export")
def export(
    start: date,
    end: date,
    category: Annotated[str | None, Query(max_length=120)] = None,
    s: Store = Depends(),
):
    result = entry_rows(start, end, 0, category, s, 10000)
    if result["more"]:
        raise HTTPException(
            409, "Select a shorter period for exports over 10,000 rows."
        )
    return result
