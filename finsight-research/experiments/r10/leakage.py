"""Perturb future observations, stop before evaluating, and check frozen cuts."""

from tempfile import TemporaryDirectory
from pathlib import Path
from unittest.mock import patch
from .audit import E
from . import detect


class Frozen(Exception):
    pass


def check():
    seed, rate = 20270141, 100

    def poison(_):
        x, m, part, events = detect.read_original(E / str(seed) / "bp_100")
        m["kind"][part == 2] = 0
        x[part == 2, 0] = 99999999
        events = [
            e._replace(amount=99999999) if t == 2 else e for e, t in zip(events, part)
        ]
        return x, m, part, events

    def stop(*args, **kwargs):
        detect.save_original(*args, **kwargs)
        raise Frozen

    with TemporaryDirectory(dir=E) as tmp:
        root = Path(tmp)
        with patch.multiple(
            detect,
            create=True,
            E=root,
            read_original=detect.read,
            save_original=detect.save,
            read=poison,
            save=stop,
        ):
            try:
                detect.run(seed, rate)
            except Frozen:
                pass
        name = f"cuts{seed}_{rate}.json"
        assert (root / name).read_bytes() == (E / name).read_bytes()
        print(
            "Calibration weights and operating cuts invariant to test labels and amounts"
        )


if __name__ == "__main__":
    check()
