"""Rebuild deterministic products in isolation. Leave earlier runs untouched."""

from tempfile import TemporaryDirectory
from pathlib import Path
from unittest.mock import patch
import json
from threadpoolctl import threadpool_limits
from generator.validation import check
from generator.dataset import checksum
from experiments.r6 import runner as six
from experiments.r7 import runner as seven
from experiments.r8 import runner as eight
from . import data


def integrity():
    c = data.cfg(6)
    root = data.ROOT / c["datasets"]
    check(
        json.loads((root / "prior.json").read_text()) == data.snapshot(),
        "historical results changed",
    )
    for seed in c["seeds"]:
        for n in [6, 7, 8]:
            data.verify(n, seed)
        for k, digest in json.loads((data.arm(seed) / "manifest.json").read_text())[
            "sha256"
        ].items():
            check(checksum(data.arm(seed) / k) == digest, k)


def replay():
    c = data.cfg(6)
    with (
        threadpool_limits(c["threads"]),
        TemporaryDirectory(dir=data.ROOT / "exports") as tmp,
    ):

        def folder(n, s):
            return Path(tmp) / str(n) / str(s)

        for seed in c["seeds"]:
            for n, module in enumerate([six, seven, eight], 6):
                orig = data.verify(n, seed)
                with (
                    patch.object(module, "dest", folder),
                    patch.object(data, "dest", folder),
                ):
                    module.run(seed, data.cfg(n))
                    replica = data.verify(n, seed)
                check(orig["files"] == replica["files"], f"replay {n} {seed}")
                print("matched", seed, n, flush=True)


if __name__ == "__main__":
    integrity()
    replay()
    integrity()
