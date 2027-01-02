"""Descriptive seed means and paired user-cluster intervals."""

from collections import defaultdict
import json
from statistics import mean, median
import numpy as np
from experiments.shared.data import rows, write
from .data import DATA, OUT, C, ROOT

DOC = ROOT / "paper/tables"


def group(records, *fields):
    result = defaultdict(list)
    for r in records:
        result[tuple(r[k] for k in fields)].append(r)
    return result


def avg(records, key):
    return mean(float(r[key]) for r in records)


def summarize(records, fields, metrics):
    for keys, rs in group(records, *fields).items():
        yield dict(
            **dict(zip(fields, keys)), **{k: avg(rs, k) for k in metrics.split()}
        )


def ci(records, metric):
    rng = np.random.default_rng(C["seed"])
    count = np.zeros(C["replicates"])
    total = count.copy()
    for rs in group(records, "seed", "profile").values():
        users = list(group(rs, "user").values())
        n = len(users)
        weights = rng.multinomial(n, np.full(n, 1 / n), len(count))
        counts = np.array([len(v) for v in users])
        total += weights @ np.array([sum(float(r[metric]) for r in v) for v in users])
        count += weights @ counts
    return np.quantile(total / count, [0.025, 0.975])


def collect(file):
    return [
        dict(seed=s, **r)
        for s in C["seeds"]
        for r in rows(OUT / "finance" / str(s) / (file + ".csv"))
    ]


def aggregate():
    sets = []
    overall = []
    types = []
    profiles = []
    contrast = []
    bench = []

    def read(path):
        return json.loads(path.read_text())

    for s in C["seeds"]:
        for rate in C["rates"]:
            d = OUT / "detection" / str(s) / str(rate)
            m = read(DATA / str(s) / f"bp_{rate}" / "manifest.json")
            sets.append(
                dict(
                    seed=s,
                    rate=rate,
                    total=m["transactions"],
                    injected=m["anomalous"],
                    **{k: sum(v.values()) for k, v in m["partitions"].items()},
                    **m["types"],
                    **m["sha256"],
                )
            )
            intervals = read(d / "intervals.json")
            for name, dest in [
                ("metrics", overall),
                ("profiles", profiles),
                ("types", types),
            ]:
                dest.extend(
                    dict(seed=s, rate=rate, **r) for r in rows(d / (name + ".csv"))
                )
            for pair in intervals["comparisons"]:
                if (pair["left"], pair["right"]) in [("r5", "r6"), ("r6", "r9")]:
                    contrast.append(
                        dict(
                            seed=s,
                            rate=rate,
                            a=pair["right"],
                            b=pair["left"],
                            delta=-pair["f1_difference"],
                            lower=-pair["simultaneous_interval"][1],
                            upper=-pair["simultaneous_interval"][0],
                        )
                    )
            bench.append(dict(seed=s, rate=rate, **read(d / "time.json")))
    write(DOC / "datasets.csv", sets)
    write(DOC / "contrasts.csv", contrast)
    write(OUT / "benchmark.csv", bench)
    write(
        DOC / "detection.csv",
        summarize(
            overall,
            ["rate", "model"],
            "precision recall f1 f2 pr_auc roc_auc mcc specificity fpr group_recall tp fp fn tn",
        ),
    )
    write(
        DOC / "types.csv",
        summarize(types, ["rate", "model", "kind"], "recall group_recall"),
    )
    write(
        DOC / "profiles.csv",
        summarize(profiles, ["rate", "model", "profile"], "precision recall f1 fpr"),
    )
    conf = []
    for (rate, model), rs in group(overall, "rate", "model").items():
        if model not in ["r4", "r5", "r6", "r9"]:
            continue
        for k in ["pr_auc", "precision", "recall", "f1"]:
            values = [float(r[k]) for r in rs]
            boots = (
                np.random.default_rng(C["seed"])
                .choice(values, (C["replicates"], len(values)))
                .mean(1)
            )
            low, high = np.quantile(boots, [0.025, 0.975])
            conf.append(
                dict(
                    rate=rate,
                    model=model,
                    metric=k,
                    estimate=mean(values),
                    sd=np.std(values, ddof=1),
                    low=low,
                    high=high,
                )
            )
    write(DOC / "seed_intervals.csv", conf)
    for file, fields, metrics, intervals in [
        (
            "forecast",
            ["field", "method", "lead"],
            "error coverage width score",
            ["coverage", "error"],
        ),
        ("health", ["method", "scenario"], "base delta opposite aligned", ["delta"]),
        (
            "recommend",
            ["method"],
            "relevant specific actionable numeric supported profile_fit priority",
            ["relevant", "priority"],
        ),
    ]:
        a = collect(file)
        result = []
        for keys, rs in group(a, *fields).items():
            summary = next(summarize(rs, fields, metrics))
            if file == "forecast":
                summary["median_width"] = median(float(r["width"]) for r in rs)
            for key in intervals:
                summary[key + "_low"], summary[key + "_high"] = ci(rs, key)
            result.append(summary)
        write(DOC / (file + ".csv"), result)
        write(
            DOC / (file + "_profile.csv"), summarize(a, [*fields, "profile"], metrics)
        )
        if file == "recommend":
            diffs = []
            for rs in group(a, "seed", "user", "scenario").values():
                v = {r["method"]: int(r["relevant"]) for r in rs}
                diffs.append(dict(rs[0], delta=v["integrated"] - v["history"]))
            print("Integrated minus history", avg(diffs, "delta"), ci(diffs, "delta"))
    write(
        DOC / "external.csv",
        summarize(list(rows(OUT / "external.csv")), ["model", "lead"], "error"),
    )
    print("Rows", sum(s["total"] for s in sets), sum(s["testing"] for s in sets))
    print(
        "Detector seconds",
        sum(r["total"] for r in bench),
        "peak",
        max(r["peak"] for r in bench),
    )


if __name__ == "__main__":
    aggregate()
