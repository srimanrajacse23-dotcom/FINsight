"""Day-close observations. No intra-day ordering or label arguments."""

from collections import Counter, defaultdict, deque
from statistics import median
from itertools import groupby
from math import log1p, sqrt
from time import perf_counter
from typing import NamedTuple
import numpy as np
from generator.config import PROFILES
from experiments.r4.data_loader import VOCAB


class Event(NamedTuple):
    day: int
    amount: int
    category: str
    party: str
    method: str
    recurring: bool
    expense: bool


def robust(values, floor):
    m = median(values)
    return m, max(floor, 1.4826 * median(abs(x - m) for x in values))


def references(x, profiles, c):
    refs = {}
    for p in [-1, *range(len(PROFILES))]:
        for cat in np.unique(x[:, 1]):
            a = x[(x[:, 1] == cat) & ((profiles == p) | (p == -1)), 0]
            if len(a) >= c["history"]["minimum"]:
                refs[p, VOCAB[cat]] = robust(
                    np.log1p(a).tolist(), c["history"]["floor"]
                )
    refs[-1, None] = robust(np.log1p(x[:, 0]).tolist(), c["history"]["floor"])
    return refs


def match(e, batch, c):
    if not e.expense:
        return 0.0
    weights = dict(zip(c["fields"], c["weights"], strict=True))

    def similarity(other):
        if (
            other is e
            or not other.expense
            or e.day != other.day
            or e.amount != other.amount
        ):
            return 0.0
        return sum(
            w for k, w in weights.items() if getattr(e, k) == getattr(other, k)
        ) / sum(weights.values())

    return max(map(similarity, batch), default=0.0) * (
        c["recurring_factor"] if e.recurring else 1
    )


def cycle(e, hist, t, floor):
    if not e.recurring or not e.expense or len(hist) < t["min_cycles"]:
        return (0.0, 0, 0)
    gaps = [b.day - a.day for a, b in zip(hist, hist[1:])]
    period, spread = robust(gaps, 1)
    if period <= 0 or spread > t["max_gap_mad"]:
        return (0.0, 0, 0)
    m, s = robust([log1p(a.amount) for a in hist], floor)
    diff = e.day - hist[-1].day - period
    return (
        max(
            abs(log1p(e.amount) - m) / s,
            max(0, abs(diff) - t["tolerance_days"]) / spread,
        ),
        int(diff > t["tolerance_days"]),
        int(diff < -t["tolerance_days"]),
    )


def history(events, p, refs, c, start, clock):
    h = c["history"]
    days = h["days"]
    past = defaultdict(lambda: deque(maxlen=h["window"]))
    rec = defaultdict(lambda: deque(maxlen=h["window"]))
    daily = deque(maxlen=days)
    merchant = PROFILES[p] == "merchant"
    last = None
    for day, rows in groupby(events, key=lambda e: e.day):
        batch = list(rows)
        if last is not None:
            if day <= last:
                raise ValueError("unordered dates")
            daily.extend([(0,) * 6] * min(days, day - last - 1))
        last = day
        counts = Counter(e.category for e in batch)
        spent = sum(e.amount for e in batch if e.expense)
        sales = [e for e in batch if e.category in ("cash_sale", "digital_sale")]
        current = (
            len(batch),
            spent,
            len(sales),
            sum(e.amount for e in sales),
            counts["refund"],
            sum(e.method == "cash" for e in sales),
        )
        if day >= start:
            tick = perf_counter()
            dup = [match(e, batch, c["duplicate"]) for e in batch]
            clock["duplicate"] += perf_counter() - tick
            tick = perf_counter()
            freq = burst = activity = 0.0
            if len(daily) >= h["minimum"]:
                series = list(zip(*daily))

                def excess(i):
                    a = series[i]
                    expected = max(
                        sum(a) / len(a),
                        sum(a[-h["monthly"] :]) / min(len(a), h["monthly"]),
                    )
                    if i in (1, 3):
                        return max(0, log1p(current[i]) - log1p(expected))
                    return max(0, current[i] - expected) / sqrt(1 + expected)

                freq = excess(0)
                burst = excess(1)
                w, b = h["weekly"], h["monthly"]
                if len(daily) >= b:
                    for i in (0, 1):
                        expected = sum(series[i][-b:]) * w / b
                        change = current[i] + sum(series[i][-w + 1 :]) - expected
                        if i == 0:
                            freq = max(freq, change / sqrt(1 + expected))
                        else:
                            burst = max(burst, change / (1 + expected))
                if merchant:
                    share = (sum(series[5]) + 1) / (sum(series[2]) + 2)
                    activity = max(
                        excess(2),
                        excess(3),
                        excess(4),
                        abs(current[5] - share * len(sales))
                        / sqrt(1 + len(sales) * share * (1 - share)),
                    )
            clock["temporal"] += perf_counter() - tick
            for e, d in zip(batch, dup):
                tick = perf_counter()
                key = e.category, e.expense
                m, s = refs.get((-1, e.category), refs[-1, None])
                z = log1p(e.amount)
                global_z = abs(z - m) / s
                pm, ps = refs.get((p, e.category), (m, s))
                base = abs(z - pm) / ps
                hist = past[key]
                if len(hist) >= h["minimum"]:
                    um, us = robust(hist, h["floor"])
                    user = abs(z - um) / us
                    source = "user"
                elif "profile" in h["fallback"] and (p, e.category) in refs:
                    user, source = base, "profile"
                else:
                    user, source = global_z, "global"
                clock["amount"] += perf_counter() - tick
                tick = perf_counter()
                r, late, early = cycle(e, list(rec[key]), c["temporal"], h["floor"])
                clock["recurring"] += perf_counter() - tick
                yield (
                    (
                        user,
                        base,
                        max(freq, counts[e.category] - 1),
                        burst if e.expense else 0.0,
                        r,
                        d,
                        activity,
                        global_z,
                    ),
                    source,
                    late,
                    early,
                )
        daily.append(current)
        for e in batch:
            key = e.category, e.expense
            past[key].append(log1p(e.amount))
            if e.recurring and e.expense:
                rec[key].append(e)
