"""Account allocations over existing work registers. Only new postings affect cash flow."""

import re
from collections import Counter
from datetime import date, datetime, time
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import Field

from . import receipts, work
from .auth import now
from .ledger import zone
from .models import plans, work_entries
from .planner import records
from .repository import Store, require
from .schemas import Amount, Input, Key, Name
from .work import Profile

router = APIRouter(prefix="/treasury")
MAX = 9007199254740991


class Movement(Input):
    account: Name
    category: Name
    label: Name
    day: date
    amount: Amount
    kind: Literal["income", "expense"]
    reference: Key | None = None


class Action(Input):
    id: Key
    action: Literal[
        "account", "transfer", "budget", "post", "allocate", "match", "reconcile"
    ]
    account: Name
    target: Name | None = None
    amount: int = Field(default=0, strict=True, ge=0, le=999999999999)
    category: Name = "Other"
    row: Movement | None = None
    confirm: bool = Field(default=False, strict=True)


def load(s, p):
    events = records(s, "funds-" + p)
    today = now().astimezone(zone).date()
    month = str(today)[:7]
    balances = Counter({"Main": 0})
    caps = {}
    lines = {}
    checks = {}
    references = {}

    def add(key, label, day, value):
        lines[key] = dict(
            key=key,
            label=label,
            day=str(day),
            amount=value,
            category="Other",
            account="Main",
            reference=None,
        )

    for r in s.rows(work_entries, work_entries.c.profile == p):
        add(
            "w" + r.id,
            r.label,
            r.posted.astimezone(zone).date(),
            r.amount if r.kind == work.kinds[p][0] else -r.amount,
        )
    if p == "merchant":
        for r in s.rows(plans, plans.c.profile == p, plans.c.kind == "x_cost"):
            add(
                "c" + r.id,
                r.details.get("name", "Operating cost"),
                r.created.astimezone(zone).date(),
                -r.details["amount"],
            )
    for r in events:
        d = r.details
        a = d["account"]
        if r.kind == "account":
            balances[a] = d["amount"]
        elif r.kind == "transfer":
            balances[a] -= d["amount"]
            balances[d["target"]] += d["amount"]
        elif r.kind == "budget" and d["month"] == month:
            caps[d["category"]] = d["amount"]
        elif r.kind in ("post", "allocate", "match"):
            item = lines[d["target"]]
            item.update(account=a, category=d["category"])
            if d.get("row") and d["row"]["reference"]:
                ref = d["row"]["reference"]
                references[(a, ref)] = d["row"]
                item["reference"] = ref
        elif r.kind == "reconcile":
            checks[a] = dict(day=d["day"], counted=d["amount"], expected=d["expected"])
    spent = Counter()
    for item in lines.values():
        balances[item["account"]] += item["amount"]
        if item["amount"] < 0 and item["day"][:7] == month:
            spent[item["category"]] -= item["amount"]
    require(
        sum(abs(x) for x in balances.values()) <= MAX and sum(spent.values()) <= MAX,
        "Balance limit reached",
    )
    return (
        dict(
            today=today,
            month=month,
            accounts=dict(balances),
            checks=checks,
            budgets=[
                dict(category=k, limit=caps.get(k, 0), spent=spent[k])
                for k in sorted(set(caps) | set(spent))
            ],
            items=sorted(lines.values(), key=lambda x: x["day"], reverse=True),
            transfers=[
                dict(
                    source=r.details["account"],
                    destination=r.details["target"],
                    day=r.details["day"],
                    amount=r.details["amount"],
                )
                for r in reversed(events)
                if r.kind == "transfer"
            ],
        ),
        references,
        events,
    )


@router.get("/{profile}")
def book(profile: Profile, s: Store = Depends()):
    return load(s, profile)[0]


@router.post("/{profile}/extract")
def extract(profile: Profile, body: receipts.Receipt, s: Store = Depends()):
    name, day, amount = receipts.parse_receipt(body, s)
    category = next(
        (
            k
            for k, v in receipts.categories.items()
            if re.search(rf"\b(?:{v})\b", name or "", re.I)
        ),
        "Other",
    )
    return dict(label=name or "", day=day, amount=amount, category=category)


def matches(data, row):
    value = row.amount if row.kind == "income" else -row.amount
    return [
        x
        for x in data["items"]
        if x["day"] == str(row.day)
        and x["amount"] == value
        and x["account"] == row.account
    ]


@router.post("/{profile}")
def save(profile: Profile, body: Action, s: Store = Depends()):
    data, refs, events = load(s, profile)
    a = body.account
    op = body.action
    payload = body.model_dump(mode="json")
    key = "funds-" + profile + "-" + body.id
    old = s.one(plans, key, True)
    if old:
        require(
            old.profile == "funds-" + profile and old.details["request"] == payload,
            "Request already used",
        )
        return {"ok": True}
    require(len(events) < 10000, "Account history full")
    balances = data["accounts"]
    d = dict(payload, request=payload, day=str(data["today"]), month=data["month"])
    if op == "account":
        require(
            len(balances) < 50 and a.casefold() not in {k.casefold() for k in balances},
            "Choose a unique account name",
        )
    else:
        require(a in balances, "Unknown account")
    if op == "transfer":
        require(
            body.target in balances
            and a != body.target
            and 0 < body.amount <= balances[a],
            "Check destination and available balance",
        )
    if op == "reconcile":
        d["expected"] = balances[a]
    if op in ("allocate", "match"):
        item = next((x for x in data["items"] if x["key"] == body.target), None)
        require(item and not item["reference"], "Entry already matched or missing")
    row = body.row
    require(bool(row) == (op in ("post", "match")))
    if row:
        require(
            a == row.account and date(1900, 1, 1) <= row.day <= data["today"],
            "Check account and date",
        )
        d["category"] = row.category
        if row.reference:
            require(
                (a, row.reference) not in refs, "Statement reference already matched"
            )
        candidates = matches(data, row)
        if op == "match":
            require(
                row.reference and item in candidates, "Check date, account and amount"
            )
        else:
            require(
                not candidates or body.confirm,
                "Possible duplicate. Review matching rows first.",
            )
            posted = datetime.combine(row.day, time.min, zone)
            if profile == "merchant" and row.kind == "expense":
                n = len(records(s, profile))
                require(n < 5000, "Register full")
                s.add(
                    plans,
                    id="cost-" + key,
                    profile=profile,
                    kind="x_cost",
                    created=posted,
                    sequence=n + 1,
                    details=dict(name=row.label, amount=row.amount),
                )
                d["target"] = "ccost-" + key
            else:
                require(
                    sum(abs(x["amount"]) for x in data["items"]) + row.amount <= MAX
                )
                s.add(
                    work_entries,
                    id=key,
                    profile=profile,
                    kind=work.kinds[profile][int(row.kind == "expense")],
                    amount=row.amount,
                    label=row.label,
                    posted=posted,
                )
                d["target"] = "w" + key
    s.add(
        plans,
        id=key,
        profile="funds-" + profile,
        kind=op,
        sequence=len(events) + 1,
        details=d,
    )
    load(s, profile)
    return s.save({"ok": True})
