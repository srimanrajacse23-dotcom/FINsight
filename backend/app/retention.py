"""Owner erasure and replay for isolated restores. Journal outside PostgreSQL."""

import os
import re
from pathlib import Path

from sqlalchemy import String, literal

from .models import metadata, profiles, users


def erase_rows(db, uid):
    db.execute(
        profiles.update()
        .where(profiles.c.preferences["viewer"].astext == uid)
        .values(
            preferences=profiles.c.preferences.op("-")(
                literal("viewer", type_=String())
            )
        )
    )
    for table in reversed(metadata.sorted_tables):
        if "uid" in table.c:
            db.execute(table.delete().where(table.c.uid == uid))
    db.execute(users.delete().where(users.c.id == uid))


def journal_root():
    value = os.environ.get("ERASURE_DIR")
    if not value:
        raise RuntimeError("Set ERASURE_DIR to the independent erasure journal")
    folder = Path(value)
    if (
        not folder.is_absolute()
        or folder.is_symlink()
        or not folder.is_dir()
        or folder.stat().st_mode & 0o077
    ):
        raise RuntimeError("Erasure journal must be a private absolute directory")
    return folder


def record_request(uid):
    if not re.fullmatch(r"[a-f0-9]{32}", uid):
        raise ValueError("Invalid owner identifier")
    folder = journal_root()
    # A durable empty marker records the confirmed request without storing a name.
    fd = os.open(
        folder / (uid + ".erase"), os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600
    )
    try:
        os.fsync(fd)
    finally:
        os.close(fd)
    directory = os.open(folder, os.O_RDONLY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)


def replay(db):
    count = 0
    for marker in journal_root().glob("*.erase"):
        if (
            marker.is_symlink()
            or not marker.is_file()
            or not re.fullmatch(r"[a-f0-9]{32}", marker.stem)
        ):
            raise RuntimeError("Invalid erasure journal entry")
        erase_rows(db, marker.stem)
        count += 1
    return count
