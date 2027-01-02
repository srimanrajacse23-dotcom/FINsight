"""Independent post-export counts and joins. No fitting or scoring."""

import argparse
import csv
import json
from collections import Counter
from pathlib import Path

from generator.anomaly.pipeline import BASE, OUTPUT, hashes
from generator.dataset import checksum
from generator.validation import check


def verify(folder: Path, baseline_hashes: dict, replica: Path | None = None) -> dict:
    manifest = json.loads((folder / "manifest.json").read_text())
    check(
        manifest["baseline_reference"]["sha256"] == baseline_hashes, "baseline changed"
    )
    expected = manifest["sha256"]
    check(
        set(expected)
        == set(OUTPUT)
        | {
            "config.yaml",
            "integrity.json",
            "profiles.json",
            "types.json",
            "partitions.json",
        },
        "file list",
    )
    for name, digest in expected.items():
        check(checksum(folder / name) == digest, name + " digest")
    if replica:
        other = json.loads((replica / "manifest.json").read_text())

        def stable(m: dict) -> dict:
            return {k: v for k, v in m.items() if k != "generated_at_utc"}

        check(stable(manifest) == stable(other), "replica metadata")
        for name, digest in expected.items():
            check(checksum(replica / name) == digest, name + " replica digest")

    # Do not import generation or scheduling results to count positives.
    groups = Counter()
    profiles = Counter()
    types = Counter()
    periods = Counter()
    keys = set()
    with (
        (folder / "anomaly_labels.csv").open() as labels,
        (folder / "transactions.csv").open() as transactions,
        (folder / "features.csv").open() as features,
    ):
        streams = [csv.reader(f) for f in (transactions, labels, features)]
        for reader, header in zip(streams, OUTPUT.values(), strict=True):
            check(next(reader) == header, "unexpected schema")
        for tx, truth, fx in zip(*streams, strict=True):
            check(tx[0] == truth[0] and fx[0] == truth[-1], "join")
            key = bytes.fromhex(fx[0])
            check(key not in keys, "duplicate feature key")
            keys.add(key)
            split = tx[-1]
            a, b = manifest["split_start_end_exclusive"][split]
            check(a <= tx[3] < b, "date split")
            periods[split, truth[1]] += 1
            if truth[1] == "1":
                profiles[tx[2]] += 1
                types[truth[2]] += 1
                groups[truth[-2]] += 1
            else:
                check(truth[1:3] == ["0", "none"], "negative label")
    check(len(keys) == manifest["transactions"], "row count")
    check(types == Counter(manifest["types"]), "type counts")
    check(
        groups.total() == manifest["anomalous"] and len(groups) == manifest["groups"],
        "group counts",
    )
    for name, stats in manifest["profiles"].items():
        check(profiles[name] == stats["anomalies"], "profile count")
    for name, stats in manifest["partitions"].items():
        check(
            [periods[name, "0"], periods[name, "1"]]
            == [stats["normal"], stats["anomalous"]],
            "partition counts",
        )
    return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", default="study")
    parser.add_argument("--replica")
    args = parser.parse_args()
    root = BASE / "r3_anomaly"
    runs = sorted((root / args.run).glob("bp_*"))
    if not runs:
        parser.error("no completed scenarios")
    baseline_hashes = hashes(BASE)
    for folder in runs:
        replica = root / args.replica / folder.name if args.replica else None
        manifest = verify(folder, baseline_hashes, replica)
        print(folder.name, manifest["transactions"], "rows verified", flush=True)


if __name__ == "__main__":
    main()
