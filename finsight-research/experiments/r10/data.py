import time
import yaml
from pathlib import Path
from generator.dataset import generate_dataset
from generator.anomaly.pipeline import baseline, run
from experiments.r5.datasets import settings
from experiments.shared.data import save
from .audit import E

C = yaml.safe_load(Path("config/r10.yaml").read_text())
if __name__ == "__main__":
    for s in C["seeds"]:
        d = E / str(s)
        assert not d.exists()
        start = time.perf_counter()
        cfg, plan = settings(C, s)
        plan["tolerance_bp"] = C["tolerance_bp"]
        generate_dataset(cfg, d)
        ref = baseline(d, cfg)
        for rate in C["rates"]:
            run(d, cfg, plan, rate, ref, d)
        save(d / "generation.json", dict(seconds=time.perf_counter() - start))
