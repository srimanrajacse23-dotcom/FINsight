"""Local archive rotation and restoration to a new, isolated database."""

import argparse
import os
import re
import subprocess
from datetime import datetime, timedelta, timezone
from pathlib import Path
from uuid import uuid4

import psycopg
from psycopg import sql
from sqlalchemy import create_engine

from app.retention import journal_root, replay


def expire(folder, now, identity):
    if not re.fullmatch(r"[a-f0-9]{32}", identity):
        raise RuntimeError("Invalid journal identifier")
    removed = 0
    for path in folder.glob(f"finsight-{identity}-*.dump"):
        if (
            path.is_file()
            and not path.is_symlink()
            and path.stat().st_mtime <= (now - timedelta(days=30)).timestamp()
        ):
            path.unlink()
            removed += 1
    return removed


def backup(source, folder):
    journal = journal_root().resolve()
    if (
        not folder.is_absolute()
        or not folder.is_dir()
        or folder.is_symlink()
        or folder.stat().st_mode & 0o077
        or journal.is_relative_to(folder.resolve())
        or folder.resolve().is_relative_to(journal)
    ):
        raise RuntimeError(
            "Use a dedicated private backup directory separate from the journal"
        )
    if not source.replace("_", "").isalnum():
        raise ValueError("Expected plain database name")
    now = datetime.now(timezone.utc)
    identity = journal / ".journal-id"
    if not identity.exists():
        with identity.open("x") as file:
            file.write(uuid4().hex)
    key = identity.read_text()
    if not re.fullmatch(r"[a-f0-9]{32}", key):
        raise RuntimeError("Invalid journal identifier")
    archive = folder / f"finsight-{key}-{now:%Y%m%dT%H%M%SZ}-{uuid4().hex}.dump"
    part = archive.with_suffix(".partial")
    try:
        with part.open("xb") as stream:
            subprocess.run(
                ["pg_dump", "-Fc", "--no-owner", source], stdout=stream, check=True
            )
            stream.flush()
            os.fsync(stream.fileno())
        subprocess.run(
            ["pg_restore", "--list", str(part)], stdout=subprocess.DEVNULL, check=True
        )
        part.rename(archive)
    finally:
        part.unlink(missing_ok=True)
    expire(folder, now, key)
    return archive


def restore(archive):
    identity = (journal_root() / ".journal-id").read_text()
    if not re.fullmatch(r"[a-f0-9]{32}", identity) or not archive.name.startswith(
        f"finsight-{identity}-"
    ):
        raise RuntimeError("Missing or incorrect erasure journal")
    target = "fs_restore_" + uuid4().hex
    with psycopg.connect(dbname="postgres", autocommit=True) as admin:
        admin.execute(sql.SQL("CREATE DATABASE {}").format(sql.Identifier(target)))
        try:
            subprocess.run(
                [
                    "pg_restore",
                    "--exit-on-error",
                    "--no-owner",
                    "--no-acl",
                    "-d",
                    target,
                    str(archive),
                ],
                check=True,
            )
            engine = create_engine("postgresql+psycopg:///" + target)
            try:
                with engine.begin() as db:
                    replay(db)
                    from app.models import sessions

                    db.execute(sessions.delete())
                    # A restored copy must never reactivate consumed codes or invitations.
                    for table in ("phone_demo.recovery", "phone_demo.invites"):
                        if db.exec_driver_sql(
                            "SELECT to_regclass(%s)", (table,)
                        ).scalar():
                            db.exec_driver_sql("DELETE FROM " + table)
            finally:
                engine.dispose()
        except BaseException:
            admin.execute(sql.SQL("DROP DATABASE {}").format(sql.Identifier(target)))
            raise
    return target


if __name__ == "__main__":
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="operation", required=True)
    save = sub.add_parser("backup")
    save.add_argument("database")
    save.add_argument("directory", type=Path)
    load = sub.add_parser("restore")
    load.add_argument("archive", type=Path)
    args = parser.parse_args()
    print(
        backup(args.database, args.directory)
        if args.operation == "backup"
        else restore(args.archive)
    )
