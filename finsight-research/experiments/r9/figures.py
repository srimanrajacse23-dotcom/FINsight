"""Column-width vector artwork and traceable local-model evaluation."""

import json
import matplotlib

matplotlib.use("Agg")
from matplotlib import pyplot as plt
from matplotlib.patches import FancyBboxPatch
import numpy as np
from experiments.shared.data import ROOT, rows, write, save
from .statistics import DOC, group, avg
from .data import OUT, C

FIG = ROOT / "paper/figures"
plt.rcParams.update(
    {
        "font.size": 8,
        "pdf.fonttype": 42,
        "axes.spines.top": False,
        "axes.spines.right": False,
    }
)
colors = ["#6C7691", "#B45B13", "#006B59", "#522674"]


def export(f, name):
    f.savefig(FIG / (name + ".pdf"), metadata={"CreationDate": None})
    plt.close(f)


def art():
    f, a = plt.subplots(figsize=(3.48, 1.86))
    f.subplots_adjust(0, 0, 1, 1)
    a.set_xlim(0, 1)
    a.set_ylim(0, 1)
    a.axis("off")

    def box(x, y, w, text):
        a.add_patch(
            FancyBboxPatch(
                (x, y),
                w,
                0.215,
                boxstyle="round,pad=.006",
                facecolor="#e9f3ef",
                edgecolor=colors[2],
                linewidth=0.8,
            )
        )
        a.text(x + w / 2, y + 0.107, text, ha="center", va="center", fontsize=7.5)

    box(
        0.02,
        0.755,
        0.96,
        "Five populations  /  four profiles  /  24 months\nBase ledger + six intervention types",
    )
    box(0.02, 0.39, 0.46, "Completed days\nSeven specialists + cuts")
    box(0.52, 0.39, 0.46, "Monthly history\nRidge + health indicators")
    box(
        0.02,
        0.025,
        0.96,
        "Evidence contract: date, signal, amount, range\nRules and arithmetic  →  checked explanation",
    )
    for x in [0.25, 0.75]:
        for y in [0.75, 0.385]:
            a.annotate(
                "", (x, y - 0.14), (x, y), arrowprops=dict(arrowstyle="->", lw=0.9)
            )
    export(f, "architecture")
    t = list(rows(DOC / "types.csv"))
    f, a = plt.subplots(figsize=(3.48, 2.05), layout="constrained")
    labels = ["Amount", "Frequency", "Duplicate", "Category", "Merchant", "Recurring"]
    for i, k in enumerate(["r4", "r5", "r6", "r9"]):
        v = [
            avg([r for r in t if r["kind"] == typ and r["model"] == k], "recall")
            for typ in [
                "amount",
                "frequency",
                "duplicate",
                "unusual_category",
                "merchant_activity",
                "recurring",
            ]
        ]
        a.barh(
            np.arange(6) + 0.19 * (i - 1.5),
            v,
            height=0.18,
            label=k.upper(),
            color=colors[i],
        )
    a.set(yticks=range(6), yticklabels=labels, xlim=(0, 1), xlabel="Mean recall")
    a.invert_yaxis()
    a.legend(
        ncol=4,
        frameon=False,
        fontsize=7,
        loc="lower left",
        bbox_to_anchor=(-0.27, 0.99),
    )
    export(f, "recall")
    f, a = plt.subplots(figsize=(3.48, 2.18), layout="constrained")
    t = list(rows(DOC / "forecast.csv"))
    for i, k in enumerate(["sqrt", "pooled", "rolling", "relative"]):
        rs = [r for r in t if r["field"] == "expense" and r["method"] == k]
        a.plot(
            [float(r["width"]) / 1e5 for r in rs],
            [float(r["coverage"]) * 100 for r in rs],
            marker=["o", "s", "^", "D"][i],
            color=colors[i],
            ms=4,
            label=k,
        )
    a.axhline(90, color="gray", ls=":", lw=1)
    a.set(xlabel="Mean width (thousand INR)", ylabel="Coverage (%)")
    a.legend(ncol=2, frameon=False, fontsize=7, loc="lower right")
    export(f, "coverage")


def local():
    d = OUT / "ollama"
    raw = list(rows(d / "responses.csv"))
    keys = (
        "numeric direction temporal extra_number complete reason_proxy seconds".split()
    )
    write(
        DOC / "language.csv",
        (
            dict(model=m, mode=k, n=len(rs), **{v: avg(rs, v) for v in keys})
            for (m, k), rs in group(raw, "model", "mode").items()
        ),
    )
    write(
        DOC / "prompts.csv", [dict(r, response=json.dumps(r["response"])) for r in raw]
    )
    save(DOC / "models.json", json.loads((d / "status.json").read_text()))
    times = [
        json.loads(f.read_text()) for f in (OUT / "detection").glob("*/*/time.json")
    ]
    finance = [json.loads(f.read_text()) for f in (OUT / "finance").glob("*/time.json")]
    g = json.loads((ROOT / "exports/r9_datasets/times.json").read_text())
    save(
        DOC / "timings.json",
        dict(
            detector_mean={k: avg(times, k) for k in times[0]},
            peak=max(t["peak"] for t in times),
            financial_mean={k: avg(finance, k) for k in finance[0]},
            generation=sum(g.values()),
            core_sum=sum(g.values())
            + sum(r["total"] for r in times)
            + sum(sum(r.values()) for r in finance)
            + sum(float(r["seconds"]) for r in raw),
            seeds=C["seeds"],
        ),
    )


if __name__ == "__main__":
    art()
    local()
