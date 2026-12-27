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
    from unittest.mock import patch

    from app import history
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

        def profile(label, linked):
            samples, elapsed = [], []
            reconcile = history.compact

            def timed(*args, **kwargs):
                start = perf_counter()
                result = reconcile(*args, **kwargs)
                samples.append((perf_counter() - start) * 1000)
                return result

            with patch.object(history, "compact", timed):
                for _ in range(6):
                    start = perf_counter()
                    response = client.get(
                        "snapshot?compact=true&paged=true&lean=true"
                    ).raise_for_status()
                    elapsed.append((perf_counter() - start) * 1000)
            data = response.json()
            reviews = len(data["payments"]) + sum(
                bool(b.get("pending_id")) for b in data["bills"]
            )
            if (
                reviews != linked
                or data["summary"]["balances"] != baseline["summary"]["balances"]
            ):
                raise RuntimeError("Review or balance mismatch")
            print(
                "Profile",
                label,
                "bills",
                len(data["bills"]),
                "reviews",
                reviews,
                "bytes",
                len(response.content),
                "reconcile ms",
                round(median(samples[1:]), 2),
                "snapshot ms",
                round(median(elapsed[1:]), 2),
            )

        profile("baseline", 0)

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
            profile("active", 0)
            with engine.begin() as db:
                db.execute(
                    text(
                        "UPDATE payments SET bill='bill' || substr(id,8), updated=now() WHERE uid=:uid"
                    ),
                    dict(uid=uid),
                )
            profile("linked", n)
            with engine.begin() as db:
                db.execute(
                    text("UPDATE payments SET bill=NULL, updated=now() WHERE uid=:uid"),
                    dict(uid=uid),
                )
            previous = n

        # Reuse the generated pending payments to settle the generated bills.
        # This fixture exists only inside the disposable database above.
        def paged():
            return client.get("snapshot?compact=true&paged=true").raise_for_status()

        active = paged()
        small = client.get(
            "snapshot?compact=true&paged=true&schedules=true"
        ).raise_for_status()
        view = small.json()
        assert len(view["bills"]) == 10 and view["schedule"]["total"] == 1001
        assert len(small.content) < len(active.content)
        print("Schedule bytes before/after", len(active.content), len(small.content))
        if len(active.json()["bills"]) != 1001 or active.json()["payments"]:
            raise RuntimeError("Active bills or pending payment paging changed")
        with engine.begin() as db:
            params = dict(uid=uid, account=account)
            db.execute(
                text("""
                INSERT INTO transactions(uid,id,account,kind,amount,description,merchant,
                    category,date,source,bill)
                SELECT uid, 'entry-' || id, :account, 'expense', amount, name, name,
                    category, now(), 'recurring', id
                FROM bills WHERE uid=:uid AND id LIKE 'bill%'
            """),
                params,
            )
            db.execute(
                text("""
                UPDATE payments SET status='successful', bill='bill' || substr(id,8),
                    entry='entry-bill' || substr(id,8), updated=now()
                WHERE uid=:uid AND id LIKE 'payment%'
            """),
                params,
            )
            db.execute(
                text(
                    "UPDATE bills SET status='paid' WHERE uid=:uid AND id LIKE 'bill%'"
                ),
                params,
            )
            db.execute(
                text(
                    "UPDATE accounts SET balance=balance-100000 WHERE uid=:uid AND id=:account"
                ),
                params,
            )
        legacy = dashboard()
        compact = paged()
        data = compact.json()
        if (
            len(data["bills"]) != 1
            or data["payments"]
            or data["summary"]["paid"]
            or data["summary"]["balances"] != legacy.json()["summary"]["balances"]
        ):
            raise RuntimeError("Completed schedule paging changed the ledger")
        last = (
            client.get(
                "history/payments",
                params=dict(
                    version=data["payment_version"], offset=980, bills_only=True
                ),
            )
            .raise_for_status()
            .json()
        )
        if last["total"] != 1000 or len(last["payments"]) != 20:
            raise RuntimeError("Missing completed schedules")
        print(
            "1000 active, completed legacy, completed paged bytes",
            len(active.content),
            len(legacy.content),
            len(compact.content),
        )
