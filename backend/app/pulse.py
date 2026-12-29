"""Private payment changes and centrally published mobile build identity."""

import os
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func

from .models import wallet
from .repository import Store

router = APIRouter()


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
        count=row.total if row else 0,
        profile=row.details["profile"] if row else None,
    )
