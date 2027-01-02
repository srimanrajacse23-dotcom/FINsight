"""Replay a full independent seed and check every exported decision."""

import csv
import json
from tempfile import TemporaryDirectory
from pathlib import Path
from threadpoolctl import threadpool_limits
from generator.anomaly.pipeline import baseline, run
from generator.dataset import checksum, generate_dataset
from generator.validation import check
from .datasets import ROOT, config, settings, protected
from .runner import experiment


def replay(c):
    seed = c["seeds"][0]
    original = ROOT / c["datasets"] / str(seed)
    with TemporaryDirectory(dir=original.parent) as d:
        folder = Path(d)
        cfg, plan = settings(c, seed)
        generate_dataset(cfg, folder)
        ref = baseline(folder, cfg)
        for f in original.glob("*.csv"):
            check(checksum(f) == checksum(folder / f.name), f.name)
        for rate in c["rates"]:
            name = f"bp_{rate}"
            run(folder, cfg, plan, rate, ref, folder)
            for f in (original / name).glob("*.csv"):
                check(checksum(f) == checksum(folder / name / f.name), f.name)
            out = folder / "repeat" / name
            experiment(folder / name, out, c)
            for f in out.iterdir():
                if f.name not in (
                    "computational_metrics.csv",
                    "experiment_manifest.json",
                ):
                    check(
                        checksum(f)
                        == checksum(ROOT / c["results"] / str(seed) / name / f.name),
                        f.name,
                    )
            print(name, "matched", flush=True)


def verify(c):
    root = ROOT / c["results"]
    paths = list(root.glob("*/*/experiment_manifest.json"))
    check(
        len(paths) == (len(c["seeds"]) + int(len(c["seeds"]) > 1)) * len(c["rates"]),
        "missing experiments",
    )
    for path in paths:
        folder = path.parent
        record = json.loads(path.read_text())
        for file, digest in record["files"].items():
            check(checksum(folder / file) == digest, file)
        seed = str(c["seeds"][-1]) if record["transfer"] else folder.parent.name
        data = ROOT / c["datasets"] / seed / folder.name
        check(checksum(data / "manifest.json") == record["input_manifest"], "dataset")
        specs = json.loads((folder / "threshold_selection.json").read_text())
        with (
            (folder / "predictions.csv").open() as fp,
            (folder / "adaptive_anomaly_scores.csv").open() as fs,
            (folder / "component_contributions.csv").open() as fe,
            (data / "transactions.csv").open() as ft,
        ):
            from generator.config import PROFILES

            tx = (r for r in csv.DictReader(ft) if r["partition"] == "testing")
            count = 0
            for row, p, s, e in zip(
                tx,
                csv.DictReader(fp),
                csv.DictReader(fs),
                csv.DictReader(fe),
                strict=True,
            ):
                count += 1
                check(
                    row["transaction_id"]
                    == p.pop("transaction_id")
                    == s.pop("transaction_id")
                    == e.pop("transaction_id"),
                    "ID",
                )
                check(
                    abs(sum(map(float, e.values())) - float(s["complete"])) < 1e-10,
                    "contribution mismatch",
                )
                for k, v in p.items():
                    name = "complete" if k.startswith("cut_") else k
                    policy = (
                        k[4:]
                        if k.startswith("cut_")
                        else (
                            "global"
                            if k in ["r4", "no_profile_cut", "global_amount", "amount"]
                            else "profile"
                        )
                    )
                    cuts = specs[name]["cuts"]
                    key = (
                        str(PROFILES.index(row["profile"]))
                        if policy == "profile"
                        else str(int(row["user_id"][4:]))
                    )
                    boundary = cuts.get(policy, {}).get(key, cuts["global_cut"])
                    check(int(v) == int(float(s[k]) >= boundary), "prediction")
            check(count == record["counts"][2], "coverage")
        print(folder.relative_to(root), "verified", flush=True)
    check(
        protected()
        == json.loads((ROOT / c["datasets"] / "protected.json").read_text()),
        "prior hashes",
    )


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser()
    parser.add_argument("--replay", action="store_true")
    c = config()
    with threadpool_limits(c["threads"]):
        if parser.parse_args().replay:
            replay(c)
        else:
            verify(c)
