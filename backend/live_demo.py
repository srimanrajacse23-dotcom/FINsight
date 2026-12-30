"""One disposable database for a private multi-phone demonstration."""

import argparse
import ipaddress
import json
import os
import secrets
import signal
import sys
import tempfile
import uuid
from pathlib import Path
from types import SimpleNamespace

import psycopg
import uvicorn
from alembic import command
from alembic.config import Config
from psycopg import sql
from sqlalchemy import text
from sqlalchemy.orm import Session


def seed(engine, passwords=None):
    from app.auth import hasher, new_id
    from app.demo import SeedStore
    from app.demo_scope import create
    from app.models import metadata, users
    from app.simulation import populate
    from app.wallet import Contact, Receive, contact, receive

    people = []
    with Session(engine) as db, db.begin():
        if not db.scalar(
            text("SELECT current_database() LIKE 'fsphones%'")
        ) or db.scalar(text("SELECT count(*) FROM public.users")):
            raise RuntimeError("Requires an empty disposable phone database")
        for role, name, trend in [
            ("personal", "Ananya · Demo", "Seasonal"),
            ("merchant", "Juniper Store · Demo", "Growth"),
            ("business", "Studio Nine · Demo", "Declining"),
        ]:
            uid = create(db, new_id())
            store = SeedStore(SimpleNamespace(id=uid), db)
            populate(store, trend=trend)
            email = role + "@example.com"
            password = (
                passwords[role] if passwords is not None else secrets.token_urlsafe(12)
            )
            db.execute(
                users.update()
                .where(users.c.id == uid)
                .values(name=name, email=email, password_hash=hasher.hash(password))
            )
            for table in metadata.sorted_tables:
                cols = ", ".join('"' + col.name + '"' for col in table.c)
                db.execute(
                    text(
                        f'INSERT INTO public."{table.name}" ({cols}) SELECT {cols} FROM "{table.name}"'
                    )
                )
            db.execute(text("SET LOCAL search_path TO public"))
            people.append(dict(email=email, password=password, uid=uid, name=name))
        for person in people:
            store = SeedStore(SimpleNamespace(id=person["uid"]), db)
            account = db.scalar(
                text(
                    "SELECT id FROM accounts WHERE uid=:uid AND kind='bank' ORDER BY balance DESC LIMIT 1"
                ),
                {"uid": store.uid},
            )
            person["handle"] = receive(
                Receive(profile="personal", account=account, note="Demo transfer"),
                store,
            )["handle"]
        for person in people:
            store = SeedStore(SimpleNamespace(id=person["uid"]), db)
            for peer in people:
                if peer != person:
                    contact(
                        Contact(
                            handle=peer["handle"],
                            label=peer["name"],
                            action="favourite",
                        ),
                        store,
                    )
    return people


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8460)
    parser.add_argument("--tls", nargs=2, required=True)
    parser.add_argument("--web-dir", default="../build/phones")
    args = parser.parse_args()
    host = ipaddress.IPv4Address(args.host)
    if not (
        host.is_loopback
        or any(
            host in ipaddress.ip_network(c)
            for c in ["192.168.0.0/16", "172.16.0.0/12", "10.0.0.0/8"]
        )
    ):
        parser.error("Select a private Wi-Fi IPv4 address")
    if not (Path(args.web_dir) / "index.html").is_file():
        parser.error("Build the phone demo first")
    name = "fsphones" + uuid.uuid4().hex
    origin = f"https://{host}:{args.port}"
    os.umask(0o077)
    with (
        tempfile.TemporaryDirectory() as tmp,
        psycopg.connect(dbname="postgres", autocommit=True) as admin,
    ):
        if not admin.info.host.startswith("/"):
            raise RuntimeError("Use a local PostgreSQL Unix socket")
        os.environ.update(
            DATABASE_URL="postgresql+psycopg:///" + name,
            JWT_SECRET=secrets.token_hex(40),
            POLICY_SECRET=secrets.token_hex(40),
            WEB_DIR=args.web_dir,
            WEB_ORIGIN=origin,
            COOKIE_SECURE="true",
            ERASURE_DIR=tmp,
            FINSIGHT_REGISTRATION="closed",
            FINSIGHT_DEPLOYMENT="hosted",
            FINSIGHT_PHONES="1",
            FINSIGHT_DEMO_ADMINS="",
            OLLAMA_MODEL="finsight-unavailable:qa",
        )
        admin.execute(sql.SQL("CREATE DATABASE {}").format(sql.Identifier(name)))
        try:
            signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
            command.upgrade(Config("alembic.ini"), "head")
            from app.database import engine
            from app.main import app

            credentials = Path(tmp) / "accounts.json"
            credentials.write_text(json.dumps(seed(engine), indent=2))
            print(f"Open {origin} · Temporary sign-in file {credentials}", flush=True)
            uvicorn.run(
                app,
                host=str(host),
                port=args.port,
                ssl_certfile=args.tls[0],
                ssl_keyfile=args.tls[1],
                access_log=False,
                proxy_headers=False,
            )
        finally:
            admin.execute(
                sql.SQL("DROP DATABASE {} WITH (FORCE)").format(sql.Identifier(name))
            )


if __name__ == "__main__":
    main()
