"""Run beside a managed PostgreSQL installation with a separate private volume."""

import argparse
import fcntl
import hashlib
import json
import os
import time
from datetime import datetime, timezone
from pathlib import Path

import psycopg
from psycopg import sql

from backup import backup, journal_root, restore


def checksum(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def stamp():
    return datetime.now(timezone.utc).timestamp()


def location(folder, source):
    if not (
        source.replace("_", "").isalnum()
        and folder.is_absolute()
        and folder.is_dir()
        and not folder.is_symlink()
        and not folder.stat().st_mode & 0o077
    ):
        raise ValueError("Use a dedicated absolute private directory and database name")
    return folder / ("verified-" + source + ".json")


def healthy(folder, source, max_age=108000):
    try:
        report = json.loads(location(folder, source).read_text())
        archive = folder / report["archive"]
        identity = (journal_root() / ".journal-id").read_text()
        return (
            archive.parent == folder
            and not archive.is_symlink()
            and archive.name.startswith(f"finsight-{identity}-")
            and 0 <= stamp() - report["verified"] < max_age
            and checksum(archive) == report["sha256"]
        )
    except (KeyError, TypeError, OSError, ValueError):
        return False


def rehearse(archive):
    target = restore(archive)
    try:
        with psycopg.connect(dbname=target) as db:
            if db.execute("select version_num from alembic_version").fetchall() != [
                ("1220",)
            ]:
                raise RuntimeError("Unexpected restored revision")
            db.execute("SELECT uid FROM profiles LIMIT 1")
            for table in ("sessions", "phone_demo.recovery", "phone_demo.invites"):
                if db.execute("SELECT to_regclass(%s)", (table,)).fetchone()[0]:
                    if db.execute(
                        sql.SQL("SELECT 1 FROM {} LIMIT 1").format(
                            sql.Identifier(*table.split("."))
                        )
                    ).fetchone():
                        raise RuntimeError("Credentials survived restore")
    finally:
        with psycopg.connect(dbname="postgres", autocommit=True) as admin:
            admin.execute(sql.SQL("DROP DATABASE {}").format(sql.Identifier(target)))


def maintain(folder, source):
    report = location(folder, source)
    with (folder / ".maintenance.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if healthy(folder, source, 86400):
            return
        archive = backup(source, folder)
        digest = checksum(archive)
        rehearse(archive)
        if digest != checksum(archive):
            raise RuntimeError("Archive changed")
        tmp = report.with_suffix(".partial")
        tmp.write_text(
            json.dumps(dict(archive=archive.name, sha256=digest, verified=stamp()))
        )
        tmp.replace(report)


if __name__ == "__main__":
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["run", "watch", "status"])
    parser.add_argument("database")
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    while True:
        try:
            if args.mode != "status":
                maintain(args.directory, args.database)
            ok = healthy(args.directory, args.database)
        except Exception as error:
            print("Backup verification failed:", type(error).__name__, flush=True)
            ok = False
        print("Restore verified" if ok else "Backup needs attention", flush=True)
        if args.mode != "watch":
            raise SystemExit(0 if ok else 1)
        time.sleep(3600)
