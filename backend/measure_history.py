"""Reproducible synthetic measurements, invoked only from showcase --measure."""

import json
import re
from datetime import UTC, datetime, timedelta
from statistics import median
from time import perf_counter

from fastapi.testclient import TestClient
from sqlalchemy import text


def measure(app, engine, credentials):
    if not re.fullmatch(r"fs_show_[0-9a-f]{32}", engine.url.database or ""):
        raise RuntimeError("Expected a disposable showcase database")
    from app.models import bills, payments

    with TestClient(
        app, base_url="http://127.0.0.1/api/v1/", headers={"x-client": "native"}
    ) as client:
        login = client.post("auth/login", json=credentials).raise_for_status().json()
        client.headers["authorization"] = "Bearer " + login["access"]

        def dashboard():
            return client.get("snapshot?compact=true").raise_for_status()

        baseline = dashboard().json()
        uid = baseline["uid"]
        account = baseline["accounts"][0]["id"]
        timings = {}
        for offset in (0, 2500, 4980):
            samples = []
            for _ in range(8):
                start = perf_counter()
                response = client.post(
                    "history/search",
                    json={
                        "version": baseline["version"],
                        "term": "Archive",
                        "offset": offset,
                    },
                ).raise_for_status()
                samples.append((perf_counter() - start) * 1000)
                result = response.json()
                if result["total"] != 5000 or len(result["transactions"]) != 20:
                    raise RuntimeError("Unexpected fixture size")
            timings[offset] = round(median(samples[1:]), 2)
        print("Median search milliseconds", json.dumps(timings))

        def report(n):
            response = dashboard()
            data = response.json()
            if data["summary"]["balances"] != baseline["summary"]["balances"]:
                raise RuntimeError("Metadata changed posted balances")
            sizes = {}
            for key, values in [
                ("payments", data["payments"]),
                ("categories", data["summary"]["categories"]),
                ("bills", data["bills"]),
            ]:
                sizes[key] = [
                    len(values),
                    len(
                        json.dumps(
                            values, separators=(",", ":"), ensure_ascii=False
                        ).encode()
                    ),
                ]
            if (
                len(data["transactions"]) != 10
                or sizes["payments"][0] != n
                or sizes["categories"][0] != len(baseline["summary"]["categories"]) + n
                or sizes["bills"][0] != len(baseline["bills"]) + n
            ):
                raise RuntimeError("Unexpected metadata or preview count")
            print(
                "Additional records per group",
                n,
                "snapshot bytes",
                len(response.content),
                "counts and JSON bytes",
                json.dumps(sizes),
            )

        report(0)
        previous = 0
        for n in (100, 1000):
            with engine.begin() as db:
                ids = range(previous, n)
                db.execute(
                    text("""
                    UPDATE transactions SET category='Group ' || substr(id,7)
                    WHERE uid=:uid AND id IN
                    (SELECT 'stress' || i FROM generate_series(CAST(:first AS integer),CAST(:last AS integer)) i)
                """),
                    dict(uid=uid, first=previous, last=n - 1),
                )
                db.execute(
                    payments.insert(),
                    [
                        dict(
                            uid=uid,
                            id=f"payment{i}",
                            account=account,
                            recipient="Sample",
                            description="Pending",
                            amount=100,
                        )
                        for i in ids
                    ],
                )
                due = datetime.now(UTC).date() + timedelta(days=60)
                db.execute(
                    bills.insert(),
                    [
                        dict(
                            uid=uid,
                            id=f"bill{i}",
                            name="Monthly",
                            frequency="monthly",
                            amount=100,
                            due=datetime.combine(due, datetime.min.time(), tzinfo=UTC),
                            anchor=due.day,
                            category="Other",
                        )
                        for i in ids
                    ],
                )
            report(n)
            previous = n
