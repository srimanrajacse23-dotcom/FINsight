from datetime import datetime, time

from sqlalchemy import and_, func, select

from .. import models as m
from ..auth import now
from ..ledger import shift, zone
from ..personal_plan import subscription_history
from .analytics import Event, report, summary, window
from .detection import insights
from .forecast import commitments, forecast, health


def events(s, start, end, reviewed=frozenset()):
    t = m.transactions
    original = t.alias()
    c = t.c
    q = (
        select(
            c.date,
            c.kind,
            c.amount,
            func.coalesce(original.c.category, c.category),
            func.coalesce(original.c.merchant, c.merchant),
            func.coalesce(c.bill, original.c.bill),
            func.coalesce(original.c.id, c.id),
            func.coalesce(original.c.revision, c.revision),
        )
        .select_from(
            t.outerjoin(
                original, and_(original.c.uid == c.uid, original.c.id == c.expense)
            )
        )
        .where(
            c.uid == s.uid,
            c.status == "posted",
            c.kind != "transfer",
            c.date >= datetime.combine(start, time.min, zone),
            c.date < datetime.combine(end, time.min, zone),
        )
        .order_by(c.date, c.id)
    )
    return [
        Event(
            d.astimezone(zone).date(),
            kind,
            value,
            cat or "Other",
            shop,
            bool(bill) or (key, revision) in reviewed,
        )
        for d, kind, value, cat, shop, bill, key, revision in s.db.execute(q)
    ]


def build(s, period="month", start=None, end=None, *, as_of=None):
    instant = (as_of or now()).astimezone(zone)
    today = instant.date()
    first = today.replace(day=1)
    stop = shift(first, 1, 1)
    a, b, prior = window(today, period, start, end)
    if period != "month":
        return report(events(s, prior, b), a, b, prior, {})
    budgets = s.rows(
        m.budgets,
        m.budgets.c.status == "active",
        m.budgets.c.start == datetime.combine(first, time.min, zone),
    )
    active = budgets[0] if budgets else None
    limits = (
        {
            r.name: r.amount
            for r in s.rows(m.categories, m.categories.c.budget == active.id)
        }
        if active
        else {}
    )
    rows = events(s, shift(first, -6, 1), b, subscription_history(s))
    result = report(rows, a, b, prior, limits)
    current = [e for e in rows if e.day >= first]
    buckets = {}
    for event in rows:
        buckets.setdefault(event.day.replace(day=1), []).append(event)
    months = [buckets.get(shift(first, -i, 1), []) for i in range(1, 7)]
    result["months"] = [
        dict(label=shift(first, -i, 1).strftime("%b %Y"), **summary(months[i - 1]))
        for i in range(6, 0, -1)
    ] + result["months"]
    balance = int(
        s.db.scalar(
            select(func.sum(m.accounts.c.balance)).where(m.accounts.c.uid == s.uid)
        )
        or 0
    )
    goals = s.rows(m.goals, m.goals.c.status != "archived")
    earmarked = sum(g.saved for g in goals)
    schedules = s.rows(m.bills, m.bills.c.status != "archived")
    bills = [b for b in schedules if b.status == "active"]
    due, upcoming = commitments(bills, stop, {b.id for b in schedules})
    reserved = sum(due.values())
    projection = forecast(today, current, months[:3], balance, due)
    stats = result["summary"]
    cap = active.amount if active else None
    left = cap - stats["expenses"] if cap else None
    free = balance - earmarked
    available = min(free, left if cap else free) - reserved
    estimates = projection["estimates"]
    allowance = 0
    if estimates:
        headroom = estimates["Month-end balance"]["low"] - earmarked
        if cap:
            headroom = min(headroom, cap - estimates["Monthly expenses"]["high"])
        allowance = max(0, min(headroom, available, stats["net"]) // 2)
    over = sum(max(0, -c["left"]) for c in result["categories"] if c["limit"])
    score = health(
        stats, projection["history"], cap, balance, reserved, earmarked, over
    )
    feed = insights(
        instant,
        current,
        months[:3],
        result,
        limits,
        cap,
        projection,
        available,
        goals,
        allowance,
    )
    states = {
        r.id: r.status
        for r in s.rows(
            m.insight_history, m.insight_history.c.id.in_([i["id"] for i in feed])
        )
    }
    alerts = [
        dict(i, saved=states.get(i["id"]) == "saved")
        for i in feed
        if states.get(i["id"]) != "dismissed"
    ]
    previous_caps = {
        v.start.astimezone(zone).date(): v.amount
        for v in s.rows(
            m.budgets,
            m.budgets.c.status == "active",
            m.budgets.c.start >= datetime.combine(shift(first, -6, 1), time.min, zone),
        )
    }
    for i, month in enumerate(result["months"]):
        month["limit"] = previous_caps.get(shift(first, i - 6, 1))
    result.update(
        balance=balance,
        reserved=reserved,
        earmarked=earmarked,
        available=available,
        limit=cap,
        remaining=left,
        allowance=allowance,
        commitments=[
            dict(day=d, label=name, value=value) for d, name, value in upcoming
        ],
        upcoming=[
            dict(day=r.due.astimezone(zone).date(), label=r.name, value=r.amount)
            for r in sorted(bills, key=lambda r: r.due)[:6]
        ],
        forecast=projection,
        health=score,
        insights=alerts,
    )
    return result
