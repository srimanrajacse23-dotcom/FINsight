"""Fixed population-level estimand. No test-driven selection."""

import time
import resource
from datetime import date
import numpy as np
from experiments.r5.datasets import config
from experiments.r5.study import read, Fit
from experiments.r5.runner import summarize
from experiments.r5.adaptive import Adaptive, FULL, combine, calibrate, limits, cut
from experiments.r6.fusion import calibration, channels, evidence, fuse
from experiments.r4.models import Tail
from experiments.r9.detection import rescue
from experiments.r4.data_loader import TYPES
from experiments.shared.data import cfg, write, save
from .data import C
from .audit import E


def fold(day):
    return sum(day >= date(2026, m, 1).toordinal() for m in (5, 7, 9))


def run(seed, rate):
    d = E / str(seed) / f"bp_{rate}"
    start = time.perf_counter()
    x, m, part, events = read(d)
    split = np.array([fold(e.day) for e in events])
    assert np.array_equal(split == 0, part == 0) and np.array_equal(
        split == 3, part == 2
    )
    p = m["profile"]
    train = split == 0
    old = config()
    clock = time.perf_counter()
    fit = Fit(x[train], p[train], old)
    t1 = time.perf_counter()
    base, z, _, _ = fit.signals(x, m["user"], p, part, events)
    t2 = time.perf_counter()
    hold = split[~train]
    cal = hold == 1
    y = m["kind"][split == 1] > 0
    a = Adaptive(z[cal], p[split == 1], y, old)
    _, _, weights, _ = a.train(p[split == 1], y, FULL)
    iso = calibration(channels(z[cal], x[split == 1]), y, cfg(6))

    def raw(j):
        ix = hold == j
        xx = x[split == j]
        return np.column_stack((z[ix, 0], z[ix, 8], fit.mad.score(xx)))

    norm = Tail(np.sort(raw(1), axis=0))

    def scores(j):
        ix = hold == j
        xx = x[split == j]
        pp = p[split == j]
        ev = evidence(channels(z[ix], xx), iso)
        fused, active = fuse(ev, xx, pp)
        return dict(
            r4=base[ix],
            r4_profile=base[ix],
            r5=combine(a.norm.transform(z[ix]), pp, weights).sum(1),
            r6=fused["context"],
            mean=active.mean(1),
            maximum=active.max(1),
            all=fused["all"],
            tail=norm.transform(raw(j)).mean(1),
        )

    t3 = time.perf_counter()
    v = m[split == 2]
    val = scores(2)
    cuts = {
        k: calibrate(s, v["kind"] > 0, v["profile"], v["user"], old)
        for k, s in val.items()
    }
    h = cut(val["tail"], v["kind"] == TYPES.index("amount"))
    save(E / f"cuts{seed}_{rate}.json", dict(weights=weights, cuts=cuts, h=h))
    t4 = time.perf_counter()
    test = m[split == 3]
    s = scores(3)
    thresholds = {
        k: limits(
            cuts[k], test["profile"], test["user"], "global" if k == "r4" else "profile"
        )
        for k in s
    }
    s["r9"] = rescue(s["r6"], thresholds["r6"], s["tail"], h)
    thresholds["r9"] = np.zeros(len(test))
    t5 = time.perf_counter()
    common = dict(seed=seed, rate=rate)
    out = {k: [] for k in ["metrics", "profiles", "types", "users", "timing"]}
    for k, b in s.items():
        met, prof, kinds, _ = summarize(test, b, thresholds[k])
        for field, rows in [("metrics", [met]), ("profiles", prof), ("types", kinds)]:
            out[field].extend(dict(**common, model=k, **r) for r in rows)
        pred = b >= thresholds[k]
        pos = test["kind"] > 0
        for uid in np.unique(test["user"]):
            i = test["user"] == uid
            out["users"].append(
                dict(
                    **common,
                    model=k,
                    user=uid,
                    profile=test["profile"][i][0],
                    tp=sum(pred[i] & pos[i]),
                    fp=sum(pred[i] & ~pos[i]),
                    fn=sum(~pred[i] & pos[i]),
                )
            )
    out["timing"].append(
        dict(
            **common,
            n=len(m),
            bp=10000 * (m["kind"] > 0).mean(),
            train=train.sum(),
            cal=(split == 1).sum(),
            threshold=(split == 2).sum(),
            test=len(test),
            load=clock - start,
            fit=t1 - clock,
            features=t2 - t1,
            calibration=t3 - t2,
            selection=t4 - t3,
            inference=t5 - t4,
            peak_mib=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 2**20,
        )
    )
    for k, rows in out.items():
        write(E / f"{k}{seed}_{rate}.csv", rows)


if __name__ == "__main__":
    for seed in C["seeds"]:
        while not (E / str(seed) / "generation.json").exists():
            time.sleep(3)
        for rate in C["rates"]:
            if not (E / f"timing{seed}_{rate}.csv").exists():
                run(seed, rate)
            print(seed, rate, flush=True)
