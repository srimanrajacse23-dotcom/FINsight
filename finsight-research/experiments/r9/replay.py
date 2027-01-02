"""Recompute all fitted procedures and one entire generator seed in scratch."""

from tempfile import TemporaryDirectory
from pathlib import Path
from generator.dataset import checksum, generate_dataset
from generator.anomaly.pipeline import run, baseline
from generator.validation import check
from experiments.r5.datasets import settings
from .data import OUT, DATA, C, verify
from . import detection, finance


def replay():
    verify()
    with TemporaryDirectory(dir=DATA) as tmp:
        d = Path(tmp)
        seed = C["seeds"][0]
        cfg, plan = settings(C, seed)
        generate_dataset(cfg, d)
        ref = baseline(d, cfg)
        for rate in C["rates"]:
            run(d, cfg, plan, rate, ref, d)
        for p in (DATA / str(seed)).rglob("*.csv"):
            check(checksum(p) == checksum(d / p.relative_to(DATA / str(seed))), p.name)
        print("generated CSVs identical", flush=True)
        for name, module in [("detection", detection), ("finance", finance)]:
            module.run(d / name)
            for p in (OUT / name).rglob("*"):
                if p.is_file() and p.name != "time.json":
                    check(checksum(p) == checksum(d / p.relative_to(OUT)), str(p))
            print(name, "identical", flush=True)
    verify()


if __name__ == "__main__":
    replay()
