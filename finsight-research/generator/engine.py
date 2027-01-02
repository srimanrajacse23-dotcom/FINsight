"""R1 creates only fictional user identities and profile assignments."""

import argparse
import csv
import hashlib
import json
import platform
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

from .config import PROFILES, Config, ConfigError, load_config
from .random_manager import RandomManager

EXPORTS = Path(__file__).resolve().parents[1] / "exports"


def allocate(config: Config) -> list[tuple[str, str]]:
    manager = RandomManager(config.random_seed)
    ids = [f"SYN-{i:08d}" for i in range(1, config.users + 1)]

    def rank(uid: str) -> tuple[int, str]:
        rng = manager.stream(uid, "profile")
        return int(rng.bit_generator.random_raw()), uid

    slots = (name for name in PROFILES for _ in range(config.profiles[name]))
    assignments = dict(zip(sorted(ids, key=rank), slots, strict=True))
    return [(uid, assignments[uid]) for uid in ids]


def generate(config: Config, output: Path = EXPORTS) -> dict:
    users = allocate(config)
    counts = Counter(profile for _, profile in users)
    output.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=output) as temp:
        csv_path = Path(temp) / "users.csv"
        with csv_path.open("w", newline="", encoding="utf-8") as handle:
            writer = csv.writer(handle, lineterminator="\n")
            writer.writerow(("user_id", "profile", "fictional"))
            writer.writerows((uid, profile, "true") for uid, profile in users)

        manifest = {
            "milestone": "R1",
            "synthetic": True,
            "version": config.version,
            "seed": config.random_seed,
            "configuration": config.as_mapping(),
            "assignment": {
                "algorithm": "PCG64 profile rank v1",
                "order": list(PROFILES),
                "counts": {p: counts[p] for p in PROFILES},
            },
            "users": {
                "file": csv_path.name,
                "rows": len(users),
                "sha256": hashlib.sha256(csv_path.read_bytes()).hexdigest(),
            },
            "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        }
        if config.include_metadata:
            manifest["runtime"] = {
                "python": platform.python_version(),
                "numpy": np.__version__,
            }
        manifest_path = Path(temp) / "manifest.json"
        manifest_path.write_text(
            json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
        )
        csv_path.replace(output / csv_path.name)
        manifest_path.replace(output / manifest_path.name)
    return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, required=True)
    args = parser.parse_args()
    try:
        manifest = generate(load_config(args.config))
    except (ConfigError, OSError) as exc:
        parser.error(str(exc))
    print(
        f"R1 | {manifest['users']['rows']} fictional users | {manifest['assignment']['counts']}"
    )
    print(f"exports/users.csv  SHA-256 {manifest['users']['sha256']}")
    print("exports/manifest.json")


if __name__ == "__main__":
    main()
