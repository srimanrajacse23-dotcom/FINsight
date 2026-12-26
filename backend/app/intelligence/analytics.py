"""Local calendar windows. End dates are exclusive and amounts are paise."""

from collections import Counter
from dataclasses import dataclass
from datetime import date, timedelta

from ..ledger import shift

DAY = timedelta(days=1)


def window(today, period, start=None, end=None):
    month = today.replace(day=1)
    if period == "custom":
        if (
            not start
            or not end
            or not date(1900, 1, 1) <= start <= end <= today
            or (end - start).days >= 366
        ):
            raise ValueError("Choose up to 366 days ending by today")
        return start, end + DAY, start - (end + DAY - start)
    if period == "week":
        first = today - timedelta(days=today.weekday())
        return first, today + DAY, first - 7 * DAY
    n = {"month": 1, "quarter": 3, "year": 12}[period]
    first = month.replace(month=1 + (month.month - 1) // n * n)
    return first, today + DAY, shift(first, -n, 1)


@dataclass(frozen=True)
class Event:
    day: date
    kind: str
    amount: int
    category: str = "Other"
    merchant: str = ""
    scheduled: bool = False

    @property
    def cost(self):
        return (
            self.amount
            if self.kind == "expense"
            else -self.amount
            if self.kind == "refund"
            else 0
        )


def ratio(n, d):
    return (1 if n >= 0 else -1) * (abs(n) * 10000 // d) if d > 0 else None


def delta(value, old):
    return dict(
        change=value - old,
        basis_points=ratio(value - old, old),
        direction="up" if value > old else "down" if value < old else "flat",
    )


def money(n):
    if n is None:
        return "Unavailable"
    return ("−" if n < 0 else "") + f"₹{abs(n) // 100:,}.{abs(n) % 100:02d}"


def summary(rows):
    income = sum(e.amount for e in rows if e.kind == "income")
    spent = sum(e.cost for e in rows)
    return dict(
        income=income,
        expenses=spent,
        net=income - spent,
        savings_rate=ratio(income - spent, income),
        count=len(rows),
    )


def group(rows, key="category"):
    totals = Counter()
    for e in rows:
        if e.cost:
            totals[getattr(e, key) or "Unspecified"] += e.cost
    return totals


def spending_class(category):
    if category in ("Housing", "Utilities", "Health"):
        return "Essential"
    if category in ("Shopping", "Entertainment"):
        return "Discretionary"
    return "Unclassified"


def report(rows, a, b, prior, limits):
    current = [e for e in rows if a <= e.day < b]
    previous = [e for e in rows if prior <= e.day < a]
    stats = summary(current)
    old = summary(previous)
    days = (b - a).days
    spent = stats["expenses"]
    daily = group(current, "day")
    cats = group(current)
    baseline = group(previous)
    merchants = group(current, "merchant")
    prev_merchants = group(previous, "merchant")
    frequency = Counter(
        e.merchant or "Unspecified" for e in current if e.kind == "expense"
    )
    gross = group([e for e in current if e.kind == "expense"], "merchant")
    classes = Counter()
    for k, v in cats.items():
        classes[spending_class(k)] += v
    monthly = []
    m = a.replace(day=1)
    while m < b:
        stop = shift(m, 1, 1)
        monthly.append(
            dict(
                label=m.strftime("%b %Y"),
                **summary([e for e in current if m <= e.day < stop]),
            )
        )
        m = stop

    def rank(values, prior_values, extra):
        return [
            dict(
                label=k,
                value=values[k],
                previous=prior_values[k],
                **delta(values[k], prior_values[k]),
                **extra(k),
            )
            for k in sorted(
                set(values) | set(prior_values), key=lambda k: (-values[k], k)
            )
        ]

    positive_mix = all(v >= 0 for v in cats.values())

    def cat(k):
        cap = limits.get(k)
        return dict(
            limit=cap,
            left=cap - cats[k] if cap else None,
            used=ratio(cats[k], cap) if cap else None,
            share=ratio(cats[k], spent) if positive_mix else None,
        )

    categories = rank(cats, baseline, cat)
    for k in sorted(limits.keys() - cats.keys() - baseline.keys()):
        categories.append(dict(label=k, value=0, previous=0, **delta(0, 0), **cat(k)))
    positive = [k for k in cats if cats[k] > 0]
    return dict(
        start=a,
        end=b - DAY,
        prior=prior,
        summary=stats,
        previous=old,
        comparisons={k: delta(stats[k], old[k]) for k in ("expenses", "income", "net")},
        averages={
            "Daily": spent // days,
            "Weekly pace": spent * 7 // days,
            "Per calendar month": spent // len(monthly),
        },
        highest=max(positive, key=cats.get, default=None),
        lowest=min(positive, key=cats.get, default=None),
        largest=[
            dict(label=f"{e.day} · {e.merchant or e.category}", value=e.amount)
            for e in sorted(
                (x for x in current if x.kind == "expense"), key=lambda x: -x.amount
            )[:5]
        ],
        classification=dict(classes),
        categories=categories,
        merchants=rank(
            merchants,
            prev_merchants,
            lambda k: dict(
                count=frequency[k],
                average=gross[k] // frequency[k] if frequency[k] else None,
            ),
        ),
        months=monthly,
        calendar=[dict(label=str(d), value=daily[d]) for d in sorted(daily)],
    )
