"""Observable day-close evidence and validation-calibrated escalation."""

from collections import defaultdict
from itertools import combinations
import numpy as np
from sklearn.isotonic import IsotonicRegression
from generator.config import PROFILES
from experiments.r5.context import match

NAMES = [
    "amount",
    "frequency",
    "duplicate",
    "recurring",
    "merchant",
    "category",
    "forest",
]


def channels(z, x):
    rarity = np.log((1 + x[:, 8]) / (1 + x[:, 12]))
    return np.column_stack(
        [
            np.maximum(z[:, 0], z[:, 1]),
            np.maximum(z[:, 2], np.log1p(z[:, 3])),
            z[:, 5],
            z[:, 4],
            z[:, 6],
            rarity + z[:, 8],
            z[:, 9],
        ]
    )


def route(x, p, policy):
    mask = np.ones((len(p), 7), bool)
    if policy != "all":
        mask[:, 4] = p == PROFILES.index("merchant")
        if policy == "profile":
            mask[:, 1] = mask[:, 4]
        if policy == "context":
            mask[:, 2] = x[:, 2] == 1
            mask[:, 3] = (x[:, 4] == 1) & mask[:, 2]
            mask[:, 5] = x[:, 12] < x[:, 8]
    return mask


def calibration(raw, y, c):
    # Equal-width intervals on log evidence, then monotone shrinkage.
    models = []
    for v in raw.T:
        levels = np.linspace(0, np.log1p(v.max()), c["bins"])
        k = np.searchsorted(levels, np.log1p(v), side="right") - 1
        ix, n = np.unique(k, return_counts=True)
        target = (np.bincount(k, weights=y)[ix] + c["prior"] * y.mean()) / (
            n + c["prior"]
        )
        iso = IsotonicRegression(out_of_bounds="clip").fit(ix, target, sample_weight=n)
        models.append((levels, iso))
    return models


def evidence(raw, models):
    return np.column_stack(
        [
            iso.predict(np.searchsorted(levels, np.log1p(v), side="right") - 1)
            for v, (levels, iso) in zip(raw.T, models, strict=True)
        ]
    )


def fuse(ev, x, p):
    a = ev * route(x, p, "context")
    out = {k: ev[:, j] for j, k in enumerate(NAMES)}
    out["all_mean"] = ev.mean(1)
    out["weighted"] = ev @ np.array([2, 1, 1, 1, 1, 1, 1]) / 8
    out["escalation"] = ev.max(1)
    for policy in ["all", "profile", "context"]:
        out[policy] = 1 - np.prod(1 - ev * route(x, p, policy), axis=1)
    for j, k in enumerate(NAMES):
        out["omit_" + k] = 1 - np.prod(1 - np.delete(a, j, axis=1), axis=1)
    return out, a


def pairs(events, users, c):
    blocks = defaultdict(list)
    for i, (e, u) in enumerate(zip(events, users, strict=True)):
        if e.expense:
            blocks[u, e.day, e.amount].append(i)
    for block in blocks.values():
        for i, j in combinations(block, 2):
            yield i, j, match(events[i], [events[j]], c)


def workload(s, y, b):
    n = len(s) * b // 1000
    if n == 0:
        return 0, 0.0
    edge = np.partition(s, -n)[-n]
    above = s > edge
    return n, float(y[above].sum() + (n - above.sum()) * y[s == edge].mean())
