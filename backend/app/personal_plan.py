"""Personal planning links. The existing bills ledger alone owns cash commitments."""

from collections import defaultdict
from datetime import date, datetime, time, timedelta
from hashlib import sha256
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import Field

from .auth import new_id, now
from .ledger import shift, zone
from .models import bills, payments, plans, transactions
from .repository import Store, require
from .schemas import Amount, Input, Key, Name

router = APIRouter(prefix="/personal-plan")
PROFILE = "life"


class Debt(Input):
    id: Key
    name: Name
    principal: Amount
    rate: int = Field(strict=True, ge=0, le=10000)
    payment: Amount
    due: date


class Subscription(Input):
    id: Key
    name: Name
    amount: Amount
    frequency: Literal["weekly", "monthly", "quarterly", "yearly"]
    due: date
    evidence: Key | None = None


def instalments(body):
    remaining = body.principal
    for offset in range(480):
        interest = (remaining * body.rate + 60000) // 120000
        principal = min(remaining, body.payment - interest)
        require(principal > 0, "The payment must exceed monthly interest.")
        yield shift(body.due, offset, body.due.day), principal, principal + interest
        remaining -= principal
        if not remaining:
            return
    require(False, "Increase the payment to finish within 480 months.")


def ensure_editable(s, bill):
    if bill.category == "Debt":
        linked = s.db.scalar(
            s.query(plans)
            .with_only_columns(plans.c.id)
            .where(
                plans.c.profile == PROFILE,
                plans.c.kind == "debt",
                plans.c.details["shares"].has_key(bill.id),
            )
        )
        require(not linked, "Manage this instalment from the debt tracker.")


def records(s):
    return s.rows(plans, plans.c.profile == PROFILE)


def store(s, body, kind, **links):
    rows = records(s)
    require(len(rows) < 5000, "Planning record limit reached")
    s.add(
        plans,
        id=body.id,
        profile=PROFILE,
        sequence=len(rows) + 1,
        kind=kind,
        details=dict(input=body.model_dump(mode="json"), **links),
    )
    return s.save(dict(id=body.id))


def replay(s, body, kind):
    require(1900 <= body.due.year <= 2200, "Check the due date.")
    old = s.one(plans, body.id, True)
    if old:
        require(
            old.profile == PROFILE
            and old.kind == kind
            and old.details["input"] == body.model_dump(mode="json"),
            "Reference already used.",
        )
        return True
    return False


def label(value):
    return " ".join(value.casefold().split())


@router.post("/debts")
def track(body: Debt, s: Store = Depends()):
    if replay(s, body, "debt"):
        return dict(id=body.id)
    existing = s.rows(bills, bills.c.status.in_(("active", "paused")))
    require(
        not any(label(b.name) == label(body.name) for b in existing),
        "An obligation with this name already exists. Check the bill calendar first.",
    )
    shares = {}
    rows = []
    for due, principal, payment in instalments(body):
        key = new_id()
        shares[key] = principal
        rows.append(
            dict(
                uid=s.uid,
                id=key,
                amount=payment,
                name=body.name,
                category="Debt",
                frequency="once",
                due=datetime.combine(due, time.min, zone),
                anchor=due.day,
            )
        )
    require(len(rows) + len(existing) <= 5000, "Active schedule limit reached.")
    s.db.execute(bills.insert(), rows)
    return store(s, body, "debt", shares=shares)


@router.post("/debts/{key}/stop")
def stop(key: str, s: Store = Depends()):
    row = s.one(plans, key)
    require(row.profile == PROFILE and row.kind == "debt")
    keys = list(row.details["shares"])
    require(
        not s.rows(payments, payments.c.bill.in_(keys), payments.c.status == "pending"),
        "Resolve pending payments first.",
    )
    s.db.execute(
        bills.update()
        .where(bills.c.uid == s.uid, bills.c.id.in_(keys), bills.c.status == "active")
        .values(status="ended", updated=now())
    )
    return s.save(dict(id=key))


def cadence(days):
    a, b, c = days
    if (b - a).days == (c - b).days == 7:
        return "weekly", c + timedelta(days=7)
    for name, months in (("monthly", 1), ("quarterly", 3), ("yearly", 12)):
        anchor = max(d.day for d in days)
        if all(
            abs((shift(x, months, anchor) - y).days) <= 2 for x, y in ((a, b), (b, c))
        ):
            return name, shift(c, months, anchor)
    return None


def patterns(s, scheduled):
    """Suggest only a recent run of three equal, unreimbursed, unscheduled charges."""
    today = now().astimezone(zone).date()
    t = transactions.c
    rows = (
        s.db.execute(
            s.query(transactions)
            .with_only_columns(
                t.id,
                t.kind,
                t.merchant,
                t.description,
                t.amount,
                t.date,
                t.expense,
                t.revision,
            )
            .where(
                t.status == "posted",
                t.bill.is_(None),
                t.kind.in_(("expense", "refund")),
                t.date
                >= datetime.combine(shift(today, -37, today.day), time.min, zone),
            )
            .order_by(t.date, t.id)
        )
        .mappings()
        .all()
    )
    refunded = {r.expense for r in rows if r.kind == "refund"}
    groups = defaultdict(list)
    for r in rows:
        if r.kind == "expense" and r.id not in refunded:
            name = (r.merchant or r.description).strip()
            if name and label(name) not in scheduled:
                groups[(label(name), r.amount)].append(r)
    for (_, amount), events in groups.items():
        if len(events) < 3:
            continue
        recent = events[-3:]
        days = [e.date.astimezone(zone).date() for e in recent]
        pattern = cadence(days)
        if pattern and pattern[1] >= today:
            # Link the whole contiguous run in the three-month forecast
            # sample, including earlier weekly charges. Keep isolated charges.
            since = shift(today.replace(day=1), -3, 1)
            for previous in reversed(events[:-3]):
                day = previous.date.astimezone(zone).date()
                if day < since:
                    break
                earlier = cadence([day, days[0], days[1]])
                if not earlier or earlier[0] != pattern[0]:
                    break
                recent.insert(0, previous)
                days.insert(0, day)
            latest = recent[-1]
            version = [(r.id, r.revision) for r in recent]
            yield (
                dict(
                    name=latest.merchant or latest.description,
                    amount=amount,
                    frequency=pattern[0],
                    due=pattern[1],
                    history=days,
                    evidence=sha256(repr(version).encode()).hexdigest(),
                ),
                recent,
            )


@router.post("/subscriptions")
def subscribe(body: Subscription, s: Store = Depends()):
    if replay(s, body, "subscription"):
        return dict(id=body.id)
    existing = s.rows(bills, bills.c.status.in_(("active", "paused")))
    require(
        not any(label(b.name) == label(body.name) for b in existing),
        "This name is already scheduled. Check active and paused bills.",
    )
    matches = {}
    if body.evidence:
        for item, recent in patterns(s, set()):
            if (
                item["evidence"] == body.evidence
                and item["name"] == body.name
                and item["amount"] == body.amount
                and item["frequency"] == body.frequency
            ):
                matches = {r.id: r.revision for r in recent}
                break
        require(matches, "Pattern changed. Refresh before reviewing it again.")
    bill = s.add(
        bills,
        amount=body.amount,
        name=body.name,
        category="Subscriptions",
        frequency=body.frequency,
        due=datetime.combine(body.due, time.min, zone),
        anchor=body.due.day,
    )
    return store(s, body, "subscription", bill=bill.id, matches=matches)


def subscription_history(s):
    """Keep reviewed historical charges out of ordinary spending forecasts."""
    return {
        (key, revision)
        for row in s.rows(
            plans, plans.c.profile == PROFILE, plans.c.kind == "subscription"
        )
        for key, revision in row.details["matches"].items()
    }


def due_item(b, pending):
    return dict(
        id=b.id,
        name=b.name,
        amount=b.amount,
        frequency=b.frequency,
        due=b.due.astimezone(zone).date(),
        paused=b.status == "paused",
        pending=pending.get(b.id),
    )


@router.get("")
def overview(s: Store = Depends()):
    items = s.rows(bills)
    index = {b.id: b for b in items}
    pending = {
        p.bill: p.id
        for p in s.rows(
            payments, payments.c.status == "pending", payments.c.bill.is_not(None)
        )
    }
    debts = []
    for row in records(s):
        if row.kind != "debt":
            continue
        d = row.details["input"]
        shares = row.details["shares"]
        unpaid = sorted(
            (index[key] for key in shares if index[key].status == "active"),
            key=lambda b: b.due,
        )
        remaining = sum(shares[b.id] for b in unpaid)
        debts.append(
            dict(
                **d,
                outstanding=remaining,
                interest=sum(b.amount for b in unpaid) - remaining,
                count=len(unpaid),
                next=due_item(unpaid[0], pending) if unpaid else None,
                stopped=any(index[key].status == "ended" for key in shares),
            )
        )
    repeats = [
        dict(**due_item(b, pending), annual=b.id + "+" not in index)
        for b in sorted(items, key=lambda b: b.due)
        if b.frequency != "once" and b.status in ("active", "paused")
    ]
    known = {
        label(b.name) for b in items if b.frequency != "once" or b.status == "active"
    }
    return dict(
        debts=debts,
        renewals=repeats,
        suggestions=[item for item, _ in patterns(s, known)],
    )
