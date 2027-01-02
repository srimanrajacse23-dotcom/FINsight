"""Validation-only calibration. Each decision has an additive evidence decomposition."""

import numpy as np
from sklearn.metrics import average_precision_score
from experiments.r4.models import Tail
from experiments.r4.selection import threshold

NAMES = [
    "user",
    "profile",
    "frequency",
    "burst",
    "recurring",
    "duplicate",
    "merchant",
    "global",
    "category",
    "forest",
]
FULL = [0, 1, 2, 3, 4, 5, 6, 8, 9]
MODELS = {
    "global_amount": [7],
    "amount": [0],
    "profile_aware": [0, 1, 8],
    "temporal": [2, 3, 6],
    "duplicate": [5],
    "recurring": [4],
    "no_forest": FULL[:-1],
    "no_user": [1, 5, 7],
    "no_profile_cut": FULL,
    "complete": FULL,
}
for i in FULL[:-1]:
    MODELS["drop_" + NAMES[i]] = [j for j in FULL if j != i]


def budget(scores, b):
    n = int(len(scores) * b / 1000)
    # Exclude the first score beyond capacity, including all its ties.
    return float(np.nextafter(np.partition(scores, -n - 1)[-n - 1], np.inf))


def cut(scores, y):
    return threshold(scores, y)["f1"]["threshold"]


def calibrate(scores, y, p, u, c):
    global_cut = cut(scores, y)

    def local(mask, fallback):
        n = y[mask].sum()
        return (
            cut(scores[mask], y[mask])
            if c["min_positives"] <= n < mask.sum()
            else fallback
        )

    profiles = {int(k): local(p == k, global_cut) for k in np.unique(p)}
    users = {}
    hierarchy = {}
    for k in np.unique(u):
        mask = u == k
        prior = profiles[int(p[mask][0])]
        users[int(k)] = local(mask, global_cut)
        frac = mask.sum() / (mask.sum() + c["shrinkage"])
        hierarchy[int(k)] = float(prior + frac * (local(mask, prior) - prior))
    return dict(
        global_cut=global_cut, profile=profiles, user=users, hierarchical=hierarchy
    )


def limits(cuts, p, u, mode):
    if mode == "global":
        return np.full(len(u), cuts["global_cut"])
    return np.array(
        [
            cuts[mode].get(int(k), cuts["global_cut"])
            for k in (p if mode == "profile" else u)
        ]
    )


def reliability(x, y):
    if not y.any():
        return np.zeros(x.shape[1])
    return np.array([max(0.0, average_precision_score(y, a) - y.mean()) for a in x.T])


def mix(global_w, local_w, alpha, indices):
    w = np.zeros(len(global_w))
    w[indices] = ((1 - alpha) * global_w + alpha * local_w)[indices]
    if not w.sum():
        w[indices] = 1
    return w / w.sum()


def combine(evidence, p, weights):
    w = np.array([weights[int(k)] for k in p])
    return np.where(np.isfinite(evidence), evidence, 0) * w


class Adaptive:
    def __init__(self, v, p, y, c):
        self.norm = Tail(np.sort(v, axis=0))
        self.val = self.norm.transform(v)
        self.c = c
        self.pool = reliability(self.val, y)
        self.local = {
            int(k): reliability(self.val[p == k], y[p == k]) for k in np.unique(p)
        }

    def train(self, p, y, indices):
        candidates = []
        for a in self.c["weights"]:
            w = {
                k: mix(self.pool, local, a, indices).tolist()
                for k, local in self.local.items()
            }
            score = combine(self.val, p, w).sum(1)
            candidates.append((threshold(score, y)["f1"]["value"], a, w, score))
        return max(candidates, key=lambda t: t[0])
