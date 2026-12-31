"""Bounded, read-only smoke monitor for the existing hosted demo."""

import argparse
import json
from datetime import UTC, datetime
from time import monotonic, sleep

import httpx

ORIGIN = "https://finsight-three-phones.onrender.com"


def probe(client, build, commit=None):
    for path, expected in ("/ready", "ready"), ("/health", "ok"):
        if client.get(path).raise_for_status().json().get("status") != expected:
            raise ValueError("Unhealthy service")
    release = client.get("/api/v1/release").raise_for_status().json()
    if release.get("androidBuild") != build or (
        commit and release.get("commit") != commit
    ):
        raise ValueError("Release mismatch")
    if client.get("/api/v1/pulse").status_code != 401:
        raise ValueError("Expected an authenticated endpoint")
    return release["androidVersion"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=int)
    parser.add_argument("--commit")
    parser.add_argument("--samples", type=int, choices=range(1, 31), default=1)
    args = parser.parse_args()
    failed = False
    with httpx.Client(base_url=ORIGIN, timeout=90) as client:
        for i in range(args.samples):
            if i:
                sleep(60)
            started = monotonic()
            report = {"at": datetime.now(UTC).isoformat()}
            try:
                report["version"] = probe(client, args.build, args.commit)
            except (
                ValueError,
                KeyError,
                TypeError,
                AttributeError,
                httpx.HTTPError,
            ) as exc:
                report["failure"] = type(exc).__name__
                failed = True
            report["duration_ms"] = round(1000 * (monotonic() - started))
            print(json.dumps(report), flush=True)
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
