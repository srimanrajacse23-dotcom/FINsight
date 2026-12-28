"""Local and showcase demo control. The administrator row lock covers the entire build."""

from types import SimpleNamespace
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Request

from .auth import current
from .database import database
from .demo_scope import clear, create, state
from .repository import Store
from .schemas import Input
from .simulation import populate

router = APIRouter(prefix="/demo")


class SeedStore(Store):
    def save(self, result):
        # Existing domain commands participate in the single outer transaction.
        return result


class Scenario(Input):
    months: Literal[3, 6, 12] = 6
    pace: Literal["Balanced", "Conservative", "High spending"] = "Balanced"
    trend: Literal["Growth", "Seasonal", "Declining"] = "Seasonal"
    reset: Literal[True, False] = False


@router.post("/start")
def start(
    request: Request,
    options: Scenario = Scenario(),
    user=Depends(current),
    db=Depends(database),
):
    existing = state(db, user.id)
    if existing is None:
        raise HTTPException(403, "Demo administrator required")
    if options.reset:
        clear(db, user.id, request.headers.get("x-finsight-demo"))
    elif existing:
        return existing
    generation = create(db, user.id)
    populate(
        SeedStore(SimpleNamespace(id=generation), db),
        options.months,
        options.pace,
        options.trend,
    )
    db.commit()
    return {"generation": generation}


@router.post("/clear")
def remove(request: Request, user=Depends(current), db=Depends(database)):
    existing = state(db, user.id)
    if existing is None:
        raise HTTPException(403, "Demo administrator required")
    if existing:
        clear(db, user.id, request.headers.get("x-finsight-demo"))
        db.commit()
    return {}


@router.get("/summary")
def summary(request: Request, s: Store = Depends()):
    from sqlalchemy import func, select, text

    from . import models as m
    from .wallet import lookup

    if not request.headers.get("x-finsight-demo") or not s.db.scalar(
        text("select current_schema()")
    ).startswith("fin_demo_"):
        raise HTTPException(403, "Simulation required")
    work = dict(
        s.db.execute(
            select(m.work_entries.c.profile, func.count())
            .where(m.work_entries.c.uid == s.uid)
            .group_by(m.work_entries.c.profile)
        ).all()
    )
    t = m.transactions.c
    count, first, last = s.db.execute(
        select(func.count(), func.min(t.date), func.max(t.date)).where(
            t.uid == s.uid, t.status == "posted"
        )
    ).one()
    code = s.db.scalar(
        select(m.wallet.c.details["handle"].astext).where(
            m.wallet.c.uid == s.uid,
            m.wallet.c.kind == "contact",
            m.wallet.c.details["label"].astext == "Kiran",
        )
    )
    if code:
        try:
            lookup(s, code)
        except HTTPException:
            code = None
    return dict(counts={"personal": count, **work}, first=first, last=last, handle=code)
