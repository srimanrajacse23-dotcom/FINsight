from collections import Counter
from datetime import timedelta

from ..ledger import shift, zone
from .analytics import group, ratio, summary


def commitments(bills, end, materialized=None):
    due = Counter()
    ids = materialized if materialized is not None else {b.id for b in bills}
    events = []
    for bill in bills:
        d = bill.due.astimezone(zone).date()
        while d < end:
            due[bill.category] += bill.amount
            events.append((d, bill.name, bill.amount))
            if bill.frequency == "once" or bill.id + "+" in ids:
                break
            d = (
                d + timedelta(days=7)
                if bill.frequency == "weekly"
                else shift(
                    d,
                    {"monthly": 1, "quarterly": 3, "yearly": 12}[bill.frequency],
                    bill.anchor,
                )
            )
    return due, sorted(events)


def forecast(today, current, months, balance, due):
    """Three previous month tails after the same day number, excluding paid bills."""
    history = [summary(rows) for rows in months]
    evidence = [
        dict(start=shift(today.replace(day=1), -i, 1), **h)
        for i, h in enumerate(history, 1)
    ]
    tails = [
        [e for e in rows if e.day.day > today.day and not e.scheduled]
        for rows in months
    ]
    ready = len(months) == 3 and all(
        any(e.kind == "expense" for e in m) for m in months
    )
    basis = dict(
        history=evidence,
        through=shift(today, 1, 1) - timedelta(days=1),
        confidence="limited" if ready else "insufficient",
        explanation="Mean spending after this day in each of three prior months, plus unpaid bills. Ranges use historical extremes. Future income is excluded unless recorded in all three months."
        if ready
        else "Need expenses in each of three prior months. Commitments are still included in available cash.",
    )
    if not ready:
        return dict(**basis, estimates={}, categories={})
    totals = summary(current)
    costs = [max(0, summary(t)["expenses"]) for t in tails]
    income = (
        [summary(t)["income"] for t in tails]
        if all(h["income"] for h in history)
        else [0] * 3
    )
    if today == basis["through"]:
        costs = income = [0] * 3
        tails = [[], [], []]
    bills = sum(due.values())
    low, mid, high = min(costs) + bills, sum(costs) // 3 + bills, max(costs) + bills
    flow = [min(income) - high, sum(income) // 3 - mid, max(income) - low]

    def estimate(values, base=0):
        return dict(
            zip(("low", "value", "high"), [base + x for x in values], strict=True)
        )

    cats = group(current)
    historical = [group(t) for t in tails]
    return dict(
        **basis,
        estimates={
            "Remaining spending": estimate([low, mid, high]),
            "Monthly expenses": estimate([low, mid, high], totals["expenses"]),
            "Month-end balance": estimate(flow, balance),
            "Monthly cash flow": estimate(flow, totals["net"]),
        },
        categories={
            k: estimate([min(a), sum(a) // 3, max(a)], cats[k] + due[k])
            for k in sorted(set(cats).union(due, *historical))
            for a in [[max(0, h[k]) for h in historical]]
        },
    )


def health(stats, history, limit, balance, reserved, earmarked, over=0):
    factors = []

    def add(label, value, why, tip):
        factors.append(
            dict(label=label, value=max(0, min(100, value)), why=why, tip=tip)
        )

    if limit and stats["count"]:
        add(
            "Budget",
            100 - max(over, stats["expenses"] - limit) * 100 // limit,
            "One point off per 1% of the monthly limit exceeded overall or across categories, whichever is greater.",
            "Review categories above their limits.",
        )
    if stats["income"]:
        add(
            "Savings",
            ratio(stats["net"], stats["income"]) // 20,
            "A 20% surplus reaches full points.",
            "Compare regular expenses with income.",
        )
    if len(history) == 3 and all(m["income"] for m in history):
        add(
            "Cash flow",
            100 * sum(m["net"] >= 0 for m in history) // 3,
            "Share of three prior months with nonnegative cash flow.",
            "Review months with a deficit.",
        )
    if reserved:
        add(
            "Commitments",
            (balance - earmarked) * 100 // reserved,
            "Share of unpaid bills covered by unreserved cash.",
            "Set aside upcoming bills first.",
        )
    if len(history) == 3 and all(m["expenses"] > 0 for m in history):
        add(
            "Reserve",
            (balance - earmarked - reserved)
            * 300
            // sum(m["expenses"] for m in history),
            "Free cash relative to one average month of expenses.",
            "Build a buffer as cash allows.",
        )
    return dict(
        score=sum(f["value"] for f in factors) // len(factors) if factors else None,
        factors=factors,
        method="Illustrative FINsight score. Equal weight for available factors only. Changes reflect balances, spending, income and the rolling history. Not a credit rating.",
    )
