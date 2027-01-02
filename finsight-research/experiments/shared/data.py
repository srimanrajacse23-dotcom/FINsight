"""Immutable input and output contracts for the integrated experiments."""

import csv
import json
import yaml
import numpy as np
from generator.dataset import generate_dataset, checksum
from generator.anomaly.pipeline import baseline, run
from generator.config import PROFILES
from generator.validation import check
from experiments.r5.datasets import settings, protected, ROOT


def cfg(n):
    c = yaml.safe_load((ROOT / f"config/r{n}.yaml").read_text())
    for k, p in [("output", f"r{n}_results"), ("datasets", "integrated")]:
        if k in c:
            check(
                (ROOT / c[k]).resolve().is_relative_to(ROOT / "exports" / p),
                "unsafe path",
            )
    if n == 6:
        check(
            len(set(c["seeds"])) == len(c["seeds"]) >= 3
            and tuple(c["profiles"]) == tuple(PROFILES)
            and c["per_profile"] > 0
            and c["rate"] in [50, 100, 200]
            and c["bins"] >= 2
            and c["prior"] > 0
            and all(0 < b < 1000 for b in c["budgets"]),
            "design",
        )
    return c


def snapshot():
    return {
        **protected(),
        **{
            str(p.relative_to(ROOT)): checksum(p)
            for k in ["r5_results", "r5_datasets"]
            for p in (ROOT / "exports" / k).rglob("*")
            if p.is_file()
        },
    }


def arm(seed):
    c = cfg(6)
    return ROOT / c["datasets"] / str(seed) / f"bp_{c['rate']}"


def dest(n, seed):
    return ROOT / cfg(n)["output"] / str(seed)


def write(path, rows):
    rows = iter(rows)
    first = next(rows)
    with path.open("w", newline="") as f:
        w = csv.DictWriter(f, list(first), lineterminator="\n")
        w.writeheader()
        w.writerow(first)
        w.writerows(rows)


def rows(path):
    with path.open() as f:
        yield from csv.DictReader(f)


def save(path, d):
    path.write_text(
        json.dumps(
            d, sort_keys=True, indent=2, allow_nan=False, default=lambda a: a.item()
        )
        + "\n"
    )


def finish(n, seed, **extra):
    d = dest(n, seed)
    save(
        d / f"r{n}_manifest.json",
        dict(
            config=cfg(n),
            study=cfg(6),
            seed=seed,
            input=checksum(arm(seed) / "manifest.json"),
            files={p.name: checksum(p) for p in d.iterdir() if p.is_file()},
            **extra,
        ),
    )


def verify(n, seed):
    d = dest(n, seed)
    m = json.loads((d / f"r{n}_manifest.json").read_text())
    check(
        m["seed"] == seed
        and m["study"] == cfg(6)
        and m["config"] == cfg(n)
        and m["input"] == checksum(arm(seed) / "manifest.json"),
        "contract",
    )
    for name, digest in m["files"].items():
        check(checksum(d / name) == digest, name)
    return m


def interval(values, c):
    a = np.asarray(values, float)
    rng = np.random.default_rng(c["seed"])
    z = rng.choice(a, (c["replicates"], len(a))).mean(axis=1)
    return np.quantile(z, [0.025, 0.975]).tolist()


def generate():
    c = cfg(6)
    root = ROOT / c["datasets"]
    root.mkdir(parents=True, exist_ok=False)
    save(root / "prior.json", snapshot())
    save(root / "design.json", c)
    for seed in c["seeds"]:
        path = root / str(seed)
        params, plan = settings(c, seed)
        generate_dataset(params, path)
        run(path, params, plan, c["rate"], baseline(path, params), path)
        print(seed, flush=True)


if __name__ == "__main__":
    generate()
