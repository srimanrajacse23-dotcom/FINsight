"""Three independent matched R4, R5 and specialist runs."""

from time import perf_counter
import numpy as np
from threadpoolctl import threadpool_limits
from generator.config import PROFILES
from experiments.shared.data import (
    cfg,
    dest,
    arm,
    write,
    finish,
    save,
    rows,
    verify,
    ROOT,
)
from experiments.r5.datasets import config
from experiments.r5.study import Fit, read
from experiments.r5.runner import summarize, matrix
from experiments.r5.adaptive import (
    Adaptive,
    FULL,
    combine,
    cut,
    calibrate,
    limits,
    budget,
)
from experiments.r4.evaluation import compare
from experiments.r4.data_loader import TYPES
from .fusion import channels, route, calibration, evidence, fuse, pairs, workload, NAMES


def run(seed, c):
    d = dest(6, seed)
    d.mkdir(parents=True, exist_ok=False)
    old = config(ROOT / c["baseline"])
    x, m, part, events = read(arm(seed))
    tick = perf_counter()
    a = part == 0
    fit = Fit(x[a], m["profile"][a], old)
    base, z, _, cost = fit.signals(x, m["user"], m["profile"], part, events)
    shared = perf_counter() - tick
    v = part[part > 0] == 1
    va = m[part == 1]
    y = va["kind"] > 0
    p = va["profile"]
    start = perf_counter()
    adaptive = Adaptive(z[v], p, y, old)
    _, _, w, s = adaptive.train(p, y, FULL)
    r5time = perf_counter() - start
    start = perf_counter()
    xv = x[part == 1]
    raw = channels(z[v], xv)
    models = calibration(raw, y, c)
    val, _ = fuse(evidence(raw, models), xv, p)
    val.update(r4=base[v], r5=s)
    cuts = {k: calibrate(a, y, p, va["user"], old) for k, a in val.items()}
    caps = {k: {b: budget(a, b) for b in c["budgets"]} for k, a in val.items()}
    duplicate_cut = cut(raw[:, 2], va["kind"] == TYPES.index("duplicate"))
    save(
        d / "frozen.json",
        dict(
            weights=w,
            cuts=cuts,
            budgets=caps,
            duplicate=duplicate_cut,
            calibration=[
                dict(
                    grid=levels.tolist(),
                    levels=i.X_thresholds_.tolist(),
                    values=i.y_thresholds_.tolist(),
                )
                for levels, i in models
            ],
        ),
    )
    calibration_seconds = perf_counter() - start
    t = part == 2
    xt = x[t]
    test = m[t]
    p, u = test["profile"], test["user"]
    tick = perf_counter()
    raw = channels(z[~v], xt)
    ev = evidence(raw, models)
    scores, active = fuse(ev, xt, p)
    fusion = perf_counter() - tick
    tick = perf_counter()
    scores.update(r4=base[~v], r5=combine(adaptive.norm.transform(z[~v]), p, w).sum(1))
    r5time += perf_counter() - tick
    thresholds = {
        k: limits(
            cuts[k],
            p,
            u,
            "profile"
            if k in ("r5", "profile", "context") or k.startswith("omit_")
            else "global",
        )
        for k in scores
    }
    hits = {k: s >= thresholds[k] for k, s in scores.items()}
    ids = np.char.decode(test["id"], "ascii")
    matrix(d / "specialist_scores.csv", ids, NAMES, ev)
    matrix(
        d / "specialist_predictions.csv",
        ids,
        NAMES,
        np.column_stack([hits[k] for k in NAMES]).astype(int),
    )
    matrix(
        d / "fused_predictions.csv",
        ids,
        scores,
        np.column_stack(list(hits.values())).astype(int),
    )
    matrix(d / "routing_decisions.csv", ids, NAMES, route(xt, p, "context").astype(int))
    es = [events[i] for i in np.flatnonzero(t)]

    def explanations():
        for i, e in enumerate(es):
            order = np.argsort(-active[i])
            j = order[0]
            yield dict(
                transaction_id=ids[i],
                user=int(u[i]),
                day=e.day,
                profile=PROFILES[p[i]],
                category=e.category,
                paise=e.amount,
                primary=NAMES[j],
                support="|".join(NAMES[q] for q in order[1:] if active[i, q] > 0),
                raw=raw[i, j],
                score=scores["context"][i],
                threshold=thresholds["context"][i],
                alert=int(hits["context"][i]),
                version="R6.1",
            )

    write(d / "explanation_records.csv", explanations())
    candidates = list(pairs(es, u, old["duplicate"]))
    truth = (
        {
            frozenset((r["transaction_id"], r["related_transaction_id"]))
            for r in rows(arm(seed) / "anomaly_labels.csv")
            if r["anomaly_type"] == "duplicate" and r["transaction_id"] in idset
        }
        if (idset := set(ids))
        else set()
    )
    pairs_out = [
        dict(
            first=ids[i],
            second=ids[j],
            similarity=s,
            flag=int(s >= duplicate_cut),
            actual=int(frozenset((ids[i], ids[j])) in truth),
        )
        for i, j, s in candidates
    ]
    write(d / "duplicate_pair_results.csv", pairs_out)
    dup = test["kind"] == TYPES.index("duplicate")
    flagged = raw[:, 2] >= duplicate_cut
    save(
        d / "duplicate_summary.json",
        dict(
            pairs=[
                len(truth),
                sum(r["flag"] for r in pairs_out),
                sum(r["flag"] * r["actual"] for r in pairs_out),
            ],
            transactions=[dup.sum(), flagged.sum(), (dup & flagged).sum()],
        ),
    )
    observed = {}
    profile = []
    types = []
    workloads = []
    for k, s in scores.items():
        overall, pr, ty, _ = summarize(test, s, thresholds[k])
        observed[k] = overall
        profile.extend(dict(model=k, **r) for r in pr)
        types.extend(dict(model=k, **r) for r in ty)
        for b, h in caps[k].items():
            positive = test["kind"] > 0
            n, tp = workload(s, positive, b)
            workloads.append(
                dict(
                    model=k,
                    budget=b,
                    n=len(s),
                    positives=positive.sum(),
                    alerts=(s >= h).sum(),
                    tp=((s >= h) & positive).sum(),
                    fixed=n,
                    expected_tp=tp,
                )
            )
    write(d / "budgets.csv", workloads)
    write(d / "profiles.csv", profile)
    write(d / "types.csv", types)
    write(d / "r6_metrics.csv", (dict(model=k, **r) for k, r in observed.items()))
    write(
        d / "r6_ablation.csv",
        (
            dict(model=k, delta=r["f1"] - observed["context"]["f1"])
            for k, r in observed.items()
            if k.startswith("omit_")
        ),
    )
    save(
        d / "intervals.json",
        compare(
            test,
            hits,
            observed,
            dict(seed=c["seed"], replicates=c["replicates"], confidence=0.95),
            len(c["seeds"]),
        ),
    )
    finish(
        6,
        seed,
        baseline=old,
        seconds=dict(
            shared=shared,
            r5_extra=r5time,
            calibration=calibration_seconds,
            fusion=fusion,
            **cost,
        ),
    )
    verify(6, seed)
    print(seed, len(ids), flush=True)


if __name__ == "__main__":
    c = cfg(6)
    with threadpool_limits(c["threads"]):
        for seed in c["seeds"]:
            run(seed, c)
