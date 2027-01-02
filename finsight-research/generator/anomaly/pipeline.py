"""Stream R3 outputs. Read R2 only, and stage each variant before publication."""

import argparse
import csv
import json
from collections import Counter
from contextlib import ExitStack
from datetime import datetime, timezone
from itertools import groupby
from pathlib import Path
from tempfile import TemporaryDirectory
from time import perf_counter
from typing import Iterator

import yaml

from ..config import Config, PROFILES, load_config
from ..dataset import TX, checksum, ranges, TABLES
from ..engine import allocate
from ..validation import validate, check
from .features import features, FEATURES, feature_key
from .injection import enrich, Evidence
from .plan import load_plan, schedule, BLOCKS

ROOT = Path(__file__).resolve().parents[2]
BASE = ROOT / "exports"
FILES = ("users.csv", *TABLES, "manifest.json", "validation_report.json")
TX_COLUMNS = [
    i for i, c in enumerate(TX) if c not in ("is_anomaly", "event_id", "subcategory")
]
TRANSACTIONS = [TX[i] for i in TX_COLUMNS] + ["partition"]
LABELS = "transaction_id is_anomaly anomaly_type anomaly_severity injection_method related_transaction_id user_id profile injection_seed group_id feature_key".split()
OUTPUT = {
    "transactions.csv": TRANSACTIONS,
    "anomaly_labels.csv": LABELS,
    "features.csv": FEATURES,
}


def hashes(folder: Path) -> dict:
    return {k: checksum(folder / k) for k in FILES}


def baseline(folder: Path, cfg: Config) -> dict:
    original = hashes(folder)
    meta = json.loads((folder / "manifest.json").read_text())
    check(
        meta["milestone"] == "R2" and meta["configuration"] == cfg.as_mapping(),
        "R2 configuration",
    )
    check(meta["split_start_end_exclusive"] == ranges(cfg), "R2 partitions")
    check(
        meta["sha256"] == {k: v for k, v in original.items() if k.endswith(".csv")},
        "R2 checksum",
    )
    report = validate(cfg, folder)
    check(
        report
        == meta["validation"]
        == json.loads((folder / "validation_report.json").read_text()),
        "R2 integrity",
    )
    return {
        "sha256": original,
        "transactions": report["transactions"],
        "version": cfg.version,
        "seed": cfg.random_seed,
    }


def batches(base: Path, cfg: Config, plan: dict, rate: int, n: int) -> Iterator:
    slots = schedule(cfg, plan, rate, allocate(cfg), n)
    with (base / "transactions.csv").open(newline="") as f:
        reader = csv.reader(f)
        check(next(reader) == TX, "R2 transaction schema")
        for uid, rows in groupby(reader, key=lambda r: r[1]):
            original = list(rows)
            enriched, proofs = enrich(original, slots.get(uid, {}), plan, rate)
            yield original, enriched, proofs


def transaction(row: list[str], bounds: dict) -> list[str]:
    part = next(k for k, (start, end) in bounds.items() if start <= row[3] < end)
    return [row[i] for i in TX_COLUMNS] + [part]


def label(row: list[str], evidence: Evidence | None, seed: int) -> list[str]:
    tid, uid, p = row[:3]
    if not evidence:
        return [
            tid,
            "0",
            "none",
            "none",
            "none",
            "none",
            uid,
            p,
            "none",
            "none",
            feature_key(tid),
        ]
    kind, severity, method, source, group = evidence
    return [
        tid,
        "1",
        kind,
        severity,
        method,
        source,
        uid,
        p,
        str(seed),
        group,
        feature_key(tid),
    ]


def write(folder: Path, base: Path, cfg: Config, plan: dict, rate: int, n: int) -> None:
    bounds = ranges(cfg)
    with ExitStack() as stack:
        writers = []
        for name, header in OUTPUT.items():
            file = stack.enter_context(
                (folder / name).open("w", newline="", encoding="utf-8")
            )
            writer = csv.writer(file, lineterminator="\n")
            writer.writerow(header)
            writers.append(writer)
        tx, labels, fx = writers
        for _, rows, proofs in batches(base, cfg, plan, rate, n):
            tx.writerows(transaction(row, bounds) for row in rows)
            labels.writerows(
                label(row, proofs.get(row[0]), plan["seed"]) for row in rows
            )
            fx.writerows(features(rows))


def audit(folder: Path, base: Path, cfg: Config, plan: dict, rate: int, n: int) -> dict:
    """Replay the plan against R2 and compare every serialized row in lockstep."""
    bounds = ranges(cfg)
    profiles = Counter()
    counts = Counter()
    splits = Counter()
    types = Counter()
    groups = Counter()
    with ExitStack() as stack:
        streams = []
        for name, header in OUTPUT.items():
            reader = csv.reader(
                stack.enter_context((folder / name).open(newline="", encoding="utf-8"))
            )
            check(next(reader, None) == header, name + " header")
            streams.append(reader)
        tx, labels, fx = streams
        for original, rows, proofs in batches(base, cfg, plan, rate, n):
            refs = {r[0]: r for r in original}
            check(
                len({r[0] for r in rows}) == len(rows) == len(original) + len(proofs),
                "unique IDs",
            )
            for row, expected in zip(rows, features(rows), strict=True):
                tid, uid, profile, day, raw = row[:5]
                proof = proofs.get(tid)
                actual = next(tx, None)
                check(actual == transaction(row, bounds), tid + " transaction")
                check(
                    next(labels, None) == label(row, proof, plan["seed"]),
                    tid + " label",
                )
                check(next(fx, None) == list(map(str, expected)), tid + " features")
                profiles[profile] += 1
                splits[(actual[-1], bool(proof))] += 1
                if proof:
                    source = refs[proof.source]
                    check(
                        tid not in refs
                        and uid == source[1]
                        and source[3] <= day
                        and int(raw) > 0,
                        tid + " source",
                    )
                    if proof.kind == "duplicate":
                        check(row[1:] == source[1:], tid + " duplicate")
                    else:
                        check(source[3][:7] < day[:7], tid + " historical origin")
                    if proof.kind in ("amount", "recurring"):
                        check(raw != source[4], tid + " amount")
                    if proof.kind == "unusual_category":
                        check(row[6] != source[6], tid + " category")
                    counts[profile, proof.kind] += 1
                    types[proof.kind] += 1
                    groups[proof.group] += 1
                else:
                    check(row == refs[tid], tid + " altered control")
        for reader in streams:
            check(next(reader, None) is None, "trailing data")
    for group, count in groups.items():
        check(count == BLOCKS[group.rsplit("-", 1)[1]], "incomplete burst")
    total = profiles.total()
    positives = types.total()
    check(total - positives == n, "R2 coverage")
    check(
        abs(10000 * positives - rate * total) <= plan["tolerance_bp"] * total,
        "prevalence tolerance",
    )
    by_profile = {}
    for p in PROFILES:
        breakdown = {k: counts[p, k] for k in BLOCKS}
        hits = sum(breakdown.values())
        by_profile[p] = dict(
            rows=profiles[p],
            anomalies=hits,
            by_type=breakdown,
            prevalence=hits / profiles[p] if profiles[p] else None,
        )
    return dict(
        status="passed",
        baseline=n,
        normal=n,
        injected=positives,
        anomalous=positives,
        transactions=total,
        target_bp=rate,
        prevalence=positives / total,
        profiles=by_profile,
        types={k: types[k] for k in BLOCKS},
        groups=len(groups),
        partitions={
            p: dict(normal=splits[p, False], anomalous=splits[p, True]) for p in bounds
        },
    )


def save(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def run(
    base: Path, cfg: Config, plan: dict, rate: int, reference: dict, output: Path
) -> dict:
    if rate not in plan["prevalence_bp"]:
        raise ValueError("rate missing from plan")
    output.mkdir(parents=True, exist_ok=True)
    dest = output / f"bp_{rate}"
    if dest.exists():
        raise FileExistsError(f"{dest} exists. Select a new run name.")
    with TemporaryDirectory(dir=output) as tmp:
        folder = Path(tmp) / dest.name
        folder.mkdir()
        begin = perf_counter()
        n = reference["transactions"]
        write(folder, base, cfg, plan, rate, n)
        stats = audit(folder, base, cfg, plan, rate, n)
        check(hashes(base) == reference["sha256"], "R2 changed during generation")
        snapshot = {**plan, "prevalence_bp": [rate]}
        (folder / "config.yaml").write_text(yaml.safe_dump(snapshot))
        save(folder / "integrity.json", stats)
        for key in ("profiles", "types", "partitions"):
            save(folder / (key + ".json"), stats[key])
        manifest = dict(
            milestone="R3",
            synthetic=True,
            baseline_reference=reference,
            configuration=snapshot,
            seed=plan["seed"],
            block_sizes=BLOCKS,
            split_start_end_exclusive=ranges(cfg),
            sha256={p.name: checksum(p) for p in sorted(folder.iterdir())},
            generated_at_utc=datetime.now(timezone.utc).isoformat(),
            **stats,
        )
        save(folder / "manifest.json", manifest)
        folder.rename(dest)
        print(
            f"{dest.name} {stats['transactions']} rows, {stats['anomalous']} positives, {perf_counter() - begin:.2f}s",
            flush=True,
        )
        return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path("config/r3.yaml"))
    parser.add_argument("--run", default="study")
    args = parser.parse_args()
    if Path(args.run).name != args.run or args.run in ("", ".."):
        parser.error("use a single run name")
    try:
        plan = load_plan(ROOT / args.config)
        cfg = load_config(ROOT / "config/default_config.yaml")
        reference = baseline(BASE, cfg)
        print("R2 validated", flush=True)
        for rate in plan["prevalence_bp"]:
            run(BASE, cfg, plan, rate, reference, BASE / "r3_anomaly" / args.run)
    except (ValueError, OSError, yaml.YAMLError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
