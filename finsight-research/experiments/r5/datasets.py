"""Fresh isolated R2/R3 studies. Run from the research directory."""

from pathlib import Path
from dataclasses import replace
import json
import yaml
from generator.config import load_config, PROFILES
from generator.dataset import generate_dataset, checksum
from generator.anomaly.pipeline import baseline, run, ROOT
from generator.anomaly.plan import load_plan


def config(path=ROOT / "config/r5.yaml"):
    c = yaml.safe_load(Path(path).read_text())
    for k in ("datasets", "results"):
        p = (ROOT / c[k]).resolve()
        if not p.is_relative_to((ROOT / "exports" / ("r5_" + k)).resolve()):
            raise ValueError(k)
    for k in ["seeds", "rates", "profiles", "budgets", "methods"]:
        if not c[k] or len(set(c[k])) != len(c[k]):
            raise ValueError(k)
    h = c["history"]
    if (
        not set(c["profiles"]) <= set(PROFILES)
        or not set(c["rates"]) <= {50, 100, 200}
        or not set(c["methods"]) <= {"profile", "global", "user", "hierarchical"}
        or not 0 < min(c["budgets"]) <= max(c["budgets"]) < 1000
        or not 2 <= h["minimum"] <= h["window"]
        or not 1 <= h["weekly"] < h["monthly"] <= h["days"]
        or c["replicates"] < 100
        or c["per_profile"] < 1
        or not 0 <= min(c["weights"]) <= max(c["weights"]) <= 1
        or c["threads"] < 1
        or c["shrinkage"] <= 0
        or h["floor"] <= 0
    ):
        raise ValueError("invalid study")
    d = c["duplicate"]
    fields = d["fields"]
    if (
        len(fields) != len(set(fields))
        or not set(fields) <= {"amount", "category", "party", "method", "recurring"}
        or len(fields) != len(d["weights"])
        or not fields
        or min(d["weights"]) < 0
        or sum(d["weights"]) <= 0
        or not 0 <= d["recurring_factor"] <= 1
        or c["min_positives"] < 1
        or c["temporal"]["min_cycles"] < 3
        or h["fallback"] not in (["profile", "global"], ["global"])
        or len(c["seeds"]) < 2
    ):
        raise ValueError("invalid calibration or matching")
    return c


def settings(c, seed):
    n = c["per_profile"]
    cfg = replace(
        load_config(ROOT / "config/default_config.yaml"),
        random_seed=seed,
        profiles=dict.fromkeys(PROFILES, n),
        users=n * len(PROFILES),
        minimum_transactions=0,
    )
    return cfg, dict(load_plan(ROOT / "config/r3.yaml"), seed=seed)


def protected():
    from experiments.r4.data_loader import inputs

    return dict(
        inputs(),
        **{
            str(p.relative_to(ROOT)): checksum(p)
            for p in (ROOT / "exports/r4_results").rglob("*")
            if p.is_file()
        },
    )


def generate(c):
    root = ROOT / c["datasets"]
    root.mkdir(parents=True, exist_ok=False)
    (root / "protected.json").write_text(json.dumps(protected()))
    (root / "study.yaml").write_text(yaml.safe_dump(c))
    for seed in c["seeds"]:
        dest = root / str(seed)
        cfg, plan = settings(c, seed)
        generate_dataset(cfg, dest)
        ref = baseline(dest, cfg)
        print(seed, ref["transactions"], flush=True)
        for rate in c["rates"]:
            run(dest, cfg, plan, rate, ref, dest)
            print(seed, rate, flush=True)


if __name__ == "__main__":
    generate(config())
