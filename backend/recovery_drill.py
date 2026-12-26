"""Round-trip two disposable databases. Never dump an existing user database."""

import os
import subprocess
from datetime import datetime, timedelta, timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from uuid import uuid4

import psycopg
from psycopg import sql


def expire(folder, now):
    removed = 0
    for path in folder.glob("finsight-*.dump"):
        if (
            path.is_file()
            and not path.is_symlink()
            and path.stat().st_mtime <= (now - timedelta(days=30)).timestamp()
        ):
            path.unlink()
            removed += 1
    return removed


def run():
    suffix = uuid4().hex
    source, restore = ("fs_src_" + suffix, "fs_dst_" + suffix)
    created = []
    with (
        psycopg.connect(dbname="postgres", autocommit=True) as admin,
        TemporaryDirectory() as tmp,
    ):
        try:
            for db in (source, restore):
                admin.execute(sql.SQL("CREATE DATABASE {}").format(sql.Identifier(db)))
                created.append(db)
            subprocess.run(
                ["alembic", "upgrade", "head"],
                env={**os.environ, "DATABASE_URL": "postgresql+psycopg:///" + source},
                check=True,
            )
            with psycopg.connect(dbname=source) as db:
                db.execute(
                    "INSERT INTO users(id,email,name,password_hash) VALUES ('sample','fixture@example.test','Fixture','disabled'), ('removed','removed@example.test','Erased','disabled')"
                )
                db.execute(
                    "INSERT INTO work_entries(uid,id,profile,kind,amount,label,posted) VALUES ('sample','one','business','receipt',12500,'Fixture',now())"
                )
            folder = Path(tmp)
            archive = folder / "finsight-drill.dump"
            subprocess.run(["pg_dump", "-Fc", "-f", str(archive), source], check=True)
            subprocess.run(
                ["pg_restore", "--exit-on-error", "-d", restore, str(archive)],
                check=True,
            )
            with psycopg.connect(dbname=restore) as db:
                # Replay a simulated post-backup erasure before inspecting restored data.
                db.execute("DELETE FROM users WHERE id='removed'")
                assert db.execute("SELECT id FROM users").fetchall() == [("sample",)]
                assert (
                    db.execute(
                        "SELECT sum(amount) FROM work_entries WHERE uid='sample'"
                    ).fetchone()[0]
                    == 12500
                )
            now = datetime.now(timezone.utc)
            assert expire(folder, now) == 0
            old = (now - timedelta(days=31)).timestamp()
            os.utime(archive, (old, old))
            assert expire(folder, now) == 1 and not archive.exists()
            print(
                "Restored 12500 paise, replayed synthetic erasure and expired aged archive."
            )
        finally:
            for name in created:
                admin.execute(sql.SQL("DROP DATABASE {}").format(sql.Identifier(name)))


if __name__ == "__main__":
    run()
