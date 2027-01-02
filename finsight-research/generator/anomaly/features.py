"""Causal date-resolution features. Rows on one date share a history cutoff."""

from hashlib import sha256
from bisect import insort
from collections import Counter, deque
from datetime import date
from itertools import groupby
from math import isqrt
from typing import Iterable, Iterator


def feature_key(tid: str) -> str:
    return sha256(tid.encode()).hexdigest()[:32]


FEATURES = "feature_key amount_paise category transaction_type payment_method is_recurring weekday month_day weekend prior_count prior_mean_paise prior_median_paise prior_sd_paise category_prior_count category_prior_total_paise previous_gap_days previous_day_count previous_7d_count previous_30d_count previous_30d_expense_paise amount_minus_mean_paise".split()


def features(rows: Iterable[list[str]]) -> Iterator[list]:
    """Input one user in ascending ISO date order. Metadata is never consulted."""
    counts = Counter()
    sums = Counter()
    amounts = []
    total = squares = 0
    previous = None
    window = deque()
    for stamp, batch in groupby(rows, key=lambda r: r[3]):
        day = date.fromisoformat(stamp)
        index = day.toordinal()
        while window and window[0][0] < index - 30:
            window.popleft()
        prior1 = sum(n for d, n, _ in window if d == index - 1)
        prior7 = sum(n for d, n, _ in window if d >= index - 7)
        prior30 = sum(n for _, n, _ in window)
        spent = sum(s for _, _, s in window)
        n = len(amounts)
        mean = total // n if n else 0
        median = (amounts[(n - 1) // 2] + amounts[n // 2]) // 2 if n else 0
        sd = isqrt(n * squares - total * total) // n if n else 0
        pending = []
        outflow = 0
        for row in batch:
            amount = int(row[4])
            cat = row[6]
            yield [
                feature_key(row[0]),
                amount,
                cat,
                row[5],
                row[9],
                row[10],
                day.weekday(),
                day.day,
                int(day.weekday() >= 5),
                n,
                mean,
                median,
                sd,
                counts[cat],
                sums[cat],
                index - previous if previous else -1,
                prior1,
                prior7,
                prior30,
                spent,
                amount - mean if n else 0,
            ]
            pending.append((amount, cat))
            if row[5] == "expense":
                outflow += amount
        for amount, cat in pending:
            insort(amounts, amount)
            total += amount
            squares += amount * amount
            counts[cat] += 1
            sums[cat] += amount
        window.append((index, len(pending), outflow))
        previous = index
