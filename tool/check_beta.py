"""Bounded HTTPS smoke load against the disposable release fixture only."""

import json
import ssl
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from http.client import HTTPSConnection
from statistics import median


def sample(index):
    path = ["/ready", "/api/v1/auth/me", "/health", "/api/v1/auth/register"][index % 4]
    signup = path.endswith("register")
    start = time.monotonic()
    client = HTTPSConnection("127.0.0.1", 8458, context=context, timeout=10)
    try:
        client.request(
            "POST" if signup else "GET",
            path,
            b"{}" if signup else None,
            {"Content-Type": "application/json"},
        )
        response = client.getresponse()
        payload = json.loads(response.read())
        if response.status != [200, 401, 200, 403][index % 4]:
            raise RuntimeError(f"Unexpected {response.status} for {path}")
        if signup and "closed" not in payload["detail"]:
            raise RuntimeError("Beta admission check failed")
        return response.getheader("X-Request-ID"), (time.monotonic() - start) * 1000
    finally:
        client.close()


if __name__ == "__main__":
    context = ssl.create_default_context(cafile=sys.argv[1])
    with ThreadPoolExecutor(8) as pool:
        results = list(pool.map(sample, range(80)))
    ids, timings = zip(*results)
    if None in ids or len(set(ids)) != len(results):
        raise RuntimeError("Missing or reused request IDs")
    print(
        f"80 HTTPS requests, concurrency 8, median {median(timings):.1f} ms, "
        f"p95 {sorted(timings)[75]:.1f} ms"
    )
