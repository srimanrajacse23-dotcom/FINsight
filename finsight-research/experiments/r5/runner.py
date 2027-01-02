"""Frozen chronological study and first-to-last independent population transfer."""

import csv
import json
import platform
from time import perf_counter
import numpy as np
from threadpoolctl import threadpool_limits
from generator.dataset import checksum
from generator.validation import check
from experiments.r4.data_loader import TYPES
from experiments.r4.evaluation import metrics, breakdown, compare, ratio
from experiments.r4.runner import save, peak_mib
from experiments.r4.reporting import table
from .datasets import config, ROOT, protected
from .study import read, Fit
from .adaptive import Adaptive, NAMES, MODELS, budget, calibrate, combine, limits, cut


def matrix(path, ids, header, values):
    with path.open("w", newline="") as f:
        writer = csv.writer(f, lineterminator="\n")
        writer.writerow(["transaction_id", *header])
        for tid, row in zip(ids, values, strict=True):
            writer.writerow([tid, *row])


def train(base, v, p, u, kind, c):
    start = perf_counter()
    y = kind > 0
    model = Adaptive(v, p, y, c)
    common = perf_counter() - start
    specs = {}
    times = {}
    for name in ["r4", *MODELS]:
        start = perf_counter()
        if name == "r4":
            alpha, w, score = None, None, base
        else:
            _, alpha, w, score = model.train(p, y, MODELS[name])
        cuts = calibrate(score, y, p, u, c)
        specs[name] = dict(
            weights=w,
            alpha=alpha,
            cuts=cuts,
            budgets={b: budget(score, b) for b in c["budgets"]},
        )
        if name == "duplicate":
            specs[name]["duplicate_cut"] = cut(score, kind == TYPES.index("duplicate"))
        times[name] = perf_counter() - start + (0 if name == "r4" else common)
    return model, specs, times


def predict(base, t, p, u, frozen, c, transfer=False):
    model, specs, _ = frozen
    start = perf_counter()
    norm = model.norm.transform(t)
    common = perf_counter() - start
    results = {}
    for name, s in specs.items():
        if transfer and name not in ("complete", "r4"):
            continue
        start = perf_counter()
        if name == "r4":
            score = base
        else:
            contributions = combine(norm, p, s["weights"])
            score = contributions.sum(1)
            if name == "complete":
                explanation = contributions
        mode = (
            "global"
            if name in ("r4", "no_profile_cut", "global_amount", "amount")
            else "profile"
        )
        modes = [(name, mode)]
        if name == "complete" and not transfer:
            modes.extend(("cut_" + k, k) for k in c["methods"])
        for key, policy in modes:
            threshold = limits(s["cuts"], p, u, policy)
            results[key] = (
                name,
                policy,
                score,
                threshold,
                perf_counter() - start + (0 if name == "r4" else common),
            )
    return results, explanation


def summarize(truth, score, t):
    # Operating metrics use the local cut. Rank metrics retain the original continuous score.
    hit = score >= t
    summary = metrics(truth["kind"] > 0, score, 0)
    profiles, types, groups = breakdown(truth, score - t, 0)
    for mask, row in [
        (np.ones(len(hit), bool), summary),
        *((truth["profile"] == i, row) for i, row in enumerate(profiles)),
    ]:
        if not mask.any():
            continue
        y = truth["kind"][mask] > 0
        exact = metrics(y, score[mask], 0)
        row.update(metrics(y, hit[mask].astype(float), 0.5))
        for k in ("pr_auc", "roc_auc", "average_precision"):
            row[k] = exact[k]
        row["threshold"] = float(t[mask][0]) if np.ptp(t[mask]) == 0 else "variable"
    found = sum(g["detected"] > 0 for g in groups)
    summary.update(
        groups=len(groups),
        group_hits=found,
        group_missed=len(groups) - found,
        group_recall=ratio(found, len(groups)),
        group_precision=ratio(found, found + summary["fp"]),
    )
    return summary, profiles, types, groups


def report(out, truth, results, frozen, c, cost, fit, elapsed):
    _, specs, times = frozen
    observed = {}
    hits = {}
    tables = {
        k: []
        for k in (
            "profile_metrics",
            "anomaly_type_metrics",
            "group_metrics",
            "alert_budget_results",
            "computational_metrics",
        )
    }
    for key, (name, mode, score, t, sec) in results.items():
        hits[key] = score >= t
        m, profiles, types, groups = summarize(truth, score, t)
        observed[key] = m
        for label, rows in [
            ("profile_metrics", profiles),
            ("anomaly_type_metrics", types),
            ("group_metrics", groups),
        ]:
            tables[label].extend(
                dict(model=key, **r)
                for r in rows
                if label != "profile_metrics" or r["profile"] in c["profiles"]
            )
        for b, threshold in specs[name]["budgets"].items():
            tables["alert_budget_results"].append(
                dict(
                    model=key, budget=b, **metrics(truth["kind"] > 0, score, threshold)
                )
            )
        feature = 0 if name == "r4" else cost["context"]
        training = (fit.r4_time if name == "r4" else fit.time) + times[name]
        inference = sec + cost["r4_score"]
        tables["computational_metrics"].append(
            dict(
                model=key,
                fit_seconds=training,
                feature_seconds=feature,
                inference_seconds=inference,
                total_seconds=training + feature + inference,
                peak_process_mib=peak_mib(),
                read_seconds=elapsed,
                **cost,
            )
        )
    if "duplicate" in results:
        table(
            out / "duplicate_metrics.csv",
            [
                metrics(
                    truth["kind"] == TYPES.index("duplicate"),
                    results["duplicate"][2],
                    specs["duplicate"]["duplicate_cut"],
                )
            ],
        )
    for k, rows in tables.items():
        table(out / (k + ".csv"), rows)
    rows = [dict(model=k, **m) for k, m in observed.items()]
    table(out / "evaluation_metrics.csv", rows)
    table(
        out / "ablation_results.csv",
        [
            dict(**r, delta_from_complete=r["f1"] - observed["complete"]["f1"])
            for r in rows
            if not r["model"].startswith("cut_")
        ],
    )
    save(
        out / "confidence_intervals.json",
        compare(
            truth,
            hits,
            observed,
            dict(seed=c["seed"], replicates=c["replicates"], confidence=0.95),
            len(c["rates"]) * (len(c["seeds"]) + 1),
        ),
    )
    return rows


def experiment(folder, out, c, source=None):
    out.mkdir(parents=True, exist_ok=False)
    start = perf_counter()
    x, meta, part, events = read(folder)
    elapsed = perf_counter() - start
    train_mask = part == 0
    fit = source[0] if source else Fit(x[train_mask], meta["profile"][train_mask], c)
    base, z, detail, cost = fit.signals(x, meta["user"], meta["profile"], part, events)
    val = part[part > 0] == 1
    valid = meta[part == 1]
    frozen = (
        source[1]
        if source
        else train(base[val], z[val], valid["profile"], valid["user"], valid["kind"], c)
    )
    save(out / "threshold_selection.json", frozen[1])
    save(
        out / "profile_calibration.json",
        {k: v["cuts"]["profile"] for k, v in frozen[1].items()},
    )
    test = part == 2
    p, u = meta["profile"][test], meta["user"][test]
    results, explain = predict(base[~val], z[~val], p, u, frozen, c, bool(source))
    ids = np.char.decode(meta["id"][test], "ascii")
    matrix(
        out / "predictions.csv",
        ids,
        results,
        np.column_stack([v[2] >= v[3] for v in results.values()]).astype(int),
    )
    matrix(
        out / "adaptive_anomaly_scores.csv",
        ids,
        results,
        np.column_stack([v[2] for v in results.values()]),
    )
    matrix(out / "component_contributions.csv", ids, NAMES, explain)
    a = z[~val]
    matrix(out / "duplicate_matches.csv", ids, ["similarity"], a[:, [5]])
    matrix(
        out / "recurring_payment_results.csv",
        ids,
        ["deviation", "late", "early"],
        np.column_stack([a[:, 4], detail[~val, 1:]]),
    )
    matrix(
        out / "temporal_detection_results.csv",
        ids,
        ["frequency", "burst", "merchant", "fallback"],
        np.column_stack([a[:, 2], a[:, 3], a[:, 6], detail[~val, 0]]),
    )
    rows = report(out, meta[test], results, frozen, c, cost, fit, elapsed)
    save(
        out / "experiment_manifest.json",
        dict(
            configuration=c,
            transfer=bool(source),
            versions=[platform.python_version(), np.__version__],
            model_config=checksum(ROOT / c["model"]),
            input_manifest=checksum(folder / "manifest.json"),
            counts=np.bincount(part).tolist(),
            files={f.name: checksum(f) for f in out.iterdir()},
        ),
    )
    print(out.relative_to(ROOT), len(ids), flush=True)
    return (fit, frozen), rows


def run(c):
    root = ROOT / c["datasets"]
    dest = ROOT / c["results"]
    dest.mkdir(parents=True, exist_ok=False)
    rows = []
    for rate in c["rates"]:
        arm = f"bp_{rate}"
        for seed in c["seeds"]:
            folder = root / str(seed) / arm
            trained, result = experiment(folder, dest / str(seed) / arm, c)
            if seed == c["seeds"][0]:
                first = trained
            rows.extend(dict(seed=seed, rate=rate, **r) for r in result)
        if len(c["seeds"]) > 1:
            _, result = experiment(folder, dest / "transfer" / arm, c, first)
            rows.extend(dict(seed="transfer", rate=rate, **r) for r in result)
    table(dest / "cross_seed_results.csv", rows)
    check(
        json.loads((root / "protected.json").read_text()) == protected(),
        "prior outputs changed",
    )


if __name__ == "__main__":
    c = config()
    with threadpool_limits(c["threads"]):
        run(c)
