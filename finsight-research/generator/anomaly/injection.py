"""Add transactions derived from genuine R2 rows, without relabelling any of them."""

from calendar import monthrange
from collections import Counter, defaultdict
from itertools import groupby
from typing import NamedTuple
from numpy.random import Generator
from ..config import CATEGORIES
from ..random_manager import RandomManager
from .plan import BLOCKS


class Evidence(NamedTuple):
    kind: str
    severity: str
    method: str
    source: str
    group: str


def quantile(values: list[int], percent: int) -> int:
    """Empirical nearest rank, including ties."""
    return sorted(values)[(len(values) * percent - 1) // 100]


def choose(rng: Generator, items: list):
    if not items:
        raise ValueError("no eligible historical support for requested injection")
    return items[int(rng.integers(len(items)))]


def shifted(
    rng: Generator, category: list[list[str]], recurring: bool
) -> tuple[int, str, str]:
    amounts = [int(r[4]) for r in category]
    q1, q3 = quantile(amounts, 25), quantile(amounts, 75)
    # Use a relative floor for nearly constant bills. Draw over
    # the mild / extreme fence intervals, in tenths of a robust scale.
    step = int(rng.integers(15, 41))
    spread = max(q3 - q1, q3 // 5, 1)
    if not recurring and rng.integers(2) and q1 > 1:
        return (
            max(1, q1 * 10 // (10 + step)),
            "lower_tail",
            "high" if step >= 30 else "moderate",
        )
    return (
        q3 + (step * spread + 9) // 10,
        "upper_fence",
        "high" if step >= 30 else "moderate",
    )


def synthesize(
    kind: str, rng: Generator, past: dict, current: list[list[str]], plan: dict
) -> list[tuple[list[str], Evidence]]:
    uid, profile, stamp = current[0][1:4]
    period = stamp[:7]
    y, m = map(int, period.split("-"))
    day = f"{period}-{int(rng.integers(1, monthrange(y, m)[1] + 1)):02}"
    group = f"{uid}-{period}-{kind}"
    result = []

    def emit(
        source: list[str], method: str, severity: str, amount: int, category: str = ""
    ) -> None:
        row = source.copy()
        row[3] = day
        row[4] = str(amount)
        if category:
            row[6] = row[7] = category
            row[8] = f"M-{uid}-{category}"
        result.append((row, Evidence(kind, severity, method, source[0], group)))

    purchases = CATEGORIES[profile]["purchases"].split()
    bills = CATEGORIES[profile]["bills"].split()
    if kind == "duplicate":
        source = choose(
            rng,
            [
                r
                for r in current
                if r[5] == "expense" and r[6] not in ("refund", "savings")
            ],
        )
        day = source[3]
        emit(source, "exact_copy", "moderate", int(source[4]))
    elif kind in ("amount", "recurring"):
        if kind == "recurring":
            choices = [cat for cat in bills if len(past[cat]) >= 3]
        else:
            candidates = {
                "personal": purchases,
                "business": purchases + ["customer_revenue", "service_revenue"],
                "merchant": ["cash_sale", "digital_sale"],
                "freelancer": ["project"],
            }[profile]
            choices = [
                cat
                for cat in candidates
                if len(past[cat]) >= plan["min_category_history"]
            ]
            if not choices:
                choices = [
                    cat
                    for cat in purchases
                    if len(past[cat]) >= plan["min_category_history"]
                ]
        history = past[choose(rng, choices)]
        source = choose(rng, history)
        amount, method, severity = shifted(rng, history, kind == "recurring")
        if amount == int(source[4]):
            amount += 1
        emit(source, method, severity, amount)
    elif kind == "unusual_category":
        expenses = [
            r
            for rows in past.values()
            for r in rows
            if r[5] == "expense" and r[6] not in ("refund", "savings")
        ]
        rare = [
            cat
            for cat in purchases
            if len(past[cat]) * 10000 <= len(expenses) * plan["rare_max_bp"]
        ]
        cat = choose(rng, rare)
        pool = [r for r in expenses if r[6] in purchases and r[6] != cat]
        threshold = quantile([int(r[4]) for r in pool], 75)
        source = choose(rng, [r for r in pool if int(r[4]) >= threshold])
        emit(
            source,
            "rare_reallocation",
            "high" if not past[cat] else "moderate",
            int(source[4]),
            cat,
        )
    else:
        size = BLOCKS[kind]

        def cutoff(rows: list) -> int:
            return quantile(list(Counter(r[3] for r in rows).values()), 95)

        if kind == "merchant_activity":
            pool = past["cash_sale"] + past["digital_sale"]
            method = "sales_surge"
        else:
            eligible = [
                c
                for c in purchases
                if len(past[c]) >= max(size, plan["min_category_history"])
                and cutoff(past[c]) < size
            ]
            pool = past[choose(rng, eligible)]
            method = "category_burst"
        q = cutoff(pool)
        if size <= q:
            raise ValueError(f"{group} block does not exceed prior active-day p95")
        for ix in rng.choice(len(pool), size=size, replace=False):
            source = pool[ix]
            emit(
                source, method, "high" if size >= 3 * q else "moderate", int(source[4])
            )
    return result


def enrich(
    rows: list[list[str]], assignments: dict, plan: dict, rate: int
) -> tuple[list[list[str]], dict[str, Evidence]]:
    past = defaultdict(list)
    rng = RandomManager(plan["seed"])
    result = []
    evidence = {}
    for offset, (_, month) in enumerate(groupby(rows, lambda r: r[3][:7])):
        current = list(month)
        batch = current.copy()
        for kind in assignments.get(offset, []):
            key = f"r3/{rate}/{kind}/{offset}"
            stream = rng.stream(current[0][1], key)
            for row, proof in synthesize(kind, stream, past, current, plan):
                # Continue R2 ordinals to preserve source IDs without encoding type.
                row[0] = f"T-{row[1]}-{row[3][:7]}-{len(batch) + 1}"
                batch.append(row)
                evidence[row[0]] = proof
        result.extend(sorted(batch, key=lambda r: r[3]))
        for row in current:
            past[row[6]].append(row)
    return result, evidence
