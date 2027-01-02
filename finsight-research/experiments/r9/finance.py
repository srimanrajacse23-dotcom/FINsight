"""Frozen interval variants, health stress tests and pressure decisions."""

from time import perf_counter
from collections import defaultdict
import numpy as np
from threadpoolctl import threadpool_limits
from experiments.r7.forecast import forecast
from experiments.r7.finance import FIELDS, scenarios, health
from experiments.shared.data import rows, write, save, cfg
from .data import C, OUT, DATA


def ledger(seed):
    users = defaultdict(lambda: np.zeros((6, 24), dtype=np.int64))
    profiles = {}
    for r in rows(DATA / str(seed) / "bp_100/transactions.csv"):
        uid = r["user_id"]
        profiles[uid] = r["profile"]
        t = (
            (int(r["transaction_date"][:4]) - 2025) * 12
            + int(r["transaction_date"][5:7])
            - 1
        )
        a = int(r["amount_paise"])
        d = users[uid]
        if r["transaction_type"] == "income":
            d[0, t] += a
        else:
            d[1, t] += a
            if r["category"] == "savings":
                d[3, t] += a
            elif r["is_recurring"] == "true":
                d[4, t] += a
            if r["category"] == "loan":
                d[5, t] += a
    x = np.stack(list(users.values()))
    x[:, 2] = x[:, 0] - x[:, 1]
    return x, np.array([profiles[k] for k in users])


def radius(errors):
    n = errors.size
    k = min(n, int(np.ceil(0.9 * (n + 1))))
    return np.partition(errors.flatten(), k - 1)[k - 1]


def widths(a, p, origin, h, signed):
    # Never use outcomes later than the current origin or in the test period.
    stop = min(origin, 20)

    def residual(t, lead):
        return abs(
            a[:, t]
            - forecast(a[:, : t - lead + 1], p, lead, cfg(7), not signed)["profile"]
        )

    one = np.column_stack([residual(i, 1) for i in range(12, 15)])
    past = [residual(i, h) for i in range(11 + h, stop)]
    sample = np.column_stack(past) if past else one
    scale = abs(a[:, :12]).mean(1).clip(10000)
    result = {
        m: np.zeros(len(a)) for m in ["sqrt", "flat", "rolling", "relative", "pooled"]
    }
    for group in np.unique(p):
        pick = p == group
        q = np.quantile(one[pick], 0.9, method="higher")
        result["sqrt"][pick] = np.ceil(q * np.sqrt(h))
        result["flat"][pick] = q
        result["rolling"][pick] = radius(sample[pick])
        result["relative"][pick] = (
            radius(sample[pick] / scale[pick, None]) * scale[pick]
        )
    result["pooled"][:] = radius(sample)
    return result


def forecasts(x, p):
    for j in [0, 1, 2, 4]:
        a = x[:, j]
        for h in [1, 3, 6]:
            for t in range(20, 24):
                origin = t - h + 1
                point = forecast(a[:, :origin], p, h, cfg(7), j != 2)["profile"]
                err = abs(point - a[:, t])
                for method, width in widths(a, p, origin, h, j == 2).items():
                    for i, e in enumerate(err):
                        w = int(np.ceil(width[i]))
                        yield dict(
                            user=i,
                            profile=p[i],
                            field=FIELDS[j],
                            lead=h,
                            target=t,
                            method=method,
                            error=e,
                            coverage=int(e <= w),
                            width=2 * w,
                            score=2 * w + 20 * max(0, e - w),
                        )


def parts(a, saving):
    i, e, _, s, r, loan = a.astype(float)
    spend = e - s
    total = i.sum()
    if total <= 0:
        raise ValueError("insufficient history")
    # Peak-to-mean load and range penalties separate spending and income shocks.
    return np.clip(
        [
            1 - spend.sum() / total,
            1 - np.maximum(spend - i.mean(), 0).sum() / total,
            1 - spend.max() / total,
            1 - loan.sum() / total,
            1 - r.sum() / total,
            1 - np.ptp(i) / total,
            min(1, s.sum() / (0.1 * total)) if saving else np.nan,
        ],
        0,
        1,
    )


def score(v, w):
    ok = np.isfinite(v)
    return 100 * np.average(v[ok], weights=w[ok])


def health_rows(x, p):
    hist = np.array([parts(a, a[3].any()) for a in x[:, :, 10:16]])

    def weights(a):
        std = np.array(
            [np.std(v[np.isfinite(v)]) if np.isfinite(v).any() else 0 for v in a.T]
        )
        return 1 / (0.1 + std)

    pooled = weights(hist)
    local = {k: weights(hist[p == k]) for k in np.unique(p)}
    for i, b in enumerate(x[:, :, 18:24]):
        saving = b[3].any()
        v = parts(b, saving)
        methods = dict(
            equal=np.ones(7),
            pooled=pooled,
            profile=local[p[i]],
            sensitivity=1 / (0.1 + abs(v - np.nanmean(v))),
        )
        old = health(b, cfg(7))[0]
        for name, sign, after in scenarios(b, cfg(7)):
            if name == "less_saving":
                # Reduce transfers without shifting the money into consumption.
                after[1] -= b[3] - after[3]
                after[2] = after[0] - after[1]
            w = parts(after, saving)
            for m in ["original", *methods]:
                a, z = (
                    (old, health(after, cfg(7))[0])
                    if m == "original"
                    else (score(v, methods[m]), score(w, methods[m]))
                )
                yield dict(
                    user=i,
                    profile=p[i],
                    method=m,
                    scenario=name,
                    base=a,
                    delta=z - a,
                    opposite=int((z - a) * sign < -1e-8),
                    aligned=int((z - a) * sign > 1e-8),
                    **{f"change{k}": q for k, q in enumerate(w - v)},
                )


def pressure(x, p):
    # The scenario label is kept outside the policy.
    future = [forecast(x[:, j, :21], p, 1, cfg(7))["profile"] for j in [0, 1]]
    for i, b in enumerate(x):
        income = int(np.mean(b[0, 15:21]))
        expense = int(np.mean(b[1, 15:21]))
        reserve = int(np.mean(b[3, 15:21]))
        shock = max(1, int(income * 0.25))
        special = dict(
            personal="rent", business="operations", freelancer="delay", merchant="sales"
        )[p[i]]
        for cause in [
            "income",
            "rent",
            "recurring",
            "emergency",
            "category",
            "debt",
            "future",
            *([] if special == "rent" else [special]),
            "stable",
        ] + (["saving"] if reserve else []):
            signal = dict(
                income=0,
                rent=0,
                recurring=0,
                emergency=0,
                category=0,
                debt=0,
                future=0,
                saving=0,
                operations=0,
                delay=0,
                sales=0,
            )
            if cause != "stable":
                signal[cause] = int(b[3, 20]) // 2 if cause == "saving" else shock
            observed = dict(
                earn=int(b[0, 20])
                - sum(signal[k] for k in ["income", "delay", "sales"]),
                out=int(b[1, 20])
                + sum(
                    signal[k]
                    for k in [
                        "rent",
                        "recurring",
                        "emergency",
                        "category",
                        "debt",
                        "operations",
                    ]
                ),
                save=int(b[3, 20]) - signal["saving"],
                projected=int(future[0][i] - future[1][i]) - signal["future"],
            )
            base = dict(
                earn=income,
                out=expense,
                save=reserve,
                projected=int(future[0][i] - future[1][i]),
            )
            for method in ("generic", "profile", "history", "forecast", "integrated"):
                action, amount = policy(method, observed, base, p[i])
                expected = (
                    "income"
                    if cause in ("delay", "sales")
                    else "cost"
                    if cause
                    in (
                        "rent",
                        "operations",
                        "recurring",
                        "emergency",
                        "category",
                        "debt",
                    )
                    else cause
                )
                family = (
                    "income"
                    if action in ("delay", "sales")
                    else "cost"
                    if action in ("rent", "operations")
                    else action
                )
                impact = signal.get(cause, 0)
                yield dict(
                    user=i,
                    profile=p[i],
                    scenario=cause,
                    method=method,
                    action=action,
                    impact=amount,
                    relevant=int(family == expected),
                    specific=int(action == cause),
                    actionable=int(amount > 0 and action != "stable"),
                    profile_fit=int(
                        action not in ("operations", "delay", "sales")
                        or action == special
                    ),
                    instruction=dict(
                        income="Review incoming payments",
                        cost="Review outflow increase",
                        saving="Check transfer schedule",
                        future="Review forecast shortfall risk",
                        stable="Monitor next statement",
                        rent="Review rent",
                        operations="Review operating costs",
                        delay="Check unpaid invoices",
                        sales="Check daily sales",
                    )[action],
                    numeric=int(impact == amount),
                    supported=int(
                        (action == "stable" and cause == "stable")
                        or (amount > 0 and family == expected)
                    ),
                    priority=int(family == expected and amount == impact),
                )


def policy(method, o, b, p):
    if method == "generic":
        return "cost", 0
    if method == "profile":
        return dict(
            personal="rent", business="operations", freelancer="delay", merchant="sales"
        )[p], 0
    if method == "forecast":
        return (
            ("future", b["projected"] - o["projected"])
            if b["projected"] > o["projected"]
            else ("stable", 0)
        )
    changes = {
        "income": b["earn"] - o["earn"],
        "cost": o["out"] - b["out"],
        "saving": b["save"] - o["save"],
    }
    if method == "integrated":
        changes["future"] = b["projected"] - o["projected"]
    best = max(changes, key=changes.get)
    if changes[best] <= 0.05 * b["earn"]:
        return "stable", 0
    return best, changes[best]


def run(out):
    with threadpool_limits(C["threads"]):
        for seed in C["seeds"]:
            d = out / str(seed)
            d.mkdir(parents=True, exist_ok=False)
            x, p = ledger(seed)
            timing = {}
            for name, fn in [
                ("forecast", forecasts),
                ("health", health_rows),
                ("recommend", pressure),
            ]:
                start = perf_counter()
                write(d / (name + ".csv"), fn(x, p))
                timing[name] = perf_counter() - start
            save(d / "time.json", timing)
            print(seed, flush=True)


if __name__ == "__main__":
    run(OUT / "finance")
