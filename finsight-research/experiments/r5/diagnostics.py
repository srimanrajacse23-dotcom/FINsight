"""Separate day-close overdue notices and exploratory threshold sensitivity."""

import csv
import json
from datetime import date
from collections import defaultdict
import numpy as np
from generator.config import PROFILES
from experiments.r4.data_loader import SPLITS
from experiments.r4.evaluation import metrics
from experiments.r4.reporting import table
from .context import robust
from .datasets import ROOT, config


def notices(days, t, start, end):
    # Resolve scheduled checks in calendar order, before processing the next observed day.
    history = []
    for day in [*sorted(set(days)), end]:
        if len(history) >= t["min_cycles"]:
            gaps = np.diff(history).tolist()
            period, spread = robust(gaps, 1)
            due = history[-1] + int(period + t["tolerance_days"]) + 1
            if spread <= t["max_gap_mad"] and start <= due < day:
                yield due
        history.append(day)


def study(c, multipliers):
    root = ROOT / c["results"]
    data = ROOT / c["datasets"]
    sensitivity = []
    missing = []
    start, end = [date.fromisoformat(d).toordinal() for d in SPLITS["testing"]]
    for seed in c["seeds"]:
        for rate in c["rates"]:
            arm = f"bp_{rate}"
            folder = root / str(seed) / arm
            schedule = defaultdict(list)
            keys = {}
            with (data / str(seed) / arm / "transactions.csv").open() as stream:
                for r in csv.DictReader(stream):
                    if (
                        r["is_recurring"] == "true"
                        and r["transaction_type"] == "expense"
                    ):
                        schedule[r["user_id"], r["category"]].append(
                            date.fromisoformat(r["transaction_date"]).toordinal()
                        )
                    if r["partition"] == "testing":
                        keys[r["transaction_id"]] = r["profile"]
            for (uid, cat), days in schedule.items():
                for day in notices(days, c["temporal"], start, end):
                    missing.append(
                        dict(
                            seed=seed,
                            rate=rate,
                            user=uid,
                            category=cat,
                            notice_day=date.fromordinal(day).isoformat(),
                        )
                    )
            cuts = json.loads((folder / "profile_calibration.json").read_text())[
                "complete"
            ]
            with (folder / "adaptive_anomaly_scores.csv").open() as stream:
                scores = {
                    r["transaction_id"]: float(r["complete"])
                    for r in csv.DictReader(stream)
                }
            with (data / str(seed) / arm / "anomaly_labels.csv").open() as stream:
                labels = {
                    r["transaction_id"]: r["is_anomaly"] == "1"
                    for r in csv.DictReader(stream)
                    if r["transaction_id"] in scores
                }
                y = np.array([labels[k] for k in scores])
            thresholds = np.array([cuts[str(PROFILES.index(keys[k]))] for k in scores])
            for m in multipliers:
                sensitivity.append(
                    dict(
                        seed=seed,
                        rate=rate,
                        multiplier=m,
                        **metrics(
                            y, np.array(list(scores.values())) - thresholds * m, 0
                        ),
                    )
                )
    table(root / "sensitivity.csv", sensitivity)
    with (root / "overdue.csv").open("w") as f:
        w = csv.DictWriter(f, ["seed", "rate", "user", "category", "notice_day"])
        w.writeheader()
        w.writerows(missing)


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser()
    parser.add_argument("--multipliers", nargs="+", type=float, default=[0.9, 1, 1.1])
    study(config(), parser.parse_args().multipliers)
