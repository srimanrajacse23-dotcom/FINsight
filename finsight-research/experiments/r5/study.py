"""Inputs, frozen R4 baseline and contextual signals."""

import csv
import json
from contextlib import ExitStack
from collections import Counter
from itertools import groupby
from datetime import date
from time import perf_counter
import numpy as np
from generator.validation import check
from generator.anomaly.pipeline import hashes, OUTPUT
from generator.dataset import checksum
from experiments.r4.data_loader import META, parse, COLUMNS, SPLITS
from experiments.r4.models import Novelty, Statistical, Tail, components
from experiments.r4.runner import settings
from .datasets import ROOT
from .context import Event, history, references


def read(folder):
    manifest = json.loads((folder / "manifest.json").read_text())
    check(
        manifest["baseline_reference"]["sha256"] == hashes(folder.parent),
        "baseline changed",
    )
    for f, d in manifest["sha256"].items():
        check(checksum(folder / f) == d, f)
    n = manifest["transactions"]
    x = np.empty((n, len(COLUMNS)), dtype=np.int64)
    meta = np.empty(n, dtype=META)
    part = np.empty(n, dtype=np.int8)
    events = []
    with ExitStack() as stack:
        streams = []
        for file, header in OUTPUT.items():
            reader = csv.reader(stack.enter_context((folder / file).open()))
            check(next(reader) == header, file)
            streams.append(reader)
        for i, (tx, y, f) in enumerate(zip(*streams, strict=True)):
            split, x[i], meta[i] = parse(tx, y, f)
            part[i] = list(SPLITS).index(split)
            events.append(
                Event(
                    date.fromisoformat(tx[3]).toordinal(),
                    int(tx[4]),
                    tx[6],
                    tx[7],
                    tx[8],
                    tx[9] == "true",
                    tx[5] == "expense",
                )
            )
    check(len(events) == n == len(set(meta["id"])), "row integrity")
    check(np.count_nonzero(meta["kind"]) == manifest["anomalous"], "labels")
    return x, meta, part, events


class Fit:
    def __init__(self, x, profiles, c):
        self.c = c
        cfg = settings(ROOT / c["model"])
        start = perf_counter()
        self.mad = Statistical("mad", cfg["iqr_k"]).fit(x)
        self.forest = Novelty("isolation", cfg, None, x)
        sample = x[
            np.random.default_rng(cfg["seed"]).choice(
                len(x), min(len(x), cfg["hybrid"]["calibration_size"]), replace=False
            )
        ]
        self.tail = Tail(np.sort(self.raw(sample), axis=0))
        self.r4_time = perf_counter() - start
        self.refs = references(x, profiles, c)
        self.time = perf_counter() - start

    def raw(self, x):
        return components(x, self.mad.score(x), self.forest.score(x))

    def signals(self, x, users, profiles, part, events):
        start = perf_counter()
        hold = x[part > 0]
        raw = self.raw(hold)
        base = self.tail.transform(raw) @ np.array([1, 1, 3, 1]) / 6
        cost = Counter(r4_score=perf_counter() - start)
        clock = perf_counter()
        rows = []
        seen = set()
        for uid, indices in groupby(range(len(x)), key=users.__getitem__):
            check(uid not in seen, "non-contiguous history")
            seen.add(uid)
            ix = list(indices)
            rows.extend(
                history(
                    [events[i] for i in ix],
                    profiles[ix[0]],
                    self.refs,
                    self.c,
                    date.fromisoformat(SPLITS["validation"][0]).toordinal(),
                    cost,
                )
            )
        z, source, late, early = map(np.array, zip(*rows))
        cost["context"] = perf_counter() - clock
        return (
            base,
            np.column_stack([z, raw[:, 2], raw[:, 1]]),
            np.column_stack([source, late, early]),
            cost,
        )
