"""Run the synthetic three-phone service against its own persistent database."""

import os
import tempfile
from pathlib import Path
from urllib.parse import urlsplit

from alembic import command
from alembic.config import Config
from sqlalchemy import text
from sqlalchemy.engine import make_url

from live_demo import seed


def configure():
    origin = os.environ["RENDER_EXTERNAL_URL"]
    parsed = urlsplit(origin)
    if (
        parsed.scheme != "https"
        or not parsed.hostname
        or parsed.netloc != parsed.hostname
        or parsed.path
        or parsed.query
        or parsed.fragment
    ):
        raise RuntimeError("Expected canonical external HTTPS origin")
    db = make_url(os.environ["DATABASE_URL"])
    if db.database != "fsphones_cloud" or db.drivername not in (
        "postgresql",
        "postgresql+psycopg",
    ):
        raise RuntimeError("Requires a dedicated fsphones_cloud Postgres database")
    web = Path(os.environ["WEB_DIR"]).resolve(strict=True)
    for file in ("main.dart.js", "index.html", "release.txt"):
        if not (web / file).is_file():
            raise RuntimeError("Missing connected demo build")
    passwords = {
        role: os.environ.pop(role.upper() + "_DEMO_PASSWORD")
        for role in ("personal", "merchant", "business")
    }
    if len(set(passwords.values())) != 3 or any(
        not 20 <= len(v) <= 100 for v in passwords.values()
    ):
        raise RuntimeError("Set three distinct generated demo credentials")
    os.environ.update(
        DATABASE_URL=db.set(drivername="postgresql+psycopg").render_as_string(
            hide_password=False
        ),
        WEB_ORIGIN=origin,
        COOKIE_SECURE="true",
        FINSIGHT_REGISTRATION="native",
        FINSIGHT_DEPLOYMENT="hosted",
        FINSIGHT_PHONES="1",
        FINSIGHT_DEMO_ADMINS="",
        FINSIGHT_PHONE_SANDBOX="1",
        FINSIGHT_ROOMS="1",
        FINSIGHT_COACH="embedded",
    )
    return passwords


def prepare(engine, passwords):
    with engine.connect() as conn:
        if conn.scalar(text("SELECT current_database()")) != "fsphones_cloud":
            raise RuntimeError("Unexpected target")
        conn.execute(text("SELECT pg_advisory_lock(81750042)"))
        try:
            if not conn.scalar(text("SELECT to_regclass('phone_demo.bootstrap')")):
                if conn.scalar(
                    text("SELECT count(*) FROM pg_tables WHERE schemaname='public'")
                ):
                    raise RuntimeError("Refusing to initialize an existing database")
                conn.execute(text("CREATE SCHEMA phone_demo"))
                conn.execute(
                    text(
                        "CREATE TABLE phone_demo.bootstrap (created timestamptz NOT NULL DEFAULT now())"
                    )
                )
            conn.execute(
                text("""CREATE TABLE IF NOT EXISTS phone_demo.invites(
                host text PRIMARY KEY,token text UNIQUE NOT NULL,expires timestamptz NOT NULL)""")
            )
            conn.execute(
                text("""CREATE TABLE IF NOT EXISTS phone_demo.members(
                host text NOT NULL,guest text UNIQUE,identity text PRIMARY KEY,label text NOT NULL)""")
            )
            conn.commit()
            command.upgrade(Config("alembic.ini"), "head")
            with conn.begin():
                conn.execute(
                    text(
                        "CREATE TABLE IF NOT EXISTS phone_demo.recovery(uid text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,token text NOT NULL)"
                    )
                )
                conn.execute(
                    text(
                        "CREATE TABLE IF NOT EXISTS phone_demo.gold_daily(day date PRIMARY KEY, as_of timestamptz NOT NULL, price bigint NOT NULL)"
                    )
                )
                conn.execute(
                    text("""CREATE TABLE IF NOT EXISTS phone_demo.factors(
                uid text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
                secret bytea NOT NULL,created timestamptz NOT NULL DEFAULT now(),
                enabled boolean NOT NULL DEFAULT false,last_step bigint NOT NULL DEFAULT -1)""")
                )
                conn.execute(
                    text("""CREATE TABLE IF NOT EXISTS phone_demo.trusted(
                uid text NOT NULL,sid text NOT NULL,label text NOT NULL,
                PRIMARY KEY(uid,sid), FOREIGN KEY(uid,sid) REFERENCES public.sessions(uid,id) ON DELETE CASCADE)""")
                )
                if not conn.scalar(text("SELECT count(*) FROM phone_demo.bootstrap")):
                    seed(conn, passwords)
                    conn.execute(
                        text("INSERT INTO phone_demo.bootstrap DEFAULT VALUES")
                    )
        finally:
            conn.rollback()
            conn.execute(text("SELECT pg_advisory_unlock(81750042)"))


def main():
    import uvicorn

    with tempfile.TemporaryDirectory() as journal:
        os.environ["ERASURE_DIR"] = journal
        passwords = configure()
        from app.database import engine

        prepare(engine, passwords)
        passwords.clear()
        uvicorn.run(
            "app.main:app",
            host="0.0.0.0",
            port=int(os.environ["PORT"]),
            access_log=False,
            proxy_headers=False,
        )


if __name__ == "__main__":
    main()
