from collections import defaultdict
import json
from itertools import product
import numpy as np
from experiments.shared.data import rows, write
from .audit import D, E
from .data import C


def group(rs, *keys):
    d = defaultdict(list)
    for r in rs:
        d[tuple(r[k] for k in keys)].append(r)
    return d


def avg(rs, k):
    return np.mean([float(r[k]) for r in rs])


def summarize(rs, keys, values):
    for label, subset in group(rs, *keys).items():
        yield dict(
            zip(keys, label),
            nrows=len(subset),
            **{k: avg(subset, k) for k in values.split()},
        )


def collect(k):
    return [r for p in sorted(E.glob(k + "2027*.csv")) for r in rows(p)]


def calc(c):
    t, f, n = np.moveaxis(c, -1, 0)
    return 2 * t / np.maximum(1, 2 * t + f + n)


def intervals():
    # Identical subject draws for all detectors and arms within a seed.
    rng = np.random.default_rng(C["seed"])
    K = C["replicates"]
    models = ["r6", "r5", "r4_profile", "mean", "maximum", "all", "r9", "r4"]
    stats = []
    for (seed,), rs in group(collect("users"), "seed").items():
        by = group(rs, "rate", "model")
        cells = [
            sorted(by[str(r), m], key=lambda x: int(x["user"]))
            for r, m in product(C["rates"], models)
        ]
        ids = [(r["profile"], r["user"]) for r in cells[0]]
        assert all([(r["profile"], r["user"]) for r in a] == ids for a in cells)
        w = np.zeros((K, len(ids)))
        for j in range(4):
            pick = np.array([int(p) == j for p, u in ids])
            n = pick.sum()
            w[:, pick] = rng.multinomial(n, np.ones(n) / n, K)
        data = np.array(
            [[[int(r[k]) for k in ["tp", "fp", "fn"]] for r in a] for a in cells]
        )
        boot = calc(w @ data).reshape(3, len(models), K)
        obs = calc(data.sum(1)).reshape(3, len(models))
        stats.append((obs, boot))
    assert len(stats) == 10
    obs, boot = map(np.stack, zip(*stats))
    mean = obs.mean(0)
    conditional = boot.mean(0)
    # Resample intact populations separately for marginal between-seed uncertainty.
    pop = obs[rng.integers(0, len(stats), (K, len(stats)))].mean(1).transpose(1, 2, 0)
    diff = mean[:, 0, None] - mean[:, 1:]
    error = pop[:, 0:1] - pop[:, 1:] - diff[:, :, None]
    q = np.quantile(np.abs(error).max((0, 1)), 0.95)
    for i, r in enumerate(C["rates"]):
        for j, m in enumerate(models):
            x = mean[i, j]
            lo, hi = np.quantile(pop[i, j], [0.025, 0.975])
            a, b = np.quantile(conditional[i, j], [0.025, 0.975])
            d = mean[i, 0] - x
            yield dict(
                rate=r,
                model=m,
                f1=x,
                sd=obs[:, i, j].std(ddof=1),
                pop_lo=lo,
                pop_hi=hi,
                user_lo=a,
                user_hi=b,
                r6_minus=d,
                sim_lo=d - q if j else "",
                sim_hi=d + q if j else "",
                wins=int((obs[:, i, 0] > obs[:, i, j]).sum()),
            )


def publish():
    for k in ["metrics", "timing"]:
        write(D / (k + ".csv"), collect(k))
    for k, key, values in [
        ("profiles", "profile", "precision recall f1 fpr"),
        ("types", "kind", "recall group_recall"),
    ]:
        write(D / (k + ".csv"), summarize(collect(k), ["rate", "model", key], values))
    write(D / "intervals.csv", intervals())
    write(
        D / "summary.csv",
        summarize(
            collect("metrics"), ["rate", "model"], "precision recall f1 fpr pr_auc"
        ),
    )
    manifests = []
    for s, r in product(C["seeds"], C["rates"]):
        d = E / str(s)
        obj = json.loads((d / f"bp_{r}/manifest.json").read_text())
        manifests.append(
            dict(
                seed=s,
                rate=r,
                generation_seconds_all_arms=json.loads(
                    (d / "generation.json").read_text()
                )["seconds"],
                **obj["sha256"],
            )
        )
    write(D / "hashes.csv", manifests)


if __name__ == "__main__":
    publish()
