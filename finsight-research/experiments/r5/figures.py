"""Research figures and compact equal-seed summaries of frozen outputs."""

import csv
import json
from statistics import mean, stdev
import matplotlib

matplotlib.use("Agg")
from matplotlib import pyplot as plt
import numpy as np
from .datasets import ROOT, config


def read(folder, key):
    with (folder / (key + ".csv")).open() as stream:
        return list(csv.DictReader(stream))


def avg(data, k, **filters):
    return mean(
        float(r[k]) for r in data if all(r[f] == str(v) for f, v in filters.items())
    )


def collect(c):
    root = ROOT / c["results"]
    data = {}
    intervals = []
    for seed in [*c["seeds"], "transfer"]:
        for rate in c["rates"]:
            folder = root / str(seed) / f"bp_{rate}"
            for key in [
                "evaluation_metrics",
                "anomaly_type_metrics",
                "profile_metrics",
                "alert_budget_results",
                "computational_metrics",
            ] + ([] if seed == "transfer" else ["duplicate_metrics"]):
                for row in read(folder, key):
                    data.setdefault(key, []).append(
                        dict(seed=str(seed), rate=str(rate), **row)
                    )
            stat = json.loads((folder / "confidence_intervals.json").read_text())
            pair = next(
                i
                for i in stat["comparisons"]
                if i["left"] == "r4" and i["right"] == "complete"
            )
            intervals.append(
                (
                    seed,
                    rate,
                    -pair["f1_difference"],
                    *[-q for q in pair["simultaneous_interval"][::-1]],
                )
            )
    return data, intervals


def draw(c):
    root = ROOT / c["results"]
    dest = root / "figures"
    dest.mkdir(exist_ok=True)
    datasets, ci = collect(c)
    data = {
        k: [r for r in rows if r["seed"] != "transfer"] for k, rows in datasets.items()
    }
    overall = data["evaluation_metrics"]
    profiles = data["profile_metrics"]
    types = data["anomaly_type_metrics"]
    budgets = data["alert_budget_results"]
    cost = data["computational_metrics"]
    dup = data["duplicate_metrics"]
    models = ["r4", "complete"]
    labels = ["R4 fixed", "R5 adaptive"]
    colors = ["#415978", "#007F73", "#B3641D", "#924B81"]
    rates = c["rates"]
    ticks = [f"{r / 100:g}%" for r in rates]

    def new(title, h=4.8):
        fig, ax = plt.subplots(figsize=(9, h), layout="constrained")
        ax.set_title(title, loc="left", weight="bold", pad=15)
        ax.spines[["right", "top"]].set_visible(False)
        ax.grid(axis="y", alpha=0.2)
        ax.set_axisbelow(True)
        return fig, ax

    def save(
        fig, ax, name, note="Equal-weight mean across nine chronological experiments."
    ):
        if ax.get_legend_handles_labels()[0]:
            ax.legend(frameon=False, ncols=2)
        fig.supxlabel(note, fontsize=9, color="#394357")
        for ext in ["png", "pdf"]:
            fig.savefig(dest / (name + "." + ext), dpi=320)
        plt.close(fig)

    def bars(
        name,
        title,
        x,
        y,
        series,
        legend=labels,
        note="Equal-weight mean across nine chronological experiments.",
    ):
        f, a = new(title)
        w = 0.75 / len(series)
        for i, v in enumerate(series):
            a.bar(
                np.arange(len(x)) + w * (i - (len(series) - 1) / 2),
                v,
                w,
                color=colors[i],
                label=legend[i],
            )
        a.set_xticks(range(len(x)), x)
        a.set_ylabel(y)
        a.set_ylim(top=max(max(v) for v in series) * 1.29 + 0.001)
        save(f, a, name, note)

    def compare(rows, k, field, items):
        return [
            [avg(rows, k, model=m, **{field: item}) for item in items] for m in models
        ]

    note = "Mean of three seeds at each target prevalence."
    bars(
        "overall",
        "Detection quality by target prevalence",
        ticks,
        "F1",
        compare(overall, "f1", "rate", rates),
        note=note,
    )
    bars(
        "profiles",
        "Financial profile comparison",
        c["profiles"],
        "F1",
        compare(profiles, "f1", "profile", c["profiles"]),
    )
    kinds = list(dict.fromkeys(r["kind"] for r in types))
    bars(
        "types",
        "Recall among injected transactions",
        [k.replace("_", "\n") for k in kinds],
        "Recall",
        compare(types, "recall", "kind", kinds),
    )
    bars(
        "thresholds",
        "Calibration policy and error rates",
        c["methods"],
        "Fraction of class",
        [
            [avg(overall, k, model="cut_" + mode) for mode in c["methods"]]
            for k in ["fpr", "fnr", "f1"]
        ],
        ["False positive rate", "False negative rate", "F1"],
    )
    for key in ["tradeoff", "budget"]:
        f, a = new("Frozen validation budgets applied to test transactions")
        for i, m in enumerate(models):
            points = [
                dict((k, avg(budgets, k, model=m, budget=b)) for k in ["recall", "fpr"])
                for b in c["budgets"]
            ]
            a.plot(
                [p["fpr"] * 1000 for p in points]
                if key == "tradeoff"
                else c["budgets"],
                [p["recall"] for p in points],
                marker="o",
                label=labels[i],
                color=colors[i],
            )
        a.set(
            xlabel="False positives per 1,000 negatives"
            if key == "tradeoff"
            else "Validation capacity per 1,000 transactions",
            ylabel="Recall",
        )
        save(
            f,
            a,
            key,
            "Targets 5, 10, 20 and 50 per 1,000. Realized test workload can drift.",
        )
    names = list(
        dict.fromkeys(r["model"] for r in overall if not r["model"].startswith("cut_"))
    )
    f, a = new("Ablation and standalone models", 7)
    a.barh(
        [n.replace("_", " ") for n in names],
        [avg(overall, "f1", model=m) for m in names],
        color=[colors[1] if m == "complete" else colors[0] for m in names],
    )
    a.set_xlabel("Mean test F1")
    save(f, a, "ablation")
    bars(
        "stability",
        "Adaptive F1 by independent population",
        ticks,
        "F1",
        [
            [avg(overall, "f1", model="complete", rate=r, seed=s) for r in rates]
            for s in c["seeds"]
        ],
        list(map(str, c["seeds"])),
        "Each seed has its own training and calibration history.",
    )
    bars(
        "duplicates",
        "Standalone duplicate matching",
        ticks,
        "Fraction",
        [[avg(dup, k, rate=r) for r in rates] for k in ["precision", "recall", "f1"]],
        ["Precision", "Recall", "F1"],
        note,
    )
    subset = ["frequency", "merchant_activity", "recurring"]
    bars(
        "temporal",
        "Specialist and combined detector recall",
        ["Frequency", "Merchant activity", "Recurring"],
        "Recall",
        [
            [
                avg(
                    types,
                    "recall",
                    kind=k,
                    model=("recurring" if k == "recurring" else "temporal")
                    if m == "specialist"
                    else m,
                )
                for k in subset
            ]
            for m in [*models, "specialist"]
        ],
        [*labels, "Specialist"],
    )
    bars(
        "cost",
        "Shared pipeline cost per arm",
        ticks,
        "Elapsed seconds",
        compare(cost, "total_seconds", "rate", rates),
        note="Includes shared validation and test feature work. Excludes reading and reporting.",
    )
    f, a = new("Paired F1 difference with simultaneous intervals", 6)
    for i, (s, r, v, lo, hi) in enumerate(ci):
        a.errorbar(
            v,
            i,
            xerr=[[v - lo], [hi - v]],
            fmt="o",
            color=colors[1 if s != "transfer" else 2],
        )
    a.axvline(0, color="gray", ls="--")
    a.set_yticks(range(len(ci)), [f"{s} · {r / 100:g}%" for s, r, *_ in ci])
    a.set_xlabel("R5 minus R4 test F1")
    save(
        f,
        a,
        "intervals",
        "Profile-stratified user bootstrap with family-wise adjustment across arms and methods.",
    )
    lines = []

    def table(title, header, rows):
        lines.extend(
            [
                "",
                "## " + title,
                "",
                "|" + "|".join(header) + "|",
                "|" + "---|" * len(header),
            ]
        )
        for row in rows:
            lines.append(
                "|"
                + "|".join(f"{v:.5f}" if isinstance(v, float) else str(v) for v in row)
                + "|"
            )

    keys = "precision recall f1 f2 pr_auc average_precision mcc fpr roc_auc group_recall group_precision".split()
    table(
        "Chronological means by target",
        ["bp", "model", *keys],
        [
            [r, m, *[avg(overall, k, rate=r, model=m) for k in keys]]
            for r in rates
            for m in models
        ],
    )
    table(
        "F1 across independent fits",
        ["bp", "model", "mean", "sample SD", *map(str, c["seeds"]), "transfer"],
        [
            [
                r,
                m,
                mean(v),
                stdev(v),
                *v,
                avg(
                    datasets["evaluation_metrics"],
                    "f1",
                    model=m,
                    seed="transfer",
                    rate=r,
                ),
            ]
            for r in rates
            for m in models
            for v in [[avg(overall, "f1", rate=r, seed=s, model=m) for s in c["seeds"]]]
        ],
    )
    table("Paired F1 differences", ["seed", "bp", "R5 minus R4", "lower", "upper"], ci)
    for title, rows, field, values, cols in [
        (
            "Profiles",
            profiles,
            "profile",
            c["profiles"],
            ["precision", "recall", "f1", "fpr"],
        ),
        ("Interventions", types, "kind", kinds, ["recall", "group_recall"]),
    ]:
        table(
            title,
            [field, "model", *cols, "seed SD of " + cols[-2]],
            [
                [
                    v,
                    m,
                    *[avg(rows, k, model=m, **{field: v}) for k in cols],
                    stdev(
                        avg(rows, cols[-2], model=m, seed=s, **{field: v})
                        for s in c["seeds"]
                    ),
                ]
                for v in values
                for m in models
            ],
        )
    table(
        "Threshold alternatives",
        ["policy", "F1", "FPR", "FNR", "mean profile F1 range"],
        [
            [
                m,
                *[avg(overall, k, model="cut_" + m) for k in ["f1", "fpr", "fnr"]],
                mean(
                    np.ptp(
                        [
                            avg(
                                profiles,
                                "f1",
                                model="cut_" + m,
                                seed=s,
                                rate=r,
                                profile=p,
                            )
                            for p in c["profiles"]
                        ]
                    )
                    for s in c["seeds"]
                    for r in rates
                ),
            ]
            for m in c["methods"]
        ],
    )
    cols = ["alerts", "tp", "fp", "fn", "precision", "recall"]
    table(
        "Frozen budgets per thousand, mean counts per arm",
        ["budget", "model", *cols],
        [
            [b, m, *[avg(budgets, k, budget=b, model=m) for k in cols]]
            for b in c["budgets"]
            for m in models
        ],
    )
    table(
        "Duplicate specialist",
        ["bp", "precision", "recall", "F1", "false matches", "missed"],
        [
            [
                r,
                *[
                    avg(dup, k, rate=r)
                    for k in ("precision", "recall", "f1", "fp", "fn")
                ],
            ]
            for r in rates
        ],
    )
    cols = ["fit_seconds", "feature_seconds", "inference_seconds", "total_seconds"]
    table(
        "Timing",
        ["model", *cols],
        [[m, *[avg(cost, k, model=m) for k in cols]] for m in models],
    )
    (root / "summary.md").write_text("\n".join(lines) + "\n")
    lines.clear()
    cols = ["precision", "recall", "f1", "pr_auc", "mcc", "fpr"]
    table(
        "Equal-arm means",
        ["model", *cols, "total seconds", "F1 minus full"],
        [
            [
                m,
                *[avg(overall, k, model=m) for k in cols],
                avg(cost, "total_seconds", model=m),
                avg(overall, "f1", model=m) - avg(overall, "f1", model="complete"),
            ]
            for m in names
        ],
    )
    (root / "ablation.md").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    draw(config())
