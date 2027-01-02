"""Fresh audited datasets, with a read-only inventory of prior studies."""

import json
import platform
import sys
import importlib.metadata as md
from time import perf_counter
import yaml
from generator.dataset import checksum, generate_dataset
from generator.anomaly.pipeline import run, baseline
from generator.validation import check
from experiments.r5.datasets import settings
from experiments.shared.data import ROOT, save

C = yaml.safe_load((ROOT / "config/r9.yaml").read_text())
DATA = ROOT / "exports/r9_datasets"
OUT = ROOT / "exports/r9_results"


def inputs():
    return {
        str(f.relative_to(ROOT)): checksum(f)
        for f in sorted((ROOT / "exports").rglob("*"))
        if f.is_file() and not f.is_relative_to(DATA) and not f.is_relative_to(OUT)
    }


def verify():
    check(
        inputs() == json.loads((DATA / "prior.json").read_text()), "prior files changed"
    )
    for f, d in json.loads((DATA / "digests.json").read_text()).items():
        check(checksum(DATA / f) == d, f)


def generate():
    DATA.mkdir(exist_ok=False)
    OUT.mkdir(exist_ok=False)
    save(DATA / "prior.json", inputs())
    save(
        DATA / "environment.json",
        dict(
            config=C,
            python=sys.version,
            os=platform.platform(),
            machine=platform.machine(),
            packages={
                n: md.version(n)
                for n in (
                    "scikit-learn",
                    "numpy",
                    "matplotlib",
                    "scipy",
                    "pyyaml",
                    "threadpoolctl",
                    "pytest",
                    "ruff",
                )
            },
        ),
    )
    times = {}
    for s in C["seeds"]:
        start = perf_counter()
        d = DATA / str(s)
        cfg, plan = settings(C, s)
        generate_dataset(cfg, d)
        ref = baseline(d, cfg)
        for r in C["rates"]:
            run(d, cfg, plan, r, ref, d)
        times[s] = perf_counter() - start
        print(s, times[s], flush=True)
    save(DATA / "times.json", times)
    save(
        DATA / "digests.json",
        {
            str(f.relative_to(DATA)): checksum(f)
            for s in C["seeds"]
            for f in sorted((DATA / str(s)).rglob("*"))
            if f.is_file()
        },
    )
    verify()


if __name__ == "__main__":
    generate()
