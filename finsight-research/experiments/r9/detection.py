"""Predefined day-close rescue rule, matched controls and cluster analysis."""

from time import perf_counter
import numpy as np
from threadpoolctl import threadpool_limits
from experiments.r4.models import Statistical, Tail
from experiments.r4.data_loader import TYPES
from experiments.r4.evaluation import compare
from experiments.r4.runner import peak_mib
from experiments.r5.adaptive import Adaptive, FULL, combine, cut, calibrate, limits
from experiments.r5.datasets import config
from experiments.r5.study import Fit, read
from experiments.r5.runner import summarize
from experiments.r6.fusion import channels, calibration, evidence, fuse
from experiments.shared.data import cfg, write, save
from .data import C, DATA, OUT


def rescue(s, t, a, h):
    # Margin is used instead of division where an empirical quantile could be zero.
    return np.maximum(s - t, (a - h) / max(1, abs(h)))


def clustered(y, p, u, pred):
    unique, idx = np.unique(u, return_inverse=True)
    profiles = np.zeros(len(unique), int)
    profiles[idx] = p
    rng = np.random.default_rng(C["seed"])
    weights = np.zeros((C["replicates"], len(unique)))
    for profile in np.unique(p):
        mask = profiles == profile
        n = int(mask.sum())
        weights[:, mask] = rng.multinomial(n, np.full(n, 1 / n), len(weights))
    counts = np.column_stack([np.bincount(idx, weights=k) for k in (pred & y, pred, y)])
    hit, alerts, positives = (weights @ counts).T
    return {
        k: np.quantile(v, [0.025, 0.975]).tolist()
        for k, v in dict(
            precision=hit / alerts.clip(1), recall=hit / positives.clip(1)
        ).items()
    }


def experiment(seed, rate, out):
    d = out / str(seed) / str(rate)
    d.mkdir(exist_ok=False, parents=True)
    start = perf_counter()
    old = config()
    x, m, part, events = read(DATA / str(seed) / f"bp_{rate}")
    tick = perf_counter()
    train = x[part == 0]
    fit = Fit(train, m["profile"][part == 0], old)
    iqr = Statistical("iqr", 1.5).fit(train)
    fitted = perf_counter()
    base, z, _, cost = fit.signals(x, m["user"], m["profile"], part, events)
    features = perf_counter()
    v = part[part > 0] == 1
    va = m[part == 1]
    y = va["kind"] > 0
    p = va["profile"]
    adaptive = Adaptive(z[v], p, y, old)
    _, _, weights, _ = adaptive.train(p, y, FULL)
    model = calibration(channels(z[v], x[part == 1]), y, cfg(6))

    def signals(mask, which):
        a = x[part == which]
        profiles = m["profile"][part == which]
        raw = channels(z[mask], a)
        calibrated = evidence(raw, model)
        fused, active = fuse(calibrated, a, profiles)
        legacy = combine(adaptive.norm.transform(z[mask]), profiles, weights).sum(1)
        return dict(
            r4=base[mask],
            r5=legacy,
            r6=fused["context"],
            all_profile=fused["all"],
            context_global=fused["context"],
            masked_max=active.max(1),
            masked_mean=active.mean(1),
            without_amount=fused["omit_amount"],
            r6_amount=fused["amount"],
            raw_amount=raw[:, 0],
            r5_user=z[mask, 0],
            mad=fit.mad.score(a),
            iqr=iqr.score(a),
            relative=z[mask, 8],
        )

    val = signals(v, 1)
    keys = ["r5_user", "relative", "mad"]

    def matrix(scores):
        return np.column_stack([scores[k] for k in keys])

    tail = Tail(np.sort(matrix(val), axis=0))
    val["tail"] = tail.transform(matrix(val)).mean(1)
    target = va["kind"] == TYPES.index("amount")
    h = cut(val["tail"], target)
    policies = {
        k: (
            "global"
            if k
            in [
                "r4",
                "r5_user",
                "context_global",
                "r6_amount",
                "raw_amount",
                "mad",
                "iqr",
                "relative",
                "tail",
            ]
            else "profile"
        )
        for k in val
    }
    cuts = {k: calibrate(s, y, p, va["user"], old) for k, s in val.items()}
    save(
        d / "selection.json",
        dict(weights=weights, policies=policies, thresholds=cuts, rescue=h),
    )
    frozen = perf_counter()
    test = m[part == 2]
    s = signals(~v, 2)
    s["tail"] = tail.transform(matrix(s)).mean(1)
    p, u = test["profile"], test["user"]
    t = {k: limits(cuts[k], p, u, policies[k]) for k in s}
    s["r9"] = rescue(s["r6"], t["r6"], s["tail"], h)
    t["r9"] = np.zeros(len(p))
    s["tail_specific"] = s["tail"]
    t["tail_specific"] = np.full(len(p), h)
    done = perf_counter()
    observed = {}
    prof = []
    kinds = []
    preds = {}
    for name, a in s.items():
        overall, profiles, types, _ = summarize(test, a, t[name])
        observed[name] = overall
        prof.extend(dict(model=name, **row) for row in profiles)
        kinds.extend(dict(model=name, **row) for row in types)
        if name in ("r4", "r5", "r6", "r9"):
            preds[name] = a >= t[name]
    write(d / "metrics.csv", (dict(model=k, **v) for k, v in observed.items()))
    write(d / "profiles.csv", prof)
    write(d / "types.csv", kinds)
    stats = compare(
        test,
        preds,
        observed,
        dict(seed=C["seed"], replicates=C["replicates"], confidence=0.95),
        len(C["rates"]) * len(C["seeds"]),
    )
    stats["operating"] = {
        k: clustered(test["kind"] > 0, p, u, a) for k, a in preds.items()
    }
    save(d / "intervals.json", stats)
    save(
        d / "time.json",
        dict(
            load=tick - start,
            fit=fitted - tick,
            features=features - fitted,
            calibration=frozen - features,
            inference=done - frozen,
            total=perf_counter() - start,
            peak=peak_mib(),
            **cost,
        ),
    )
    print(seed, rate, flush=True)


def run(out):
    with threadpool_limits(C["threads"]):
        for seed in C["seeds"]:
            for rate in C["rates"]:
                experiment(seed, rate, out)


if __name__ == "__main__":
    run(OUT / "detection")
