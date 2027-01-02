"""Run fitting, validation selection and frozen holdout scoring in that order."""

import argparse
import json
import platform
import resource
import sys
from pathlib import Path
from time import perf_counter
import numpy as np
import sklearn
import yaml
from threadpoolctl import threadpool_limits
from .data_loader import BASE, ROOT, CACHE, load, verify_cache, prepare_all
from .models import MODELS, STAT, Novelty, Statistical, components, Tail, select
from .selection import best, threshold


def save(path: Path, data: dict):
    path.write_text(json.dumps(data, indent=2, sort_keys=True, allow_nan=False) + "\n")


def settings(path: Path) -> dict:
    c = yaml.safe_load(path.read_text())
    select(c["features"])
    lim = c["limits"]
    if (
        not c["algorithms"]
        or not set(c["algorithms"]) <= set(MODELS)
        or len(set(c["algorithms"])) != len(c["algorithms"])
    ):
        raise ValueError("invalid algorithms")
    if (
        not c["rates"]
        or not set(c["rates"]) <= {50, 100, 200}
        or len(set(c["rates"])) != len(c["rates"])
    ):
        raise ValueError("invalid prevalence conditions")
    if (
        not (ROOT / c["output"])
        .resolve()
        .is_relative_to((BASE / "r4_results").resolve())
    ):
        raise ValueError("invalid output directory")
    if c["objective"] not in ("f1", "f2") or min(lim.values()) < 1 or c["iqr_k"] <= 0:
        raise ValueError("invalid objective, k or limit")
    if any(not 0 < c[m]["samples"] <= lim["max_samples"] for m in ("lof", "svm")):
        raise ValueError("training sample exceeds cap")
    if not c["lof"]["neighbors"] or not all(
        0 < k < c["lof"]["samples"] for k in c["lof"]["neighbors"]
    ):
        raise ValueError("invalid neighbors")
    if not c["svm"]["gamma"] or not 0 < c["svm"]["nu"] < 1:
        raise ValueError("invalid SVM grid")
    if not 0 < c["bootstrap"]["confidence"] < 1 or c["bootstrap"]["replicates"] < 100:
        raise ValueError("invalid bootstrap")
    if not c["hybrid"]["weights"] or any(
        len(w) != 4 or min(w) < 0 or sum(w) <= 0 for w in c["hybrid"]["weights"]
    ):
        raise ValueError("invalid hybrid grid")
    return c


def peak_mib():
    return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / (
        1048576 if sys.platform == "darwin" else 1024
    )


def fit_scenario(name: str, c: dict, out: Path):
    train = load(name, "training")
    val = load(name, "validation")
    fits = {}
    times = {}
    selections = {}
    val_scores = {}
    objective = c["objective"]
    needed = set(c["algorithms"])
    if "hybrid" in needed:
        needed.update(("mad", "isolation"))
    for method in MODELS:
        if method not in needed:
            continue
        start = perf_counter()
        candidates = []
        training = scoring = 0.0
        grid = {
            "svm": c["svm"]["gamma"],
            "lof": c["lof"]["neighbors"],
            "hybrid": c["hybrid"]["weights"],
        }.get(method, [None])
        for param in grid:
            tick = perf_counter()
            if method in STAT:
                model = Statistical(method, c["iqr_k"]).fit(train)
            elif method == "hybrid":
                if not candidates:
                    indices = np.random.default_rng(c["seed"]).choice(
                        len(train),
                        min(c["hybrid"]["calibration_size"], len(train)),
                        replace=False,
                    )
                    calibration = train[indices]
                    reference = components(
                        calibration,
                        fits["mad"].score(calibration),
                        fits["isolation"].score(calibration),
                    )
                    model = Tail(np.sort(reference, axis=0))
                    evidence = model.transform(
                        components(val, val_scores["mad"], val_scores["isolation"])
                    )
            else:
                model = Novelty(method, c, param, train)
            training += perf_counter() - tick
            tick = perf_counter()
            scores = (
                evidence @ np.array(param) / sum(param)
                if method == "hybrid"
                else model.score(val)
            )
            scoring += perf_counter() - tick
            # Validation outcomes become available only after candidate inference.
            y = load(name, "validation", True)["kind"] > 0
            candidate = dict(parameter=param, **threshold(scores, y))
            candidates.append(candidate)
            if best(candidates, objective) is candidate:
                fits[method] = model
                val_scores[method] = scores
        chosen = best(candidates, objective)
        selections[method] = {
            "candidates": candidates,
            "objective": objective,
            "selected": chosen,
            "alternatives": {key: best(candidates, key) for key in ("f1", "f2")},
        }
        times[method] = dict(
            fit_seconds=training,
            validation_inference_seconds=scoring,
            selection_total_seconds=perf_counter() - start,
        )
        print(
            name,
            method,
            "selected",
            chosen["parameter"],
            round(perf_counter() - start, 2),
            flush=True,
        )
    out.mkdir(parents=True, exist_ok=False)
    save(out / "frozen.json", selections)
    holdout = load(name, "testing")
    results = {}
    for method in MODELS:
        if method not in needed:
            continue
        tick = perf_counter()
        if method == "hybrid":
            w = selections[method]["selected"]["parameter"]
            scores = (
                fits[method].transform(
                    components(holdout, results["mad"], results["isolation"])
                )
                @ np.array(w)
                / sum(w)
            )
        else:
            scores = fits[method].score(holdout)
        results[method] = scores
        runtime = times[method]
        runtime["test_inference_seconds"] = perf_counter() - tick
        runtime["process_peak_mib"] = peak_mib()
        runtime["total_seconds"] = (
            runtime["selection_total_seconds"] + runtime["test_inference_seconds"]
        )
        if not np.isfinite(scores).all():
            raise ValueError("invalid test scores")
        np.save(out / (method + ".npy"), scores)
    # Post-hoc sampling audit only. No training outcomes enter any fit.
    for method in needed:
        sample = getattr(fits[method], "sample", None)
        labels = load(name, "training", True)["kind"]
        subset = labels if sample is None else labels[sample]
        times[method].update(
            train_rows=len(subset),
            train_positive=int(np.count_nonzero(subset)),
            train_negative=int((subset == 0).sum()),
            test_rows=len(holdout),
        )
    save(out / "timing.json", times)
    print(name, "holdout scored", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", default="config/r4.yaml")
    parser.add_argument("--reuse-verified", action="store_true")
    parser.add_argument("--run", default="primary")
    args = parser.parse_args()
    if Path(args.run).name != args.run or args.run in ("", ".."):
        parser.error("invalid run name")
    c = settings(ROOT / args.config)
    if not args.reuse_verified:
        prepare_all(c["rates"])
    verify_cache(c["rates"])
    out = CACHE / args.run
    out.mkdir(exist_ok=False)
    save(out / "config.json", c)
    save(
        out / "versions.json",
        dict(
            python=platform.python_version(),
            numpy=np.__version__,
            sklearn=sklearn.__version__,
        ),
    )
    with (
        threadpool_limits(limits=c["limits"]["threads"]),
        sklearn.config_context(working_memory=c["limits"]["cache_mb"]),
    ):
        for rate in c["rates"]:
            name = f"bp_{rate}"
            fit_scenario(name, c, out / name)


if __name__ == "__main__":
    main()
