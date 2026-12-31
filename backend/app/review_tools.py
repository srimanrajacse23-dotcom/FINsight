"""Profile reports and explicit, non-posting approvals in the active workspace."""

import re
from collections import Counter
from datetime import date, datetime, timedelta
from types import SimpleNamespace
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import Field
from sqlalchemy import column, func, select, true
from sqlalchemy.dialects.postgresql import JSONB

from . import business, continuity, desk, market, receipts, vault, work
from .auth import now
from .ledger import shift, zone
from .models import profiles, users
from .planner import Profile
from .repository import Store, require
from .schemas import Input, Key, Name

router = APIRouter(prefix="/review-tools")


def today():
    return now().astimezone(zone).date()


def checked(amount):
    require(abs(amount) <= 9007199254740991, "Report exceeds amount limit")
    return amount


def tax_summary(rows, start, end):
    buckets = {}
    for r in rows:
        if r["kind"] != "Tax worksheet":
            continue
        d = datetime.fromisoformat(r["created"]).astimezone(zone).date()
        if not start <= d < end:
            continue
        _, base, rate, credit = r["values"]
        key = (d.isoformat()[:7], rate)
        t = buckets.setdefault(key, Counter())
        t["base"] += base
        t["output"] += r["metrics"]["Output tax"]
        t["credit"] += credit
    return [
        dict(
            month=k[0],
            rate=k[1],
            **{a: checked(b) for a, b in t.items()},
            net=checked(t["output"] - t["credit"]),
        )
        for k, t in sorted(buckets.items())
    ]


def statement(s, year):
    require(1900 <= year <= today().year, "Choose a valid year")
    start = date(year, 4, 1)
    end = date(year + 1, 4, 1)
    require(start <= today(), "This financial year has not started")
    books = business.books(s)
    opening = Counter()
    debit = Counter()
    credit = Counter()
    for row in books["journal"]:
        d = date.fromisoformat(row["day"])
        if d >= end:
            continue
        amount = row["amount"]
        if d < start:
            opening[row["debit"]] += amount
            opening[row["credit"]] -= amount
        else:
            debit[row["debit"]] += amount
            credit[row["credit"]] += amount
    retained = sum(opening.pop(k, 0) for k in ("Revenue", "Direct costs", "Overheads"))
    opening["Retained earnings"] = retained
    balances = Counter()
    accounts = []
    for k in sorted(set(opening) | set(debit) | set(credit)):
        balances[k] = checked(opening[k] + debit[k] - credit[k])
        accounts.append(
            dict(
                name=k,
                opening=checked(opening[k]),
                debit=checked(debit[k]),
                credit=checked(credit[k]),
                closing=balances[k],
            )
        )
    tax = tax_summary(desk.records(s, "business")["rows"], start, end)
    net = checked(-sum(balances[k] for k in ("Revenue", "Direct costs", "Overheads")))
    assets = checked(sum(balances[k] for k in ("Bank", "Cash", "Receivables")))
    due = checked(-balances["Payables"])
    errors = list(books["errors"])
    if assets != due - retained + net or sum(debit.values()) != sum(credit.values()):
        errors.append("Balance mismatch")
    return dict(
        year=year,
        accounts=accounts,
        profit=net,
        assets=assets,
        liabilities=due,
        retained=-retained,
        tax=tax,
        taxNet=checked(sum(t["net"] for t in tax)),
        errors=errors,
    )


@router.get("/year/{year}")
def annual(year: int, s: Store = Depends()):
    report = statement(s, year)
    records = work.preferences(s, "business").get("yearEnds", {}).get(str(year), [])
    closed = bool(records and "report" in records[-1])
    return dict(
        report=report,
        version=len(records),
        closed=closed,
        complete=today() >= date(year + 1, 4, 1),
        history=[{k: v for k, v in item.items() if k != "report"} for item in records],
        archived=records[-1]["report"] if closed else None,
        changed=closed and report != records[-1]["report"],
    )


class Close(Input):
    action: Literal["close", "reopen"]
    version: int = Field(strict=True, ge=0)
    note: Name
    report: dict


@router.post("/year/{year}")
def close(year: int, body: Close, s: Store = Depends()):
    data = annual(year, s)
    report = data["report"]
    require(
        data["version"] == body.version and body.report == report,
        "Report changed. Review it again.",
    )
    require(data["closed"] == (body.action == "reopen"), "Check current status")
    history = work.preferences(s, "business").get("yearEnds", {}).copy()
    records = list(history.get(str(year), []))
    require(len(records) < 50, "Review history limit reached")
    entry = dict(action=body.action, at=now().isoformat(), note=body.note)
    if body.action == "close":
        require(
            data["complete"]
            and not report["errors"]
            and (len(report["accounts"]) > 1 or report["tax"]),
            "Only close a completed, populated and reconciled year",
        )
        entry["report"] = report
    records.append(entry)
    history[str(year)] = records
    return work.change(s, "business", yearEnds=history)


def stats(assets):
    cost = checked(sum(a["cost"] for a in assets))
    value = checked(sum(a["value"] for a in assets))
    for a in assets:
        a["weight"] = a["value"] * 10000 // value if value else 0
    return dict(
        cost=cost,
        value=value,
        gain=value - cost,
        assets=assets,
        largest=max((a["weight"] for a in assets), default=0),
    )


@router.get("/portfolio")
def portfolio(s: Store = Depends()):
    rows = desk.records(s, "personal")["rows"]
    grouped = {}
    for r in rows:
        if r["kind"] != "Investments":
            continue
        name, cost, value = r["values"]
        row = grouped.setdefault(
            name.strip().casefold(), dict(name=name, cost=0, value=0)
        )
        row["cost"] += cost
        row["value"] += value
    assets = sorted(grouped.values(), key=lambda a: -a["value"])
    benchmarks = [
        dict(name=r["values"][0], excess=r["metrics"]["Excess over benchmark"])
        for r in rows
        if r["kind"] == "Investment benchmark"
    ]
    quotes = [
        q for q in continuity.prices(s)["prices"] if q["kind"] == "Gold API · observed"
    ]
    quotes.sort(key=lambda q: q["time"])
    latest = market.quote()
    ranges = []
    for days in (7, 30, 90):
        points = [
            q["price"]
            for q in quotes
            if today() - timedelta(days=days - 1)
            <= q["time"].astimezone(zone).date()
            <= today()
        ]
        if len(points) > 1:
            ranges.append(
                dict(
                    days=days,
                    count=len(points),
                    low=min(points),
                    high=max(points),
                    change=points[-1] - points[0],
                    drawdown=max(
                        (max(points[: i + 1]) - x) * 10000 // max(points[: i + 1])
                        for i, x in enumerate(points)
                    ),
                )
            )
    return dict(**stats(assets), benchmarks=benchmarks, quote=latest, ranges=ranges)


class Sign(Input):
    owner: Key
    id: Key
    member: Key | None = None
    action: Literal["offer", "sign", "decline", "withdraw"]
    name: Name
    version: int = Field(strict=True, ge=0)


@router.get("/contracts")
def contracts(s: Store = Depends()):
    sheet = desk.records(s, "freelancer")
    items = func.jsonb_each(profiles.c.preferences["agreements"]).table_valued(
        "key", column("value", JSONB)
    )
    inbox = (
        select(profiles.c.uid, items.c.value)
        .select_from(
            profiles.join(users, users.c.id == profiles.c.uid).join(items, true())
        )
        .where(
            profiles.c.kind == "freelancer",
            users.c.status == "active",
            items.c.value["member"].astext == s.uid,
            items.c.value["status"].astext != "withdrawn",
        )
    )
    incoming = [dict(owner=uid, **a) for uid, a in s.db.execute(inbox)]
    agreements = work.preferences(s, "freelancer").get("agreements", {})
    own = [
        dict(
            id=r["id"],
            terms=r["values"],
            status=r["status"],
            agreement=agreements.get(r["id"]),
        )
        for r in sheet["rows"]
        if r["kind"] == "Contracts"
    ]
    return dict(id=s.uid, own=own, incoming=incoming)


@router.post("/contracts")
def sign(b: Sign, s: Store = Depends()):
    mine = b.owner == s.uid
    require(mine == (b.action in ("offer", "withdraw")), "Check agreement role")
    if not mine:
        require(
            s.db.scalar(
                select(users.c.id)
                .where(users.c.id == b.owner, users.c.status == "active")
                .with_for_update(skip_locked=True)
            ),
            "Contract unavailable",
        )
    target = Store(SimpleNamespace(id=b.owner), s.db)
    agreements = work.preferences(target, "freelancer").get("agreements", {}).copy()
    sheet = desk.records(target, "freelancer")
    rows = list(sheet.get("rows", []))
    r = next((r for r in rows if r["id"] == b.id and r["kind"] == "Contracts"), None)
    require(r, "Contract unavailable")
    a = agreements.get(b.id, {})
    require(mine or a.get("member") == s.uid, "Contract unavailable")
    require(a.get("version", 0) == b.version, "Contract changed. Refresh first.")
    at = now().isoformat()
    if b.action == "offer":
        require(
            r["status"] in ("Saved", "Sent")
            and a.get("status") in (None, "declined", "withdrawn"),
            "Already offered or closed",
        )
        require(
            b.member
            and b.member != s.uid
            and s.db.scalar(
                select(users.c.id).where(
                    users.c.id == b.member, users.c.status == "active"
                )
            ),
            "Choose another account's signing ID",
        )
        a = dict(
            id=b.id,
            member=b.member,
            terms=r["values"],
            sender=b.name,
            offered=at,
            status="pending",
        )
        stage = "Sent"
    else:
        require(
            a.get("status") == "pending"
            and (mine or a["member"] == s.uid)
            and a["terms"] == r["values"]
            and r["status"] == "Sent",
            "Agreement unavailable",
        )
        a = dict(
            a,
            status={"sign": "signed", "decline": "declined", "withdraw": "withdrawn"}[
                b.action
            ],
            responder=b.name,
            responded=at,
        )
        stage = "Accepted" if b.action == "sign" else "Saved"
    agreements[b.id] = dict(a, version=b.version + 1)
    rows[rows.index(r)] = dict(
        r, status=stage, stages={**r.get("stages", {}), stage: at}
    )
    return work.change(
        target,
        "freelancer",
        agreements=agreements,
        desk=dict(version=sheet["version"] + 1, rows=rows),
    )


def extract(text):
    label = r"warranty|expires?|expiry|valid until"
    detail = "\n".join(
        line for line in text.splitlines() if not re.search(label, line, re.I)
    )
    shop, purchased, amount = receipts.extract_fields(detail)
    dates = set()
    spans = set()
    for line in text.splitlines():
        if not re.search(label, line, re.I):
            continue
        for match in receipts.day_pattern.finditer(line):
            if re.search(
                r"\b(from|start|starts|purchase)\b", line[: match.start()], re.I
            ):
                continue
            a, m, b = match.groups()
            try:
                dates.add(
                    date(int(a), int(m), int(b))
                    if len(a) == 4
                    else date(int(b), int(m), int(a))
                )
            except ValueError:
                pass
        for n, unit in re.findall(r"\b(\d{1,3})\s*[- ]?(year|month)s?\b", line, re.I):
            spans.add(int(n) * (12 if unit.lower() == "year" else 1))
    if not dates and purchased and len(spans) == 1 and 0 < min(spans) <= 240:
        dates.add(shift(purchased, min(spans), purchased.day))
    return dict(
        merchant=shop,
        purchase=purchased,
        amount=amount,
        expiry=next(iter(dates))
        if len(dates) == 1 and 1900 <= min(dates).year <= 2200
        else None,
    )


class Source(Input):
    text: str | None = Field(default=None, max_length=12000)


@router.post("/extract/{profile}/{key}")
def scan(profile: Profile, key: Key, body: Source, s: Store = Depends()):
    image = vault.view(profile, key, s)["image"]
    if body.text is not None:
        return extract(body.text)
    require(
        receipts.windows.allow((s.uid, "receipts"), 10)
        and receipts.ocr_slots.acquire(blocking=False),
        "Try extraction later",
    )
    try:
        return extract(receipts.recognize(image))
    finally:
        receipts.ocr_slots.release()


class Warranty(Input):
    expiry: date | None
    previous: date | None


@router.post("/warranty/{profile}/{key}")
def warranty(profile: Profile, key: Key, body: Warranty, s: Store = Depends()):
    vault.view(profile, key, s)
    p = s.uid if profile == "personal" else profile
    values = work.preferences(s, p).get("warranties", {}).copy()
    require(
        values.get(key) == (body.previous.isoformat() if body.previous else None),
        "Warranty changed. Refresh first.",
    )
    if body.expiry:
        require(1900 <= body.expiry.year <= 2200, "Check expiry date")
        values[key] = body.expiry.isoformat()
    else:
        values.pop(key, None)
    return work.change(s, p, warranties=values)


@router.get("/warranty/{profile}/{key}")
def current(profile: Profile, key: Key, s: Store = Depends()):
    vault.view(profile, key, s)
    return dict(
        expiry=work.preferences(s, s.uid if profile == "personal" else profile)
        .get("warranties", {})
        .get(key)
    )
