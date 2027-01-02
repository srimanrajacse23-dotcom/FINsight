"""Equal-seed tables, operational checks and publication figures."""

import json
from statistics import mean
from collections import Counter
import matplotlib

matplotlib.use("Agg")
from matplotlib import pyplot as plt
import numpy as np
from .data import rows, write, cfg, dest, verify, ROOT
from experiments.r6.fusion import NAMES
from experiments.r8.local import KEYS
from experiments.r8.coach import answers

SEEDS = cfg(6)["seeds"]
P = cfg(6)["profiles"]


def load(n, file):
    return [
        dict(seed=s, **r) for s in SEEDS for r in rows(dest(n, s) / (file + ".csv"))
    ]


def vals(a, key, **kw):
    return [
        float(r[key])
        for r in a
        if all(str(r[k]) == str(v) for k, v in kw.items()) and r[key] not in ("", None)
    ]


def avg(a, key, **kw):
    return mean(vals(a, key, **kw))


def distinct(a, k):
    return list(dict.fromkeys(r[k] for r in a))


def root(n):
    return ROOT / cfg(n)["output"]


def table(path, heading, cols, lines):
    with path.open("a") as f:
        f.write(
            "\n## "
            + heading
            + "\n\n|"
            + "|".join(cols)
            + "|\n|"
            + "---|" * len(cols)
            + "\n"
        )
        for row in lines:
            f.write(
                "|"
                + "|".join(f"{x:.5f}" if isinstance(x, float) else str(x) for x in row)
                + "|\n"
            )


def figure(n, name, title, labels, series, unit, caption, kind="bar"):
    path = root(n) / "figures"
    path.mkdir(exist_ok=True)
    f, a = plt.subplots(figsize=(9, 4.6), layout="constrained")
    x = np.arange(len(labels))
    w = 0.8 / len(series)
    for i, (label, v) in enumerate(series.items()):
        color = ["#01665e", "#936129", "#415c88", "#a14f75"][i]
        if kind == "line":
            a.plot(x, v, marker="o", label=label, color=color)
        else:
            a.bar(x + w * (i - (len(series) - 1) / 2), v, w, color=color, label=label)
    a.set_xticks(x, [str(k).replace("_", "\n") for k in labels], fontsize=9)
    a.set_ylabel(unit)
    a.set_title(title, loc="left", weight="bold", pad=18)
    if len(series) > 1:
        a.legend(
            loc="lower right",
            bbox_to_anchor=(1, 1),
            ncol=len(series),
            frameon=False,
            fontsize=8,
        )
    a.spines[["top", "right"]].set_visible(False)
    a.grid(axis="y", alpha=0.2)
    a.set_axisbelow(True)
    f.supxlabel(caption, fontsize=9)
    for suffix in ["pdf", "png"]:
        f.savefig(path / (name + "." + suffix), dpi=320)
    plt.close(f)


def six():
    m = load(6, "r6_metrics")
    t = load(6, "types")
    b = load(6, "budgets")
    p = load(6, "profiles")
    path = root(6) / "summary.md"
    path.write_text("")
    names = distinct(m, "model")
    main = ["r4", "r5", "context"]
    fields = "precision recall f1 f2 pr_auc roc_auc mcc fpr group_recall".split()
    table(
        path,
        "Equal-seed means",
        ["model", *fields],
        [[k, *[avg(m, f, model=k) for f in fields]] for k in names],
    )
    for data, key, metric in [(p, "profile", "f1"), (t, "kind", "recall")]:
        table(
            path,
            key + " · " + metric,
            [key, *main],
            [
                [v, *[avg(data, metric, model=k, **{key: v}) for k in main]]
                for v in distinct(data, key)
            ],
        )
    comparisons = []
    for s in SEEDS:
        i = json.loads((dest(6, s) / "intervals.json").read_text())
        pair = next(
            a
            for a in i["comparisons"]
            if set([a["left"], a["right"]]) == {"context", "r5"}
        )
        sign = 1 if pair["left"] == "context" else -1
        comparisons.append(
            [
                s,
                *[avg(m, "f1", model=k, seed=s) for k in main],
                sign * pair["f1_difference"],
                *sorted(sign * z for z in pair["simultaneous_interval"]),
            ]
        )
    table(
        path,
        "Paired F1 contrasts",
        ["seed", *main, "R6 minus R5", "lower", "upper"],
        comparisons,
    )
    caps = distinct(b, "budget")
    for r in b:
        r["recall"] = float(r["expected_tp"]) / float(r["positives"])
        r["frozen"] = float(r["tp"]) / float(r["positives"])
    table(
        path,
        "Validation cuts versus exact retrospective workload",
        [
            "target",
            "model",
            "mean alerts",
            "frozen recall",
            "mean fixed count",
            "fixed recall",
        ],
        [
            [
                v,
                k,
                *[
                    avg(b, f, model=k, budget=v)
                    for f in ["alerts", "frozen", "fixed", "recall"]
                ],
            ]
            for v in caps
            for k in main
        ],
    )
    for name, title, keys in [
        ("specialists", "Specialist results", NAMES),
        ("routing", "Routing policies", ["all", "profile", "context"]),
        (
            "fusion",
            "Combination rules",
            ["weighted", "all_mean", "escalation", "all", "context"],
        ),
    ]:
        figure(
            6,
            name,
            title,
            keys,
            {
                f: [avg(m, f, model=k) for k in keys]
                for f in ["f1", "precision", "recall"]
            },
            "Score",
            "Mean across three independent populations at validation-selected cuts.",
        )
    figure(
        6,
        "comparison",
        "Held-out F1",
        SEEDS,
        {k: [avg(m, "f1", model=k, seed=s) for s in SEEDS] for k in main},
        "F1",
        "Each population supplies its own training and validation history.",
    )
    kinds = distinct(t, "kind")
    figure(
        6,
        "types",
        "Detection by intervention",
        kinds,
        {k: [avg(t, "recall", model=k, kind=v) for v in kinds] for k in main},
        "Recall",
        "Positive rows of each type. General alerts have no predicted class.",
    )
    figure(
        6,
        "workload",
        "Fixed capacity",
        caps,
        {k: [avg(b, "recall", model=k, budget=v) for v in caps] for k in main},
        "Recall",
        "Retrospective alerts per 1,000 transactions with fractional ties.",
        "line",
    )
    figure(
        6,
        "ablation",
        "Effect of removing each signal",
        NAMES,
        {
            "delta": [
                avg(m, "f1", model="omit_" + k) - avg(m, "f1", model="context")
                for k in NAMES
            ]
        },
        "Change in F1",
        "Negative values indicate lower F1 after removal and threshold recalibration.",
    )
    timing = [verify(6, s)["seconds"] for s in SEEDS]
    keys = ["shared", "r5_extra", "calibration", "fusion"]
    figure(
        6,
        "cost",
        "Wall time by stage",
        keys,
        {"seconds": [avg(timing, k) for k in keys]},
        "Seconds",
        "Shared work includes R4 references and R5 day-close features. Stages exclude CSV reporting.",
    )


def seven():
    m = load(7, "forecast_metrics")
    path = root(7) / "summary.md"
    path.write_text("")
    models = distinct(m, "model")
    fields = ["income", "expense", "net", "recurring", "saving"]
    cols = ["mae", "rmse", "bias", "smape", "wape", "skill", "coverage", "width"]
    table(
        path,
        "Mean forecast metrics in paise and fractions",
        ["field", "model", *cols],
        [
            [field, k, *[avg(m, v, field=field, model=k, profile="all") for v in cols]]
            for field in fields
            for k in models
        ],
    )
    table(
        path,
        "Expenditure MAE in INR",
        ["profile", *models],
        [
            [
                p,
                *[
                    avg(m, "mae", field="expense", model=k, profile=p) / 100
                    for k in models
                ],
            ]
            for p in P
        ],
    )
    table(
        path,
        "Expenditure by lead",
        ["lead", "model", *cols],
        [
            [
                h,
                k,
                *[
                    avg(m, v, field="expense", model=k, profile="all", lead=h)
                    for v in cols
                ],
            ]
            for h in [1, 3, 6]
            for k in models
        ],
    )
    sc = load(7, "scenario_results")
    keys = distinct(sc, "scenario")
    table(
        path,
        "Controlled changes",
        ["scenario", "rows", "delta", "expected direction", "opposite"],
        [
            [
                k,
                len(vals(sc, "delta", scenario=k)),
                *[avg(sc, v, scenario=k) for v in ["delta", "directional", "opposite"]],
            ]
            for k in keys
        ],
    )

    def series(file, k, model=None):
        out = [
            r
            for s in SEEDS
            for r in rows(dest(7, s) / (file + ".csv"))
            if r["field"] == "expense"
            and r["lead"] == "1"
            and (not model or r["model"] == model)
        ]
        return [avg(out, k, target=t) / 100 for t in range(20, 24)]

    figure(
        7,
        "trajectory",
        "Monthly outflow",
        ["Sep", "Oct", "Nov", "Dec"],
        {
            "actual": series("forecast_actuals", "actual"),
            "profile": series("forecast_predictions", "forecast", "profile"),
            "naive": series("forecast_predictions", "forecast", "naive"),
        },
        "Mean INR",
        "One-month forecasts of the population mean, September to December 2026.",
        "line",
    )
    figure(
        7,
        "error",
        "Outflow forecast error",
        models,
        {
            str(h) + " month": [
                avg(m, "mae", field="expense", profile="all", model=k, lead=h) / 100
                for k in models
            ]
            for h in [1, 3, 6]
        },
        "MAE in INR",
        "Mean of three seed-level errors for each lead.",
    )
    figure(
        7,
        "profiles",
        "Profile errors",
        P,
        {
            k: [avg(m, "mae", field="expense", profile=p, model=k) / 100 for p in P]
            for k in ["naive", "pooled", "profile"]
        },
        "MAE in INR",
        "Outflow MAE averaged over all three leads and seeds.",
    )
    figure(
        7,
        "coverage",
        "Interval coverage",
        [1, 3, 6],
        {
            p: [
                avg(m, "coverage", field="expense", profile=p, model="profile", lead=h)
                for h in [1, 3, 6]
            ]
            for p in P
        },
        "Observed fraction",
        "Lead in months. Nominal coverage is 0.90 for profile regression outflows.",
        "line",
    )
    scores = load(7, "financial_health_scores")
    bins = np.arange(0, 101, 10)
    figure(
        7,
        "distribution",
        "Health score distribution",
        [f"{i}–{i + 10}" for i in bins[:-1]],
        {"frequency": np.histogram(vals(scores, "score"), bins)[0]},
        "User-months",
        "Six-month trailing assessments. No credit interpretation.",
    )
    parts = load(7, "health_score_components")
    keys2 = distinct(parts, "indicator")
    figure(
        7,
        "components",
        "Average contribution",
        keys2,
        {
            "points": [
                sum(vals(parts, "contribution", indicator=k)) / len(scores)
                for k in keys2
            ]
        },
        "Score points",
        "Unavailable components contribute zero after reweighting available dimensions.",
    )
    figure(
        7,
        "scenarios",
        "Controlled stress tests",
        keys,
        {"points": [avg(sc, "delta", scenario=k) for k in keys]},
        "Mean score change",
        "Eligible user-months only. Positive changes increase the diagnostic score.",
    )


def eight():
    path = root(8) / "summary.md"
    path.write_text("")
    qa = load(8, "coach_benchmark")
    a = load(8, "recommendation_records")
    rec = load(8, "recommendation_evaluation")
    w = load(8, "what_if_results")
    for mode in ["local", "schema"]:
        local = root(8) / mode
        data = (
            list(rows(local / "responses.csv"))
            if (local / "responses.csv").exists()
            else []
        )
        if data:
            contexts = {
                (r["seed"], r["user"]): json.loads(r["context"])
                for r in load(8, "contexts")
            }
            errors = []
            for r in data:
                ref = answers(contexts[int(r["seed"]), r["user"]])
                try:
                    raw = json.loads(r["response"])
                except ValueError:
                    raw = {}
                for k in KEYS:
                    v = raw.get(k) if isinstance(raw, dict) else None
                    err = (
                        abs(v - ref[k])
                        if type(v) is int and ref[k] is not None
                        else None
                    )
                    errors.append(
                        dict(
                            seed=r["seed"],
                            user=r["user"],
                            profile=r["profile"],
                            field=k,
                            correct=r[k],
                            absolute=err,
                            relative=err / abs(ref[k])
                            if err is not None and ref[k]
                            else None,
                            missing=int(type(v) is not int),
                            undefined=int(ref[k] is None),
                        )
                    )
            write(local / "errors.csv", errors)
            table(
                path,
                mode + " Ollama integer fields",
                ["field", "correct", "unusable", "mean absolute when parsed"],
                [
                    [
                        k,
                        int(sum(vals(errors, "correct", field=k))),
                        int(sum(vals(errors, "missing", field=k))),
                        mean(vals(errors, "absolute", field=k))
                        if vals(errors, "absolute", field=k)
                        else "NA",
                    ]
                    for k in KEYS
                ],
            )
            figure(
                8,
                mode + "_accuracy",
                "Exact field accuracy",
                KEYS,
                {
                    "deterministic": [
                        1
                        - mean(
                            [
                                1
                                - avg(
                                    qa,
                                    "correct",
                                    question=k,
                                    seed=int(r["seed"]),
                                    user=r["user"],
                                )
                                for r in data
                            ]
                        )
                        for k in KEYS
                    ],
                    mode + " Ollama": [avg(data, k) for k in KEYS],
                },
                "Fraction exact",
                "Matched synthetic prompts. Ollama is an arithmetic stress test only.",
            )
            figure(
                8,
                mode + "_errors",
                mode + " model error analysis",
                KEYS,
                {
                    "unusable": [sum(vals(errors, "missing", field=k)) for k in KEYS],
                    "rejected integer": [
                        len(data)
                        - sum(vals(errors, "missing", field=k))
                        - sum(vals(errors, "correct", field=k))
                        for k in KEYS
                    ],
                },
                "Fields",
                "An integer for an undefined rate is rejected. Unparseable fields are unusable.",
            )
    pressure = [r for r in rec if r["pressure"] == "1"]
    table(
        path,
        "Pressure rule coverage",
        ["profile", "eligible", "personalised", "generic"],
        [
            [
                p,
                len(vals(pressure, "pressure", profile=p)),
                avg(pressure, "personal_hit", profile=p),
                avg(pressure, "generic_hit", profile=p),
            ]
            for p in P
        ],
    )
    figure(
        8,
        "recommendations",
        "Pressure rule coverage",
        P,
        {
            k: [avg(pressure, k, profile=p) for p in P]
            for k in ["personal_hit", "generic_hit"]
        },
        "Fraction",
        "Conditional on overrun or projected gap. Rule agreement is a proxy.",
    )
    count = Counter(r["topic"] for r in a if r["rank"] == "1")
    figure(
        8,
        "priority",
        "Top-ranked actions",
        list(count),
        {"users": list(count.values())},
        "Users",
        "One highest-priority decision per September context.",
    )
    keys = distinct(w, "scenario")
    figure(
        8,
        "simulation",
        "Example cash-flow changes",
        keys,
        {"INR": [avg(w, "delta", scenario=k) / 100 for k in keys]},
        "Mean INR",
        "Hypothetical one-month changes among eligible histories only.",
    )
    table(
        path,
        "What-if scenarios",
        ["scenario", "records", "mean delta paise", "covered", "health delta"],
        [
            [
                k,
                len(vals(w, "delta", scenario=k)),
                *[avg(w, v, scenario=k) for v in ["delta", "covered", "health_delta"]],
            ]
            for k in keys
        ],
    )


if __name__ == "__main__":
    six()
    seven()
    eight()
