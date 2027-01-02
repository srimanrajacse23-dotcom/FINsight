"""Validate pinned R3 inputs in lockstep. Persist separate, bounded NumPy arrays."""

import csv
import json
from contextlib import ExitStack
from datetime import date
import numpy as np
from generator.anomaly.pipeline import OUTPUT, BASE, ROOT, hashes, FEATURES, feature_key
from generator.anomaly.plan import BLOCKS
from generator.config import PROFILES, CATEGORIES
from generator.dataset import checksum
from generator.validation import check, EXTRA, CREDITS

CACHE = BASE / "r4_cache"
STUDY = BASE / "r3_anomaly" / "study"
COLUMNS = FEATURES[1:]
CAT = ["category", "transaction_type", "payment_method", "is_recurring"]
TYPES = ["none", *BLOCKS]
SPLITS = {
    "training": ["2025-01-01", "2026-05-01"],
    "validation": ["2026-05-01", "2026-09-01"],
    "testing": ["2026-09-01", "2027-01-01"],
}
VOCAB = sorted(
    set.union(
        *(
            set(CATEGORIES[p]["purchases"].split() + CATEGORIES[p]["bills"].split())
            | EXTRA[p]
            | CREDITS[p]
            for p in PROFILES
        )
    )
)
ENCODERS = [
    {s: i for i, s in enumerate(a)}
    for a in [VOCAB, ["income", "expense"], ["digital", "cash"], ["false", "true"]]
]
META = np.dtype(
    [("id", "S48"), ("user", "i4"), ("profile", "u1"), ("kind", "u1"), ("group", "S80")]
)


def inputs() -> dict:
    original = hashes(BASE)
    for name in STUDY.glob("bp_*/*"):
        if name.is_file():
            original[str(name.relative_to(BASE))] = checksum(name)
    return original


def check_input(name: str, original: dict) -> dict:
    folder = STUDY / name
    manifest = json.loads((folder / "manifest.json").read_text())
    check(
        manifest["baseline_reference"]["sha256"]
        == {k: v for k, v in original.items() if "/" not in k},
        "R2 reference",
    )
    check(manifest["split_start_end_exclusive"] == SPLITS, "partition dates")
    check(manifest["target_bp"] == int(name[3:]), "target")
    check(set(OUTPUT) <= manifest["sha256"].keys(), "input files")
    pins = (ROOT / "documentation/R3.md").read_text()
    for file, digest in manifest["sha256"].items():
        check(original[f"r3_anomaly/study/{name}/{file}"] == digest, file + " checksum")
        if file in OUTPUT:
            check(f"{digest}  {name}/{file}" in pins, "R3 reference " + file)
    return manifest


def parse(tx: list, truth: list, fx: list) -> tuple:
    (
        tid,
        uid,
        p,
        day,
        amount,
        direction,
        category,
        party,
        method,
        recurring,
        fictional,
        part,
    ) = tx
    if (
        not all(tx)
        or not all(truth)
        or not all(fx)
        or len(truth) != 11
        or len(fx) != len(FEATURES)
    ):
        raise ValueError("missing data or schema mismatch")
    if (
        truth[0] != tid
        or truth[6:8] != [uid, p]
        or truth[-1] != fx[0]
        or fx[0] != feature_key(tid)
    ):
        raise ValueError("ID/label alignment")
    if (
        fx[1:6] != [amount, category, direction, method, recurring]
        or fictional != "true"
    ):
        raise ValueError("feature mismatch")
    if not SPLITS[part][0] <= day < SPLITS[part][1]:
        raise ValueError("chronology")
    kind = TYPES.index(truth[2])
    if truth[1] != str(int(kind > 0)) or (truth[9] == "none") != (kind == 0):
        raise ValueError("invalid ground truth")
    if len(tid) > 48 or len(truth[9]) > 80:
        raise ValueError("identifier overflow")
    d = date.fromisoformat(day)
    ns = list(map(int, fx[6:]))
    if (
        ns[:3] != [d.weekday(), d.day, int(d.weekday() >= 5)]
        or min(ns[:9] + ns[10:-1]) < 0
        or ns[9] < -1
        or int(amount) <= 0
    ):
        raise ValueError("invalid value")
    values = [
        int(amount),
        *(enc[v] for enc, v in zip(ENCODERS, fx[2:6], strict=True)),
        *ns,
    ]
    return (
        part,
        values,
        (tid, int(uid.removeprefix("SYN-")), PROFILES.index(p), kind, truth[9]),
    )


def prepare(name: str, original: dict) -> None:
    manifest = check_input(name, original)
    folder = STUDY / name
    dest = CACHE / name
    dest.mkdir(parents=True, exist_ok=True)
    arrays = {}
    positions = dict.fromkeys(SPLITS, 0)
    positive = 0
    for split in SPLITS:
        count = sum(manifest["partitions"][split].values())
        arrays[split] = (
            np.lib.format.open_memmap(
                dest / (split + ".npy"),
                mode="w+",
                dtype="int64",
                shape=(count, len(COLUMNS)),
            ),
            np.lib.format.open_memmap(
                dest / (split + "_truth.npy"), mode="w+", dtype=META, shape=(count,)
            ),
        )
    with ExitStack() as stack:
        streams = []
        for file, header in OUTPUT.items():
            reader = csv.reader(stack.enter_context((folder / file).open(newline="")))
            check(next(reader) == header, file + " schema")
            streams.append(reader)
        seen = set()
        for line, (tx, truth, fx) in enumerate(zip(*streams, strict=True), 2):
            try:
                part, x, y = parse(tx, truth, fx)
                if y[0] in seen:
                    raise ValueError("duplicate transaction ID")
                seen.add(y[0])
                pos = positions[part]
                arrays[part][0][pos] = x
                arrays[part][1][pos] = y
                positions[part] += 1
                positive += int(y[3] > 0)
            except (ValueError, IndexError, KeyError, OverflowError) as error:
                raise ValueError(f"{name} line {line}: {error}") from error
    check(len(seen) == manifest["transactions"] == sum(positions.values()), "total")
    check(
        positive == manifest["anomalous"]
        and abs(10000 * positive / len(seen) - manifest["target_bp"])
        <= manifest["configuration"]["tolerance_bp"],
        "prevalence",
    )
    for part, (x, y) in arrays.items():
        check(
            len(x) == positions[part]
            and np.count_nonzero(y["kind"])
            == manifest["partitions"][part]["anomalous"],
            part,
        )
        x.flush()
        y.flush()
    print(name, positions, positive, flush=True)


def load(name: str, part: str, truth: bool = False) -> np.ndarray:
    suffix = "_truth" if truth else ""
    return np.load(CACHE / name / f"{part}{suffix}.npy", mmap_mode="r")


def array_hashes(rates):
    return {
        f"bp_{r}/{split}{suffix}.npy": checksum(
            CACHE / f"bp_{r}" / f"{split}{suffix}.npy"
        )
        for r in rates
        for split in SPLITS
        for suffix in ("", "_truth")
    }


def verify_cache(rates):
    expected = json.loads((CACHE / "arrays.json").read_text())
    check(
        all(expected.get(k) == v for k, v in array_hashes(rates).items()),
        "cache mismatch",
    )
    check(inputs() == json.loads((CACHE / "inputs.json").read_text()), "R2/R3 changed")


def prepare_all(rates: list) -> None:
    CACHE.mkdir(exist_ok=True)
    (CACHE / "arrays.json").write_text("{}")
    original = inputs()
    for rate in rates:
        prepare(f"bp_{rate}", original)
    check(original == inputs(), "input mutation")
    (CACHE / "inputs.json").write_text(json.dumps(original, sort_keys=True))
    (CACHE / "arrays.json").write_text(json.dumps(array_hashes(rates), sort_keys=True))


if __name__ == "__main__":
    prepare_all([50, 100, 200])
