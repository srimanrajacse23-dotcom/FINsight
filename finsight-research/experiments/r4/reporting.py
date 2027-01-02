"""Final holdout reporting and integrity checks. Never updates fitted detectors."""

import argparse
import csv
import json
from pathlib import Path
from itertools import chain
import numpy as np
import yaml
from generator.dataset import checksum
from generator.validation import check
from .data_loader import CACHE, ROOT, STUDY, verify_cache, load
from .evaluation import metrics, breakdown, compare
from .runner import save


def read(path: Path):
    return json.loads(path.read_text())


def table(path: Path, rows: list):
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def verify_scores(run: Path, replica: Path, methods: list):
    check(
        read(run / "frozen.json") == read(replica / "frozen.json"),
        "validation selection mismatch",
    )
    for method in methods:
        file = method + ".npy"
        check(checksum(run / file) == checksum(replica / file), file + " score replay")


def report(run: Path, name: str, c: dict, out: Path, replica: Path | None):
    stage = run / name
    if replica:
        verify_scores(stage, replica / name, c["algorithms"])
    selected = read(stage / "frozen.json")
    timing = read(stage / "timing.json")
    truth = load(name, "testing", True)
    y = truth["kind"] > 0
    held = {}
    preds = {}
    ids = np.char.decode(truth["id"], "ascii")
    out.mkdir(parents=True, exist_ok=False)
    for key in c["algorithms"]:
        scores = np.load(stage / (key + ".npy"))
        folder = out / key
        folder.mkdir()
        cuts = selected[key]["selected"]
        cut = cuts[c["objective"]]["threshold"]
        hit = scores >= cut
        preds[key] = hit
        profiles, types, groups = breakdown(truth, scores, cut)
        overall = metrics(y, scores, cut)
        overall.update(
            group_count=len(groups),
            group_detected=sum(g["detected"] > 0 for g in groups),
            group_missed=sum(g["detected"] == 0 for g in groups),
            group_recall=sum(g["detected"] > 0 for g in groups) / len(groups),
            macro_profile_f1=sum(p["f1"] for p in profiles) / len(profiles),
        )
        held[key] = overall
        table(folder / "evaluation_metrics.csv", [overall])
        table(
            folder / "confusion_matrices.csv",
            [{k: overall[k] for k in ("tn", "fp", "fn", "tp")}],
        )
        table(folder / "profile_metrics.csv", profiles)
        table(folder / "anomaly_type_metrics.csv", types)
        table(folder / "group_metrics.csv", groups)
        table(
            folder / "operating_points.csv",
            [
                dict(objective=obj, **metrics(y, scores, cuts[obj]["threshold"]))
                for obj in ("f1", "f2")
            ],
        )
        perf = timing[key]
        deps = ["mad", "isolation"] if key == "hybrid" else []
        for col in ("fit_seconds", "test_inference_seconds", "total_seconds"):
            perf["inclusive_" + col] = perf[col] + sum(timing[t][col] for t in deps)
        table(folder / "computational_metrics.csv", [perf])
        for file, header, values in [
            ("predictions", "prediction", hit.astype(int)),
            ("anomaly_scores", "score", scores),
        ]:
            with (folder / (file + ".csv")).open("w", newline="") as f:
                csv.writer(f, lineterminator="\n").writerows(
                    chain([("transaction_id", header)], zip(ids, values, strict=True))
                )
        save(folder / "threshold_selection.json", selected[key])
        save(
            folder / "experiment_manifest.json",
            dict(
                scenario=name,
                model=key,
                config=c,
                versions=read(run / "versions.json"),
                r3_manifest_sha256=checksum(STUDY / name / "manifest.json"),
                replay_matched=True if replica else None,
                sampling_seed=c["seed"],
                test_coverage=1.0,
                metrics=overall,
                hashes={f.name: checksum(f) for f in sorted(folder.iterdir())},
            ),
        )
    save(
        out / "statistical_comparison.json",
        compare(truth, preds, held, c["bootstrap"], len(c["rates"])),
    )
    table(out / "comparison.csv", [dict(method=k, **row) for k, row in held.items()])
    print(name, "reported", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", default="primary")
    parser.add_argument("--replica")
    args = parser.parse_args()
    run = CACHE / args.run
    replica = CACHE / args.replica if args.replica else None
    c = read(run / "config.json")
    verify_cache(c["rates"])
    if replica:
        check(
            run.resolve() != replica.resolve() and read(replica / "config.json") == c,
            "invalid replay",
        )
    dest = ROOT / c["output"] / args.run
    if dest.resolve().parent != (ROOT / c["output"]).resolve():
        raise ValueError("invalid run")
    dest.mkdir(parents=True, exist_ok=False)
    (dest / "config.yaml").write_text(yaml.safe_dump(c))
    save(dest / "inputs.json", read(CACHE / "inputs.json"))
    for rate in c["rates"]:
        name = f"bp_{rate}"
        report(run, name, c, dest / name, replica)


if __name__ == "__main__":
    main()
