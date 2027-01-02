"""Rank distinct validation scores. No tuning on the holdout."""

import numpy as np


def threshold(scores: np.ndarray, y: np.ndarray) -> dict:
    if not np.isfinite(scores).all() or not 0 < y.sum() < len(y):
        raise ValueError("validation requires finite scores and both classes")
    idx = np.argsort(-scores, kind="stable")
    s = scores[idx]
    cut = np.flatnonzero(np.r_[s[1:] != s[:-1], True])
    tp = np.cumsum(y[idx])[cut]
    result = {}
    for beta in (1, 2):
        f = (1 + beta**2) * tp / (beta**2 * y.sum() + cut + 1)
        i = f.argmax()
        result[f"f{beta}"] = {"threshold": float(s[cut[i]]), "value": float(f[i])}
    return result


def best(candidates: list, objective: str) -> dict:
    return max(candidates, key=lambda r: r[objective]["value"])
