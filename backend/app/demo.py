"""Local and showcase demo control. The administrator row lock covers the entire build."""

from types import SimpleNamespace

from fastapi import APIRouter, Depends, HTTPException, Request

from .auth import current
from .database import database
from .demo_scope import clear, create, state
from .repository import Store
from .simulation import populate

router = APIRouter(prefix="/demo")


class SeedStore(Store):
    def save(self, result):
        # Existing domain commands participate in the single outer transaction.
        return result


@router.post("/start")
def start(user=Depends(current), db=Depends(database)):
    existing = state(db, user.id)
    if existing is None:
        raise HTTPException(403, "Demo administrator required")
    if existing:
        return existing
    generation = create(db, user.id)
    populate(SeedStore(SimpleNamespace(id=generation), db))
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
