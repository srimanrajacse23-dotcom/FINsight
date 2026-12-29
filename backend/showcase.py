"""Local-only, disposable demonstration. Run from the backend folder."""

import argparse
import json
import os
import secrets
import signal
import sys
import uuid
from datetime import datetime
from pathlib import Path
from tempfile import TemporaryDirectory

import psycopg
import uvicorn
from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from psycopg import sql


def seed(app, extra, history=False, reviews=False):
    from app.database import engine
    from app.ledger import shift, zone
    from app.models import accounts, transactions

    creds = dict(email="demo@example.com", password=secrets.token_urlsafe(18))
    c = TestClient(
        app,
        base_url=os.getenv("WEB_ORIGIN", "http://127.0.0.1") + "/api/v1/",
        headers={"x-client": "native"},
    )

    def post(path, **values):
        response = c.post(path, json=values)
        response.raise_for_status()
        return response.json()

    # Seed the disposable beta before any network listener exists.
    from unittest.mock import patch

    with patch.dict(os.environ, FINSIGHT_REGISTRATION="open"):
        uid = post("auth/register", **creds, name="Demo")["id"]
    os.environ["FINSIGHT_DEMO_ADMINS"] = uid
    c.headers["authorization"] = "Bearer " + post("auth/login", **creds)["access"]
    a = post("accounts", name="Daily account", opening=0)["id"]
    today = datetime.now(zone)
    first = today.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    rows = []
    balance = 0
    for i in range(20, -1, -1):
        for d, value, category, label in [
            (1, 50000, "Salary", "Studio"),
            (1, 14000, "Housing", "Rent"),
            (8, 2000, "Food & Dining", "Cafe"),
            (14, 1500, "Transport", "Metro"),
            (19, 750, "Entertainment", "Cinema"),
            (22, 1500, "Shopping", "Books"),
            (28, 2000 + i * 100, "Food & Dining", "Market"),
        ]:
            day = shift(first, -i, d)
            if day > today:
                continue
            income = category == "Salary"
            rows.append(
                dict(
                    uid=uid,
                    account=a,
                    id=f"sample{i}_{d}_{value}",
                    date=day,
                    kind="income" if income else "expense",
                    amount=value * 100,
                    category=category,
                    merchant=label,
                    description=label,
                    source="manual",
                )
            )
            balance += value * 100 if income else -value * 100
    for i in range(extra):
        rows.append(
            dict(
                uid=uid,
                account=a,
                id=f"stress{i}",
                date=shift(first, -24, 1),
                kind="income" if i % 2 else "expense",
                amount=100,
                category="Other",
                merchant="Archive",
                description="Archive",
                source="manual",
            )
        )
    with engine.begin() as db:
        db.execute(transactions.insert(), rows)
        db.execute(
            accounts.update().where(accounts.c.uid == uid).values(balance=balance)
        )
    post(
        "budgets", amount=2700000, allocations={"Shopping": 400000, "Housing": 1500000}
    )
    post("bills", name="Phone", amount=100000, due=shift(first, 0, 28).isoformat())
    post(
        "goals", name="Laptop", target=6000000, deadline=shift(first, 5, 1).isoformat()
    )
    for profile, kind, label, amount in [
        ("business", "receipt", "Wholesale", 71000),
        ("freelancer", "receipt", "Studio", 52000),
        ("merchant", "sale", "Counter", 33000),
    ]:
        post(
            f"work/{profile}/entries",
            id="seed" + profile,
            day=first.date().isoformat(),
            kind=kind,
            label=label,
            amount=amount,
        )
        post(f"work/{profile}/target", amount=90000)
    if history:
        for i in range(41):
            bill = post(
                "bills",
                name=f"Archive bill {i + 1:02}",
                amount=100,
                due=shift(first, -i - 1, 1).isoformat(),
            )
            post(f"bills/{bill['id']}/pay", account=a, id=f"paid{i}")
        post(
            "payments",
            id="review",
            account=a,
            amount=150,
            recipient="Sample",
            description="Pending review",
        )
    if reviews:
        for i in range(20):
            bill = post(
                "bills",
                name=f"Service {i + 1:02}",
                amount=100,
                due=shift(first, 0, i + 1).isoformat(),
            )
            post(
                "payments",
                id=f"pending{i}",
                account=a,
                amount=100,
                recipient=bill["name"],
                description="Scheduled review",
                bill=bill["id"],
            )
    post("auth/logout")
    print(
        f"Seeded {len(rows)} Personal transactions and three work profiles.", flush=True
    )
    return creds


def main():
    # Uvicorn replays SIGTERM after graceful shutdown. Unwind our cleanup scopes.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--large", action="store_true", help="Add 5,000 balanced older entries"
    )
    parser.add_argument(
        "--measure",
        action="store_true",
        help="Measure deep search and metadata on disposable fixtures, then exit",
    )
    parser.add_argument(
        "--history",
        action="store_true",
        help="Add 41 completed bills and one pending review",
    )
    parser.add_argument(
        "--reviews",
        action="store_true",
        help="Add 20 active bills with pending reviews",
    )
    parser.add_argument("--port", type=int, default=8039)
    parser.add_argument(
        "--proxy-port", type=int, help="Use hosted controls behind a local HTTPS proxy"
    )
    parser.add_argument("--web-dir", default="../build/connected")
    parser.add_argument(
        "--tls",
        nargs=2,
        metavar=("CERT", "KEY"),
        help="Serve disposable hosted HTTPS directly on loopback",
    )
    args = parser.parse_args()
    if args.tls and args.proxy_port:
        parser.error("Choose direct TLS or proxy mode")
    secure = bool(args.tls or args.proxy_port)
    if args.proxy_port is not None and not 1024 <= args.proxy_port <= 65535:
        parser.error("Choose an unprivileged HTTPS port")

    name = "fs_show_" + uuid.uuid4().hex
    if not args.measure and not (Path(args.web_dir) / "index.html").is_file():
        raise SystemExit("Build connected web first")
    with (
        TemporaryDirectory() as tmp,
        psycopg.connect(dbname="postgres", autocommit=True) as admin,
    ):
        origin = f"http://127.0.0.1:{args.port}"
        if secure:
            origin = f"https://127.0.0.1:{args.proxy_port or args.port}"
        os.environ.update(
            DATABASE_URL="postgresql+psycopg:///" + name,
            JWT_SECRET=secrets.token_hex(40),
            POLICY_SECRET=secrets.token_hex(40),
            WEB_DIR="" if args.measure else args.web_dir,
            WEB_ORIGIN=origin,
            COOKIE_SECURE="true" if secure else "false",
            ERASURE_DIR=tmp,
            FINSIGHT_REGISTRATION="closed",
            FINSIGHT_DEPLOYMENT="hosted" if secure else "showcase",
            OLLAMA_MODEL="finsight-unavailable:qa",
        )
        admin.execute(sql.SQL("CREATE DATABASE {}").format(sql.Identifier(name)))
        try:
            command.upgrade(Config("alembic.ini"), "head")
            from app.database import engine
            from app.main import app

            if args.measure:
                from measure_history import measure

                try:
                    measure(app, engine, seed(app, 5000))
                finally:
                    engine.dispose()
                return
            login = Path(tmp) / "login.json"
            login.write_text(
                json.dumps(
                    seed(app, 5000 if args.large else 0, args.history, args.reviews)
                )
            )
            print(f"Open {origin} · Temporary sign-in file {login}", flush=True)
            tls = (
                dict(ssl_certfile=args.tls[0], ssl_keyfile=args.tls[1])
                if args.tls
                else {}
            )
            uvicorn.run(app, host="127.0.0.1", port=args.port, access_log=False, **tls)
            engine.dispose()
        finally:
            admin.execute(
                sql.SQL("DROP DATABASE {} WITH (FORCE)").format(sql.Identifier(name))
            )


if __name__ == "__main__":
    main()
