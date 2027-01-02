"""Exploratory amount-only controls. Never used to select the primary rule."""

import numpy as np
from sklearn.ensemble import IsolationForest
from sklearn.metrics import f1_score, precision_score
from experiments.r4.data_loader import TYPES
from experiments.r5.adaptive import cut
from experiments.r5.study import read
from experiments.shared.data import write
from .statistics import DOC
from .data import DATA, C


def scores(x, user, part):
    train = part == 0
    scale = np.ones(len(x))
    for u in np.unique(user):
        pick = user == u
        scale[pick] = max(1, np.quantile(x[pick & train, 0], 0.99))
    a = np.log1p(abs(x[:, 0]))
    features = np.column_stack(
        [a, np.log1p(abs(x[:, 19])), a - np.log1p(abs(x[:, 10]))]
    )
    forest = IsolationForest(n_estimators=64, random_state=C["seed"], n_jobs=1).fit(
        features[train]
    )
    return dict(user99=x[:, 0] / scale, forest=-forest.score_samples(features))


def rows():
    for seed in C["seeds"]:
        for rate in C["rates"]:
            x, m, part, _ = read(DATA / str(seed) / f"bp_{rate}")
            v, t = part == 1, part == 2
            y = m["kind"] > 0
            amount = m["kind"] == TYPES.index("amount")
            for name, s in scores(x, m["user"], part).items():
                h = cut(s[v], y[v])
                pred = s >= h
                yield dict(
                    seed=seed,
                    rate=rate,
                    control=name,
                    threshold=h,
                    amount_recall=pred[t & amount].mean(),
                    precision=precision_score(y[t], pred[t], zero_division=0),
                    f1=f1_score(y[t], pred[t]),
                )


if __name__ == "__main__":
    write(DOC / "amount.csv", rows())
