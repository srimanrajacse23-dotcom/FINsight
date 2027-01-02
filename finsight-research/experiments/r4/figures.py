"""Plot and tabulate a completed run after checking the exported scores and IDs."""

import argparse
import csv
import json
import numpy as np
import matplotlib

matplotlib.use("Agg")
from matplotlib import pyplot as plt
from sklearn.metrics import precision_recall_curve, roc_curve
import yaml
from generator.dataset import checksum
from generator.validation import check
from .data_loader import ROOT, load

NAMES = dict(
    zscore="Z-score",
    iqr="IQR",
    mad="MAD",
    isolation="Isolation Forest",
    lof="LOF",
    svm="One-class SVM",
    hybrid="Hybrid",
)
COLORS = ["#0072B2", "#E69F00", "#009E73", "#CC79A7", "#56B4E9", "#D55E00", "#192237"]


def rows(path):
    with path.open() as f:
        return list(csv.DictReader(f))


def verify(folder, truth):
    manifest = json.loads((folder / "experiment_manifest.json").read_text())
    for file, digest in manifest["hashes"].items():
        check(checksum(folder / file) == digest, file)
    cut = manifest["metrics"]["threshold"]
    with (
        (folder / "anomaly_scores.csv").open() as a,
        (folder / "predictions.csv").open() as b,
    ):
        scores = np.empty(len(truth))
        s, p = csv.reader(a), csv.reader(b)
        next(s)
        next(p)
        for i, ((key, v), (other, h), ident) in enumerate(
            zip(s, p, truth["id"], strict=True)
        ):
            scores[i] = float(v)
            check(
                key == other == ident.decode() and int(h) == int(scores[i] >= cut),
                "prediction mismatch",
            )
    return scores


def draw(root):
    cfg = yaml.safe_load((root / "config.yaml").read_text())
    rates = cfg["rates"]
    methods = cfg["algorithms"]
    labels = [NAMES[m] for m in methods]
    titles = [f"{r / 100:g}% target" for r in rates]
    dest = root / "figures"
    dest.mkdir(exist_ok=True)
    plt.rcParams.update(
        {
            "font.size": 10,
            "axes.spines.top": False,
            "axes.spines.right": False,
            "axes.titleweight": "bold",
        }
    )

    def panels(title, n=None, h=4.6):
        num = n or len(rates)
        fig, ax = plt.subplots(
            1, num, figsize=(5 * num, h), squeeze=False, layout="constrained"
        )
        fig.suptitle(title, fontsize=15, fontweight="bold")
        return fig, ax[0]

    def finish(fig, name, legend=False):
        if legend:
            fig.legend(
                *fig.axes[0].get_legend_handles_labels(),
                loc="outside lower center",
                ncol=4,
                frameon=False,
            )
        for ext in ("png", "pdf"):
            fig.savefig(dest / f"{name}.{ext}", dpi=300)
        plt.close(fig)

    pr, pa = panels("Precision–recall • held-out transactions")
    roc, ra = panels("ROC • held-out transactions")
    cm, axes = plt.subplots(
        len(methods),
        len(rates),
        figsize=(5 * len(rates), 2 * len(methods)),
        layout="constrained",
        squeeze=False,
    )
    cm.suptitle(
        "Confusion matrices • counts shaded by row fraction • predicted class on x, truth on y"
    )
    data = []
    tables = []

    def table(title, records, fields):
        keys = fields.split()
        tables.extend(
            [
                "",
                "### " + title,
                "",
                "|" + "|".join(keys) + "|",
                "|" + "---|" * len(keys),
            ]
        )
        for rec in records:

            def fmt(v):
                if isinstance(v, str) and (
                    "." not in v or not v[0].isnumeric() and v[0] != "-"
                ):
                    return v
                return f"{float(v):.5f}"

            tables.append("|" + "|".join(fmt(rec[k]) for k in keys) + "|")

    for j, r in enumerate(rates):
        path = root / f"bp_{r}"
        truth = load(path.name, "testing", True)
        y = truth["kind"] > 0
        stats = json.loads((path / "statistical_comparison.json").read_text())
        records = rows(path / "comparison.csv")
        data.append(records)
        for i, row in enumerate(records):
            m = row["method"]
            check(m == methods[i], "method order")
            folder = path / m
            scores = verify(folder, truth)
            for k in ["profile", "anomaly_type", "computational"]:
                row[k] = rows(folder / f"{k}_metrics.csv")
            row["low"], row["high"] = stats["f1_intervals"][m]
            p, rec, _ = precision_recall_curve(y, scores, drop_intermediate=True)
            f, t, _ = roc_curve(y, scores)
            for ax, x, z in [(pa[j], rec, p), (ra[j], f, t)]:
                ax.plot(
                    x,
                    z,
                    label=NAMES[m],
                    color=COLORS[i],
                    lw=1.4,
                    ls=["-", "--", "-.", ":"][i % 4],
                )
            ax = axes[i, j]
            v = np.array([int(row[k]) for k in ("tn", "fp", "fn", "tp")]).reshape(2, 2)
            norm = v / v.sum(1, keepdims=True)
            ax.imshow(norm, vmin=0, vmax=1, cmap="Blues", aspect="auto")
            ax.set(xticks=[0, 1], yticks=[0, 1], title=f"{NAMES[m]} · {titles[j]}")
            for (a, b), count in np.ndenumerate(v):
                ax.text(
                    b,
                    a,
                    f"{count:,}",
                    ha="center",
                    va="center",
                    color="white" if norm[a, b] > 0.55 else "black",
                )
        pa[j].axhline(y.mean(), color="gray", ls=":")
        ra[j].plot([0, 1], [0, 1], color="gray", ls=":")
        for ax, xlabel, ylabel in [
            (pa[j], "Recall", "Precision"),
            (ra[j], "False positive rate", "Recall"),
        ]:
            ax.set(
                title=titles[j], xlabel=xlabel, ylabel=ylabel, xlim=(0, 1), ylim=(0, 1)
            )
        tables.extend(["", f"## {titles[j]}"])
        table(
            "Operating point and marginal F1 interval",
            records,
            "method threshold precision recall f1 low high f2 mcc pr_auc average_precision roc_auc",
        )
        table(
            "Alert burden and intervention coverage",
            records,
            "method alerts tp fp tn fn fpr group_count group_detected group_recall macro_profile_f1",
        )
        for key, fields in [
            (
                "profile",
                "profile n positive prevalence precision recall f1 pr_auc mcc fpr",
            ),
            (
                "anomaly_type",
                "kind positive detected missed recall groups groups_detected group_recall",
            ),
            (
                "computational",
                "train_negative train_positive inclusive_fit_seconds inclusive_test_inference_seconds inclusive_total_seconds process_peak_mib",
            ),
        ]:
            table(
                key.replace("_", " ").title(),
                [dict(method=row["method"], **v) for row in records for v in row[key]],
                "method " + fields,
            )
    finish(pr, "precision_recall", True)
    finish(roc, "roc", True)
    finish(cm, "confusion")
    for key, metric, title in [
        ("profile", "f1", "Profile F1"),
        ("anomaly_type", "recall", "Recall by anomaly type"),
    ]:
        fig, axs = panels(title, h=5)
        arrays = [
            np.array([[float(v[metric]) for v in row[key]] for row in block])
            for block in data
        ]
        top = max(0.001, max(x.max() for x in arrays))
        for ax, x, heading, block in zip(axs, arrays, titles, data):
            ticks = [
                v.get("profile", v.get("kind")).replace("_", " ") for v in block[0][key]
            ]
            ax.imshow(x, cmap="GnBu", vmin=0, vmax=top, aspect="auto")
            ax.set(
                title=heading,
                yticks=range(len(labels)),
                yticklabels=labels,
                xticks=range(len(ticks)),
            )
            ax.set_xticklabels(ticks, rotation=36, ha="right")
            for (a, b), val in np.ndenumerate(x):
                ax.text(
                    b,
                    a,
                    f"{val:.3f}",
                    ha="center",
                    va="center",
                    fontsize=8,
                    color="white" if val > 0.65 * top else "black",
                )
        finish(fig, key)
    for name, fields in [
        ("performance", ["f1", "pr_auc", "mcc"]),
        (
            "compute",
            [
                "inclusive_fit_seconds",
                "inclusive_test_inference_seconds",
                "inclusive_total_seconds",
            ],
        ),
    ]:
        fig, axs = panels(
            "Detection performance"
            if name == "performance"
            else "Wall time in seconds • inclusive of dependencies • log scale",
            3,
            5,
        )
        for ax, k in zip(axs, fields):
            for j, block in enumerate(data):
                vals = [
                    float((v if name == "performance" else v["computational"][0])[k])
                    for v in block
                ]
                ax.barh(
                    np.arange(len(labels))
                    + 0.8 * (j - (len(data) - 1) / 2) / len(data),
                    vals,
                    0.8 / len(data),
                    label=titles[j],
                    color=COLORS[j],
                )
            ax.set(
                yticks=range(len(labels)),
                yticklabels=labels,
                title=k.replace("inclusive_", "").replace("_", " ").upper(),
            )
            if name == "compute":
                ax.set_xscale("log")
        finish(fig, name, True)
    fig, axs = panels("Sensitivity to target prevalence", 3)
    for ax, k in zip(axs, ["precision", "recall", "f1"]):
        for i, m in enumerate(labels):
            ax.plot(
                np.array(rates) / 100,
                [float(block[i][k]) for block in data],
                label=m,
                color=COLORS[i],
                marker="o",
            )
        ax.set(title=k.title(), xlabel="Target prevalence (%)")
    finish(fig, "prevalence", True)
    (root / "tables.md").write_text("\n".join(tables) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "root", type=type(ROOT), nargs="?", default=ROOT / "exports/r4_results/primary"
    )
    draw(parser.parse_args().root)
