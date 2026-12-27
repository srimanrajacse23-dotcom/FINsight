"""Rolling-origin testing from the close of day 15, in integer paise."""

from collections import Counter, defaultdict
from datetime import date
from math import isqrt

from pydantic import BaseModel

from ..ledger import shift
from .analytics import Event, ratio, summary
from .forecast import forecast


class Fold(BaseModel):
    month: date
    actual: int
    predictions: dict[str, int]
    income_pattern: str
    trend_low: int
    trend_high: int
    training_months: int
    low: int
    high: int


class Metric(BaseModel):
    name: str
    mae: int
    rmse: int
    bias: int
    wape: int | None


class Calibration(BaseModel):
    pattern: str
    count: int
    below: int
    above: int
    coverage: int
    width: int


def calibration(rows):
    result = []
    for pattern in sorted({r.income_pattern for r in rows}):
        group = [r for r in rows if r.income_pattern == pattern]
        n = len(group)
        below = sum(r.actual < r.low for r in group)
        above = sum(r.actual > r.high for r in group)
        result.append(
            Calibration(
                pattern=pattern,
                count=n,
                below=below,
                above=above,
                coverage=ratio(n - below - above, n),
                width=sum(r.high - r.low for r in group) // n,
            )
        )
    return result


class RangeScore(BaseModel):
    name: str
    count: int
    coverage: int
    width: int
    miss: int


def compare_ranges(rows):
    if not rows:
        return []
    scores = []
    for name, bounds in (
        ("Rolling", lambda r: (r.low, r.high)),
        ("Trend", lambda r: (r.trend_low, r.trend_high)),
    ):
        hits = width = miss = 0
        for row in rows:
            low, high = bounds(row)
            hits += low <= row.actual <= high
            width += high - low
            miss += max(low - row.actual, row.actual - high, 0)
        n = len(rows)
        scores.append(
            RangeScore(
                name=name,
                count=n,
                coverage=ratio(hits, n),
                width=width // n,
                miss=miss // n,
            )
        )
    return scores


def trend_bounds(base, tails):
    latest, middle, oldest = tails
    if (latest - middle) * (middle - oldest) <= 0:
        return base + min(tails), base + max(tails)
    # Translate the rolling interval so its centre follows the recent slope.
    spread = abs(latest - oldest)
    centre = max(0, latest + (latest - oldest) // 2)
    return base + max(0, centre - spread // 2), base + centre + (spread + 1) // 2


class Evaluation(BaseModel):
    ranges: list[RangeScore]
    calibration: list[Calibration]
    folds: list[Fold]
    metrics: list[Metric]
    paired: int
    coverage: int | None
    skipped: int
    conclusion: str


def nearest(samples, features):
    # Only dimensionless features enter sklearn. Reduce selected targets in paise.
    from sklearn.neighbors import NearestNeighbors

    model = NearestNeighbors(n_neighbors=3, algorithm="kd_tree", metric="manhattan")
    model.fit([x for x, _ in samples])
    indices = model.kneighbors([features], return_distance=False)[0]
    return sum(samples[int(i)][1] for i in indices) // len(indices)


def forest(samples, features):
    """Predict a spending band, then use its median historical tail in paise."""
    from sklearn.ensemble import RandomForestClassifier

    ordered = sorted(target for _, target in samples)
    cut = ordered[len(ordered) // 2]
    bands = [int(y > cut) for _, y in samples]
    model = RandomForestClassifier(
        n_estimators=16, random_state=17, max_depth=3, min_samples_leaf=2, n_jobs=1
    )
    model.fit([x for x, _ in samples], bands)
    predicted = int(model.predict([features])[0])
    matches = sorted(y for (_, y), label in zip(samples, bands) if label == predicted)
    return matches[len(matches) // 2]


def metrics(folds, key):
    errors = [r.predictions[key] - r.actual for r in folds]
    total = sum(abs(n) for n in errors)
    n = len(errors)
    return Metric(
        name=key,
        mae=total // n,
        rmse=isqrt(sum(e * e for e in errors) // n),
        bias=sum(errors) // n,
        wape=ratio(total, sum(abs(r.actual) for r in folds)),
    )


def evaluate(events: list[Event], first: date) -> Evaluation:
    """first is the first day of the open month. Use only closed months."""
    groups = defaultdict(list)
    incomes = Counter()
    for e in events:
        if e.day < first and e.kind == "income":
            incomes[e.day.replace(day=1)] += e.amount
        if e.day < first and not e.scheduled and e.kind in ("expense", "refund"):
            groups[e.day.replace(day=1)].append(e)
    folds = []
    samples = []
    skipped = 0
    for offset in range(33, 0, -1):
        month = shift(first, -offset, 1)
        history = [groups[shift(month, -lag, 1)] for lag in (1, 2, 3)]
        current = groups[month]
        if not any(e.kind == "expense" for e in current) or not all(
            any(e.kind == "expense" for e in rows) for rows in history
        ):
            if current:
                skipped += 1
            continue
        cutoff = month.replace(day=15)
        prefix = [e for e in current if e.day <= cutoff]
        base = summary(prefix)["expenses"]
        tails = [
            max(0, sum(e.cost for e in rows if e.day.day > 15)) for rows in history
        ]
        scale = max(1, sum(abs(e.cost) for rows in history for e in rows) // 3)
        features = [n * 1000 // scale for n in [base, *tails]] + [len(prefix) * 100]
        estimate = forecast(cutoff, prefix, history, 0, Counter())["estimates"][
            "Monthly expenses"
        ]
        predictions = {"Last month": base + tails[0], "Rolling mean": estimate["value"]}
        if len(samples) >= 6:
            predictions["Nearest neighbours"] = base + nearest(samples, features)
            predictions["Random forest bands"] = base + forest(samples, features)
            predictions["Damped trend"] = base + max(
                0, tails[0] + (tails[0] - tails[2]) // 4
            )
        actual = summary(current)["expenses"]
        income = [incomes[shift(month, -lag, 1)] for lag in (1, 2, 3)]
        pattern = (
            "No income recorded"
            if not max(income)
            else "Variable income"
            if max(income) * 4 > min(income) * 5
            else "Steady income"
        )
        low, high = trend_bounds(base, tails)
        folds.append(
            Fold(
                month=month,
                trend_low=low,
                trend_high=high,
                income_pattern=pattern,
                actual=actual,
                predictions=predictions,
                training_months=len(samples),
                low=estimate["low"],
                high=estimate["high"],
            )
        )
        samples.append((features, max(0, actual - base)))
    paired = [r for r in folds if "Nearest neighbours" in r.predictions]
    scored = paired or folds
    scores = [metrics(scored, key) for key in scored[0].predictions] if scored else []
    if not folds:
        note = "Need four consecutive closed months with ordinary expenses."
    elif not paired:
        note = "Baseline results only. ML needs six earlier training examples and a later test month."
    elif len(paired) < 6:
        note = "Fewer than six paired tests. Results are preliminary."
    else:
        winners = [m.name for m in scores if m.mae == min(r.mae for r in scores)]
        note = (
            "Lowest observed mean absolute error · "
            + ", ".join(winners)
            + ". Historical performance can change."
        )
    return Evaluation(
        folds=folds,
        ranges=compare_ranges(scored),
        calibration=calibration(scored),
        metrics=scores,
        paired=len(paired),
        coverage=ratio(sum(r.low <= r.actual <= r.high for r in scored), len(scored)),
        skipped=skipped,
        conclusion=note,
    )
