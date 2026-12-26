"""Round-trip two disposable databases. Never dump an existing user database."""

import os
import subprocess
from datetime import datetime, timedelta, timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from uuid import uuid4

import psycopg
from psycopg import sql

from app.retention import record_request
from backup import backup, expire, restore


def run():
    suffix = uuid4().hex
    source = "fs_src_" + suffix
    created = []
    with (
        psycopg.connect(dbname="postgres", autocommit=True) as admin,
        TemporaryDirectory() as tmp,
    ):
        try:
            for db in (source,):
                admin.execute(sql.SQL("CREATE DATABASE {}").format(sql.Identifier(db)))
                created.append(db)
            subprocess.run(
                ["alembic", "upgrade", "head"],
                env={**os.environ, "DATABASE_URL": "postgresql+psycopg:///" + source},
                check=True,
            )
            with psycopg.connect(dbname=source) as db:
                db.execute(
                    "INSERT INTO users(id,email,name,password_hash) VALUES ('sample','fixture@example.test','Fixture','disabled'), ('abcdef0123456789abcdef0123456789','removed@example.test','Erased','disabled')"
                )
                db.execute(
                    "INSERT INTO work_entries(uid,id,profile,kind,amount,label,posted) VALUES ('sample','one','business','receipt',12500,'Fixture',now())"
                )
                db.execute(
                    "INSERT INTO work_entries(uid,id,profile,kind,amount,label,posted) VALUES ('abcdef0123456789abcdef0123456789','two','business','receipt',700,'Deleted',now())"
                )
                db.execute(
                    "INSERT INTO sessions(uid,id,digest,expires) VALUES ('sample','old','stub',now())"
                )
            folder = Path(tmp) / "archives"
            folder.mkdir(mode=0o700)
            journal = Path(tmp) / "journal"
            journal.mkdir(mode=0o700)
            os.environ["ERASURE_DIR"] = str(journal)
            archive = backup(source, folder)
            record_request("abcdef0123456789abcdef0123456789")
            restored = restore(archive)
            created.append(restored)
            with psycopg.connect(dbname=restored) as db:
                assert db.execute("SELECT count(*) FROM sessions").fetchone() == (0,)
                assert db.execute("SELECT count(*) FROM work_entries").fetchone() == (
                    1,
                )
                assert db.execute("SELECT id FROM users").fetchall() == [("sample",)]
                assert (
                    db.execute(
                        "SELECT sum(amount) FROM work_entries WHERE uid='sample'"
                    ).fetchone()[0]
                    == 12500
                )
            now = datetime.now(timezone.utc)
            assert expire(folder, now, (journal / ".journal-id").read_text()) == 0
            old = (now - timedelta(days=31)).timestamp()
            os.utime(archive, (old, old))
            assert (
                expire(folder, now, (journal / ".journal-id").read_text()) == 1
                and not archive.exists()
            )
            print(
                "Restored 12500 paise, replayed synthetic erasure and expired aged archive."
            )
        finally:
            for name in created:
                admin.execute(sql.SQL("DROP DATABASE {}").format(sql.Identifier(name)))


if __name__ == "__main__":
    run()
