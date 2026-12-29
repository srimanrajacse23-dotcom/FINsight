"""Switch pre-staged, trusted releases on a drained Linux host with a compatible DB."""

import argparse
import fcntl
import os
import re
import subprocess
import time
from pathlib import Path
from tempfile import TemporaryDirectory


def validate(directory):
    if not re.fullmatch("[a-f0-9]{40}", directory.name):
        raise ValueError("Expected a full commit ID")
    web = directory / "build/qualified"
    if (web / "release.txt").read_text().strip() != directory.name:
        raise ValueError("Wrong build identity")
    for path in [
        web / "index.html",
        web / "main.dart.js",
        directory / "backend/.venv/bin/uvicorn",
    ]:
        if not path.is_file():
            raise ValueError(f"Incomplete release: {path.name}")


def promote(link, candidate, activate):
    if not link.is_symlink():
        raise ValueError("Install an initial known good symlink first")
    with (link.parent / ".finsight.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        previous = link.resolve(strict=True)
        validate(previous)
        validate(candidate)
        if candidate == previous:
            raise ValueError("Already active")

        def point(target):
            with TemporaryDirectory(dir=link.parent) as tmp:
                pending = Path(tmp) / "next"
                pending.symlink_to(target)
                os.replace(pending, link)

        point(candidate)
        try:
            activate(candidate)
        except BaseException:
            point(previous)
            activate(previous)
            raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    parser.add_argument("origin")
    args = parser.parse_args()
    if not re.fullmatch(r"https://[A-Za-z0-9.-]+(:[0-9]+)?", args.origin):
        parser.error("Expected an HTTPS origin")
    if not re.fullmatch("[a-f0-9]{40}", args.revision):
        parser.error("Expected a commit SHA")
    root = Path("/opt/finsight-releases")
    candidate = (root / args.revision).resolve(strict=True)
    if candidate.parent != root or candidate.name != args.revision:
        parser.error("Unexpected release path")
    probe = Path(__file__).resolve().with_name("verify_staging.sh")

    def activate(directory):
        subprocess.run(
            ["systemctl", "restart", "finsight.service"], check=True, timeout=90
        )
        for _ in range(15):
            result = subprocess.run(
                ["curl", "-fsS", "--max-time", "4", args.origin + "/release.txt"],
                check=False,
                capture_output=True,
                text=True,
            )
            if result.returncode == 0 and result.stdout.strip() == directory.name:
                subprocess.run([str(probe), args.origin], check=True, timeout=150)
                return
            time.sleep(2)
        raise RuntimeError("Could not verify served build identity")

    promote(Path("/opt/finsight"), candidate, activate)


if __name__ == "__main__":
    main()
