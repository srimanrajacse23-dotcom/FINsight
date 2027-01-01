"""Private payment changes and centrally published mobile build identity."""

import os
import re
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select

from .models import sessions, users, wallet
from .repository import Store

router = APIRouter()
ANDROID_BUILD = 13
ANDROID_VERSION = "1.11.0"


def published_hash():
    digest = os.getenv(f"FINSIGHT_APK_{ANDROID_BUILD}_SHA256", "")
    return digest if re.fullmatch("[a-f0-9]{64}", digest) else None


@router.get("/release")
def release():
    if os.getenv("FINSIGHT_PHONES") != "1":
        raise HTTPException(404)
    commit = os.getenv("RENDER_GIT_COMMIT", "")
    return {
        "androidBuild": ANDROID_BUILD,
        "androidVersion": ANDROID_VERSION,
        "apkSha256": published_hash(),
        "commit": commit
        if len(commit) == 40 and all(x in "0123456789abcdef" for x in commit)
        else None,
    }


@router.get("/pulse")
def pulse(s: Store = Depends()):
    if os.getenv("FINSIGHT_PHONES") != "1":
        raise HTTPException(404)
    marker = Path(os.environ["WEB_DIR"]) / "release.txt"
    received = (
        s.query(wallet)
        .where(wallet.c.kind == "received")
        .add_columns(func.count().over().label("total"))
        .order_by(wallet.c.created.desc(), wallet.c.id)
        .limit(1)
    )
    row = s.db.execute(received).mappings().first()
    return dict(
        build=marker.read_text().strip() if marker.exists() else "",
        revision=s.db.scalar(
            select(users.c.updated).where(users.c.id == s.uid)
        ).isoformat(),
        lastLogin=s.db.scalar(
            select(func.max(sessions.c.created)).where(sessions.c.uid == s.uid)
        ),
        androidBuild=ANDROID_BUILD,
        androidVersion=ANDROID_VERSION,
        apkSha256=published_hash(),
        count=row.total if row else 0,
        profile=row.details["profile"] if row else None,
    )
