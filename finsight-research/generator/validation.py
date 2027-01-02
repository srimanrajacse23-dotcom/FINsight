"""Independent, bounded-memory audit of the serialized tables."""

import csv
from datetime import date
from itertools import chain
from pathlib import Path
from typing import Iterator

from .behaviour import month
from .config import Config, PROFILES, CATEGORIES
from .dataset import TABLES, ranges

CREDITS = {
    "personal": {"salary", "bonus"},
    "business": {"customer_revenue", "service_revenue"},
    "freelancer": {"advance", "project"},
    "merchant": {"cash_sale", "digital_sale"},
}
EXTRA = {
    "personal": {"savings", "loan", "emergency"},
    "business": {"loan"},
    "freelancer": set(),
    "merchant": {"refund", "inventory", "supplier"},
}


def check(ok: bool, where: str) -> None:
    if not ok:
        raise ValueError(f"dataset validation failed: {where}")


def read(path: Path, header: list[str]) -> Iterator[list[str]]:
    with path.open(encoding="utf-8", newline="") as f:
        rows = csv.reader(f)
        check(next(rows, None) == header, path.name + " header")
        for row in rows:
            if len(row) != len(header) or not all(v.strip() for v in row):
                raise ValueError(
                    f"{path.name} missing or extra fields at line {rows.line_num}"
                )
            yield row


def validate(config: Config, folder: Path) -> dict:
    from .engine import allocate

    users = list(read(folder / "users.csv", ["user_id", "profile", "fictional"]))
    check(
        users == [[u, p, "true"] for u, p in allocate(config)],
        "user ID, assignment or fictional flag",
    )
    tx, summaries, events = (
        read(folder / name, header) for name, header in TABLES.items()
    )
    start = date.fromisoformat(config.behaviour["start_date"])
    totals = {
        p: dict(transactions=0, income_paise=0, expenses_paise=0) for p in PROFILES
    }
    splits = dict.fromkeys(config.split, 0)
    periods = ranges(config)
    count = event_count = 0
    earliest = periods["testing"][1]
    latest = ""
    for uid, p, _ in users:
        bills = set(CATEGORIES[p]["bills"].split())
        allowed = (
            bills | set(CATEGORIES[p]["purchases"].split()) | CREDITS[p] | EXTRA[p]
        )
        for offset in range(config.months):
            first = month(start, offset)
            period = first.isoformat()[:7]
            split = next(
                k for k, (a, b) in periods.items() if a <= first.isoformat() < b
            )
            summary = next(summaries, [])
            check(
                summary[:3] == [uid, p, period],
                f"missing or unordered summary {uid} {period}",
            )
            n = int(summary[-1])
            income = expense = saved = 0
            last = first
            sales = {}
            for i in range(1, n + 1):
                key = f"{uid}-{period}-{i}"
                row = next(tx, None)
                if row is None:
                    raise ValueError(f"missing transaction {key}")
                (
                    tid,
                    user,
                    profile,
                    stamp,
                    raw,
                    direction,
                    cat,
                    detail,
                    party,
                    method,
                    rec,
                    anomaly,
                    eid,
                    fictional,
                ) = row
                check(
                    [tid, user, profile, eid, anomaly, fictional]
                    == ["T-" + key, uid, p, "E-" + key, "false", "true"],
                    key + " identity",
                )
                day = date.fromisoformat(stamp)
                check(
                    stamp == day.isoformat() and stamp[:7] == period and day >= last,
                    key + " date",
                )
                last = day
                earliest = min(earliest, stamp)
                latest = max(latest, stamp)
                check(
                    raw.isascii() and raw.isdecimal() and int(raw) > 0,
                    key + " positive paise",
                )
                amount = int(raw)
                check(
                    cat in allowed
                    and method in {"cash", "digital"}
                    and party.startswith(f"M-{uid}-"),
                    key + " classification",
                )
                check(
                    rec == str(cat in bills | {"salary", "loan", "savings"}).lower(),
                    key + " recurring",
                )
                expected = "income" if cat in CREDITS[p] else "expense"
                check(direction == expected, key + " direction")
                if direction == "income":
                    income += amount
                else:
                    expense += amount
                if cat == "savings":
                    saved += amount
                kind = cat
                if cat in {"cash_sale", "digital_sale"}:
                    check(
                        detail not in sales and cat == method + "_sale", key + " sale"
                    )
                    sales[detail] = (amount, method, stamp, party)
                elif cat == "refund":
                    check(
                        sales.pop(detail, None) == (amount, method, stamp, party),
                        key + " unmatched refund",
                    )
                elif cat == "project":
                    due = date.fromisoformat(detail.split("_due_")[-1])
                    check(start <= due <= day, key + " due date")
                    if day > due:
                        kind = "delayed_payment"
                event = next(events, None)
                check(
                    event
                    == [
                        eid,
                        uid,
                        kind,
                        stamp,
                        raw,
                        "high" if kind == "emergency" else "info",
                        detail,
                    ],
                    key + " event",
                )
                event_count += 1
            if p == "personal":
                from .behaviour import Behaviour, scale

                if offset == 0:
                    budget = scale(
                        config.behaviour[p]["budget_paise"],
                        Behaviour(config, uid, p).size,
                    )
                if expense - saved > budget:
                    check(
                        next(events, None)
                        == [
                            f"B-{uid}-{period}",
                            uid,
                            "budget_overrun",
                            last.isoformat(),
                            str(expense - saved - budget),
                            "warning",
                            f"limit_{budget}",
                        ],
                        uid + " budget overrun",
                    )
                    event_count += 1
            check(
                n >= 0
                and summary[3:]
                == list(map(str, [income, expense, income - expense, saved, n])),
                uid + " reconciliation " + period,
            )
            count += n
            splits[split] += n
            totals[p]["transactions"] += n
            totals[p]["income_paise"] += income
            totals[p]["expenses_paise"] += expense
    check(
        next(chain(tx, summaries, events), None) is None, "unexpected trailing records"
    )
    check(count >= config.minimum_transactions, "minimum_transactions not met")
    return dict(
        synthetic=True,
        status="passed",
        users=len(users),
        transactions=count,
        monthly_summaries=len(users) * config.months,
        events=event_count,
        profiles=totals,
        split_counts=splits,
        first_date=earliest or None,
        last_date=latest or None,
        income_paise=sum(t["income_paise"] for t in totals.values()),
        expenses_paise=sum(t["expenses_paise"] for t in totals.values()),
    )
