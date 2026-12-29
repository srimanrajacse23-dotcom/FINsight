from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase

from tool.promote import promote


class SwitchTest(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name).resolve()
        self.link = root / "current"
        self.old, self.new = (root / (x * 40) for x in "ab")
        for release in (self.old, self.new):
            for name in (
                "build/qualified/index.html",
                "build/qualified/main.dart.js",
                "backend/.venv/bin/uvicorn",
            ):
                path = release / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.touch()
            (release / "build/qualified/release.txt").write_text(release.name)
        self.link.symlink_to(self.old)

    def test_success(self):
        promote(
            self.link,
            self.new,
            lambda path: self.assertEqual(self.link.resolve(), path),
        )
        self.assertEqual(self.link.resolve(), self.new)

    def test_failed_health_restores_previous(self):
        sequence = []

        def start(path):
            sequence.append(self.link.resolve())
            if path == self.new:
                raise RuntimeError("Probe failed")

        with self.assertRaises(RuntimeError):
            promote(self.link, self.new, start)
        self.assertEqual(sequence, [self.new, self.old])
        self.assertEqual(self.link.resolve(), self.old)

    def test_mismatch_refused(self):
        (self.new / "build/qualified/release.txt").write_text(self.old.name)
        with self.assertRaises(ValueError):
            promote(self.link, self.new, self.fail)
        self.assertEqual(self.link.resolve(), self.old)
