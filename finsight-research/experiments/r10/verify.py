"""Compare archived inputs and repeat all folds for one seed in isolation."""

from tempfile import TemporaryDirectory
from pathlib import Path
from unittest.mock import patch
from generator.dataset import checksum, generate_dataset
from generator.anomaly.pipeline import baseline, run
from experiments.r5.datasets import settings
from experiments.shared.data import rows
from .audit import D, E, inventory
from . import detect
from .data import C


def verify():
    before = {r["path"]: r["sha256"] for r in rows(E / "history.csv")}
    assert before and before == {r["path"]: r["sha256"] for r in inventory()}
    print(len(before), "prior files unchanged", flush=True)
    for r in rows(D / "baseline.csv"):
        assert checksum(Path(r["path"])) == r["sha256"]
    n = 0
    for r in rows(D / "hashes.csv"):
        for k, v in r.items():
            if "." in k:
                assert checksum(E / r["seed"] / ("bp_" + r["rate"]) / k) == v
                n += 1
    assert n == 240
    print(n, "new digests checked", flush=True)
    seed = C["seeds"][0]
    with TemporaryDirectory(dir=E) as tmp:
        root = Path(tmp)
        d = root / str(seed)
        cfg, plan = settings(C, seed)
        plan["tolerance_bp"] = C["tolerance_bp"]
        generate_dataset(cfg, d)
        ref = baseline(d, cfg)
        for rate in C["rates"]:
            run(d, cfg, plan, rate, ref, d)
            with patch.object(detect, "E", root):
                detect.run(seed, rate)
            for k, ext in [
                ("metrics", "csv"),
                ("profiles", "csv"),
                ("types", "csv"),
                ("users", "csv"),
                ("cuts", "json"),
            ]:
                name = f"{k}{seed}_{rate}.{ext}"
                assert checksum(root / name) == checksum(E / name), name
        for f in d.rglob("*.csv"):
            assert checksum(f) == checksum(E / f.relative_to(root))
    print("First seed regenerated and predictions reproduced")


if __name__ == "__main__":
    verify()
