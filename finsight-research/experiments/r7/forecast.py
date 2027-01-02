"""Direct rolling horizon pooled regressions and simple extrapolators."""

import numpy as np
from sklearn.linear_model import Ridge


def lag(a, c):
    return np.column_stack(
        [a[:, -1], a.mean(1), a[:, -c["window"] :].mean(1), a.std(1)]
    )


def forecast(a, p, h, c, nonnegative=True):
    if a.shape[1] < 12 or not np.isfinite(a).all():
        raise ValueError("invalid past")
    avg = a[:, 0].astype(float)
    for col in a[:, 1:].T:
        avg = c["alpha"] * col + (1 - c["alpha"]) * avg
    out = dict(
        naive=a[:, -1],
        mean=a.mean(1),
        moving=a[:, -c["window"] :].mean(1),
        ewma=avg,
        seasonal=a[:, h - 13],
    )
    features = []
    targets = []
    for i in range(4, a.shape[1] - h + 1):
        before = a[:, :i]
        scale = np.abs(before).mean(1).clip(10000)
        features.append(lag(before, c) / scale[:, None])
        targets.append(a[:, i + h - 1] / scale)
    X = np.concatenate(features)
    Y = np.concatenate(targets)
    scale = np.abs(a).mean(1).clip(10000)
    last = lag(a, c) / scale[:, None]
    for model in ("pooled", "profile"):
        result = np.empty(len(a))
        for group in [None] if model == "pooled" else np.unique(p):
            mask = np.ones(len(p), bool) if group is None else p == group
            ix = np.tile(mask, len(features))
            result[mask] = (
                Ridge(alpha=c["ridge"]).fit(X[ix], Y[ix]).predict(last[mask])
                * scale[mask]
            )
        out[model] = result
    return {
        k: np.rint(v.clip(0) if nonnegative else v).astype(np.int64)
        for k, v in out.items()
    }


def metrics(y, pred, naive, width, c):
    e = pred.astype(float) - y
    ae = abs(e)
    nz = abs(y) >= c["mape_min_paise"]
    denom = abs(y) + abs(pred)
    base = abs(y - naive).sum()
    return dict(
        n=y.size,
        mae=ae.mean(),
        rmse=np.sqrt((e**2).mean()),
        bias=e.mean(),
        mape=(ae[nz] / abs(y[nz])).mean() if nz.any() else None,
        mape_n=nz.sum(),
        smape=(2 * ae / denom.clip(1)).mean(),
        wape=ae.sum() / abs(y).sum() if abs(y).sum() else None,
        skill=1 - ae.sum() / base if base else None,
        coverage=(ae <= width).mean(),
        width=2 * width.mean(),
    )
