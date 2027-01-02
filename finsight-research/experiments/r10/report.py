"""Rebuild compact exhibits, configuration inventory and hardware record."""

import json
import sys
import platform
import shutil
import subprocess
import importlib.metadata
from pathlib import Path
import yaml
import matplotlib

matplotlib.use("Agg")
from matplotlib import pyplot as plt
import numpy as np
from experiments.shared.data import rows, write, save
from .audit import E, D
from .stats import avg


def flatten(x, prefix=""):
    if isinstance(x, dict):
        for k, v in x.items():
            yield from flatten(v, (prefix + "." + str(k)).strip("."))
    else:
        yield prefix, json.dumps(x)


def params():
    for p in sorted(Path("config").glob("*.yaml")):
        for k, v in flatten(yaml.safe_load(p.read_text())):
            yield dict(source=p, parameter=k, value=v)
    for p in sorted(Path("experiments").glob("r[4-9]/*.py")):
        for i, line in enumerate(p.read_text().splitlines(), 1):
            if any(
                t in line
                for t in (
                    "np.array([1, 1, 3",
                    "), 1.4826",
                    "1.4826 *",
                    "np.ones(7)",
                    'temperature"',
                    "0.05 * b",
                    "0.1 * total",
                    "0.9 * (n",
                    "2048",
                    'prior"] *',
                    "10000)",
                    "* 7 / 30",
                    "23 / 30",
                    "0.5",
                    "[2, 1, 1",
                    "> 0.0",
                )
            ):
                yield dict(source=p, parameter=f"line {i}", value=line.strip())


def art():
    plt.rcParams.update(
        {
            "font.size": 8,
            "pdf.fonttype": 42,
            "axes.spines.right": False,
            "axes.spines.top": False,
        }
    )
    rs = list(rows(D / "intervals.csv"))
    fig, ax = plt.subplots(figsize=(3.48, 2.28), layout="constrained")
    for i, (k, name, c) in enumerate(
        zip(
            ["r4", "r5", "r6", "mean", "r9"],
            ["R4", "R5", "R6", "Mean", "R9"],
            ["#585568", "#b74d18", "#005d4b", "#1d65ad", "#9a3879"],
        )
    ):
        a = [r for r in rs if r["model"] == k]
        v = np.array([[float(r[f]) for r in a] for f in ["pop_lo", "f1", "pop_hi"]])
        ax.errorbar(
            np.arange(3) + 0.14 * (i - 2),
            v[1],
            yerr=[v[1] - v[0], v[2] - v[1]],
            fmt="o",
            markersize=3,
            capsize=2,
            color=c,
            label=name,
        )
    ax.set(
        xticks=[0, 1, 2],
        xticklabels=["0.5%", "1%", "2%"],
        ylabel="Mean population F1",
        xlabel="Nominal injection rate",
        ylim=(0, 0.68),
    )
    ax.legend(
        ncols=5,
        loc="lower center",
        bbox_to_anchor=(0.5, 1),
        borderaxespad=0,
        frameon=False,
        columnspacing=0.6,
        handlelength=0.8,
    )
    fig.savefig(D.parent / "figures/detection.pdf")
    plt.close(fig)
    fig, ax = plt.subplots(figsize=(3.48, 1.96), layout="constrained")
    for k, label, c, marker in [
        ("profile", "Ridge", "#b74d18", "o"),
        ("seasonal", "Seasonal", "#005d4b", "s"),
        ("naive", "Last value", "#1d65ad", "^"),
    ]:
        a = [r for r in rows(D / "power.csv") if r["model"] == k]
        ax.plot(
            [1, 3, 6],
            [float(r["mae"]) / 1000 for r in a],
            color=c,
            marker=marker,
            markersize=4,
            label=label,
        )
    ax.set(xticks=[1, 3, 6], ylabel="MAE (MWh)", xlabel="Lead (months)", ylim=(0, 60))
    ax.legend(
        frameon=False,
        ncols=3,
        loc="lower center",
        bbox_to_anchor=(0.5, 1),
        borderaxespad=0,
    )
    fig.savefig(D.parent / "figures/power.pdf")
    plt.close(fig)


def report():
    write(Path("documentation/R10_implementation_parameters.csv"), params())
    t = list(rows(D / "timing.csv"))
    f = list(rows(D / "financial_times.csv"))

    def sysctl(name):
        return (
            subprocess.check_output(["sysctl", "-n", name], text=True).strip()
            if sys.platform == "darwin"
            else "see OS"
        )

    save(
        D / "environment.json",
        dict(
            cpu=sysctl("machdep.cpu.brand_string"),
            ram=sysctl("hw.memsize"),
            free_at_report=shutil.disk_usage(".").free,
            os=platform.platform(),
            python=sys.version,
            packages={
                k: importlib.metadata.version(k)
                for k in [
                    "numpy",
                    "scikit-learn",
                    "matplotlib",
                    "scipy",
                    "PyYAML",
                    "pytest",
                    "ruff",
                    "threadpoolctl",
                ]
            },
            generation=sum(
                float(r["generation_seconds_all_arms"])
                for r in rows(D / "hashes.csv")
                if r["rate"] == "100"
            ),
            peak_mib=max(float(r["peak_mib"]) for r in t),
            mean_arm={
                k: avg(t, k)
                for k in [
                    "load",
                    "fit",
                    "features",
                    "calibration",
                    "selection",
                    "inference",
                ]
            },
            mean_seed={
                k: avg([r for r in f if r["stage"] == k], "seconds")
                for k in ["health", "advice"]
            },
        ),
    )
    for k in ["1b", "4b"]:
        a = [json.loads(line) for line in (E / (k + ".jsonl")).read_text().splitlines()]
        write(
            D / (k + "_responses.csv"),
            (
                dict(
                    id=r["i"],
                    task=r["task"],
                    response=json.dumps(r["reply"]),
                    seconds=r["seconds"],
                    stop=r["stop"],
                )
                for r in a
            ),
        )
    art()


if __name__ == "__main__":
    report()
