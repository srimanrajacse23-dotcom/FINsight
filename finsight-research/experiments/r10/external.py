"""Adapted probes only. No account or behavior inferred from PCA components."""

import csv
import io
import time
from zipfile import ZipFile
from datetime import datetime, timedelta
from collections import defaultdict
import numpy as np
from sklearn.metrics import (
    average_precision_score,
    precision_score,
    recall_score,
    roc_auc_score,
)
from sklearn.ensemble import IsolationForest
from generator.dataset import checksum
from experiments.shared.data import write, save, cfg
from experiments.r7.forecast import forecast
from experiments.r5.adaptive import cut
from .audit import D, E


def series():
    sums = defaultdict(lambda: np.zeros(370))
    with ZipFile(E / "power.zip") as z, z.open("LD2011_2014.txt") as f:
        next(f)
        for line in f:
            stamp, a = line.split(b";", 1)
            key = (
                datetime.fromisoformat(stamp.strip(b'"').decode())
                - timedelta(minutes=15)
            ).strftime("%Y-%m")
            sums[key] += np.fromstring(a.replace(b",", b".").decode(), sep=";") / 4
    assert len(sums) == 48
    x = np.stack([sums[k] for k in sorted(sums)]).T
    ids = np.where((x[:, :12] > 0).all(axis=1))[0][:12]
    assert len(ids) == 12
    return ids, np.rint(x[ids] * 1000).astype("int64")


def power():
    ids, x = series()
    for h in (1, 3, 6):
        estimates = {}
        for t in range(11 + h, 48):
            a = x[:, : t - h + 1]
            pred = forecast(a, np.arange(len(a)), h, cfg(7))
            pred.pop("pooled")
            pred["drift"] = a[:, -1] + h * (a[:, -1] - a[:, 0]) / (a.shape[1] - 1)
            estimates[t] = pred
            if t < 36:
                continue
            scale = abs(a[:, 12:] - a[:, :-12]).mean(1)
            for k, v in pred.items():
                residual = np.stack(
                    [abs(estimates[j][k] - x[:, j]) for j in range(11 + h, t - h + 1)]
                )
                q = np.quantile(residual, 0.9, axis=0, method="higher")
                err = abs(v - x[:, t])
                for i, uid in enumerate(ids):
                    yield dict(
                        client=int(uid) + 1,
                        model=k,
                        lead=h,
                        target=t + 1,
                        ae=err[i] / 1000,
                        mase=err[i] / scale[i],
                        coverage=int(err[i] <= q[i]),
                        width=2 * q[i] / 1000,
                        score=(2 * q[i] + 20 * max(0, err[i] - q[i])) / 1000,
                    )


def load(name):
    with ZipFile(E / (name + ".zip")) as z, z.open(z.namelist()[0]) as f:
        for r in csv.DictReader(io.TextIOWrapper(f)):
            if name == "creditcardfraud":
                yield float(r["Time"]), float(r["Amount"]), int(r["Class"])
            else:
                yield int(r["step"]), float(r["amount"]), int(r["isFraud"])


def fraud(name):
    a = np.fromiter(load(name), dtype="f8,f8,i1")
    t, x, y = [a[k] for k in a.dtype.names]
    train = t < 0.6 * t.max()
    val = (~train) & (t < 0.8 * t.max())
    test = ~(train | val)
    z = np.log1p(x)
    med = np.median(z[train])
    dev = abs(z - med) / max(0.001, 1.4826 * np.median(abs(z[train] - med)))
    forest = IsolationForest(
        n_estimators=64, max_samples=256, random_state=20270151, n_jobs=1
    ).fit(z[train, None])
    pred = np.zeros(len(x))
    for i in range(0, len(x), 50000):
        pred[i : i + 50000] = -forest.score_samples(z[i : i + 50000, None])
    for k, s in [("amount", x), ("mad", dev), ("isolation", pred)]:
        h = cut(s[val], y[val])
        actual = y[test]
        alerts = s[test] >= h
        yield dict(
            dataset=name,
            model=k,
            rows=len(y),
            test=test.sum(),
            positive=actual.sum(),
            cut=h,
            ap=average_precision_score(actual, s[test]),
            auc=roc_auc_score(actual, s[test]),
            precision=precision_score(actual, alerts, zero_division=0),
            recall=recall_score(actual, alerts),
            fp10k=10000 * alerts[actual == 0].mean(),
        )


if __name__ == "__main__":
    import sys

    for name in sys.argv[1:]:
        start = time.perf_counter()
        write(E / (name + ".csv"), power() if name == "power" else fraud(name))
        save(
            D / (name + ".json"),
            dict(
                seconds=time.perf_counter() - start,
                sha256=checksum(E / (name + ".zip")),
            ),
        )
