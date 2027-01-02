"""Monthly ledger in paise and dimensionless, bounded diagnostic components."""

from collections import defaultdict
import numpy as np
from experiments.shared.data import rows, arm

FIELDS = ["income", "expense", "net", "saving", "recurring", "loan"]


def ledger(seed, end=24):
    data = defaultdict(lambda: defaultdict(lambda: np.zeros(end, dtype=np.int64)))
    profiles = {}
    for r in rows(arm(seed) / "transactions.csv"):
        month = (
            (int(r["transaction_date"][:4]) - 2025) * 12
            + int(r["transaction_date"][5:7])
            - 1
        )
        if month >= end:
            continue
        u = int(r["user_id"][4:])
        profiles[u] = r["profile"]
        a = int(r["amount_paise"])
        d = data[u]
        if r["transaction_type"] == "income":
            d["income"][month] += a
        else:
            d["expense"][month] += a
            k = r["category"]
            d["cat_" + k][month] += a
            if k == "savings":
                d["saving"][month] += a
            elif r["is_recurring"] == "true":
                d["recurring"][month] += a
            if k == "loan":
                d["loan"][month] += a
    for d in data.values():
        d["net"] = d["income"] - d["expense"]
    return data, profiles


def window(d, c):
    return np.array([d[k][-c["health_window"] :] for k in FIELDS], dtype=np.int64)


def health(a, c, omit=None):
    inc, out, _, s, rec, loan = a.astype(float)
    if len(inc) < 2 or not np.isfinite(a).all() or inc.sum() <= 0:
        raise ValueError("insufficient income history")
    total = inc.sum()
    spend = out - s
    parts = dict(
        margin=np.clip(1 - spend.sum() / total, 0, 1),
        positive=np.mean(inc >= out),
        control=1 / (1 + spend.std() / max(1, spend.mean())),
        debt=max(0, 1 - loan.sum() / total),
        recurring=max(0, 1 - rec.sum() / total),
        stability=1 / (1 + inc.std() / inc.mean()),
    )
    if np.any(s):
        parts["saving"] = np.mean(
            np.clip(s / np.maximum(1, inc * c["savings_target"]), 0, 1)
        )
    weights = c["weights"]
    include = [k for k in parts if k != omit]
    return round(
        100
        * sum(parts[k] * weights[k] for k in include)
        / sum(weights[k] for k in include),
        4,
    ), parts


def scenarios(a, c):
    r = c["scenario_ratio"]
    for name, sign in [
        ("raise", 1),
        ("expense", -1),
        ("less_saving", -1),
        ("debt", -1),
        ("emergency", -1),
        ("overruns", -1),
        ("steady", 1),
        ("lower_commitment", 1),
        ("volatile", -1),
    ]:
        b = a.copy()
        shift = round(a[0].mean() * r)
        if name == "raise":
            b[0] += shift
        if name == "expense":
            b[1] += np.rint((a[1] - a[3]) * r).astype(int)
        if name == "less_saving":
            if not a[3].any():
                continue
            b[3] //= 2
        if name == "debt":
            b[[1, 4, 5]] += shift
        if name == "emergency":
            b[1, -1] += shift
        if name == "overruns":
            b[1, -3:] += shift
        if name == "steady":
            b[0] = round(a[0].mean())
        if name == "lower_commitment":
            change = np.rint((a[4] - a[5]).clip(0) * r).astype(int)
            if not change.any():
                continue
            b[1] -= change
            b[4] -= change
        if name == "volatile":
            size = min(shift, int(a[0].min()))
            b[0, np.argmin(a[0])] -= size
            b[0, np.argmax(a[0]) if np.ptp(a[0]) else -1] += size
        b[2] = b[0] - b[1]
        yield name, sign, b
