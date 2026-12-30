"""Personal preferences, draft sync and projection of saved gold prices."""

from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import StrictBool
from sqlalchemy import text
from sqlalchemy.dialects.postgresql import insert

from . import ledger, schemas
from . import models as m
from .demo_scope import room_enabled
from .repository import Store, require
from .work import change, preferences

router = APIRouter(prefix="/continuity")


class Renewal(schemas.Input):
    enabled: StrictBool


class Draft(schemas.Entry):
    kind: Literal["income", "expense"]
    id: schemas.Key


def renew(s):
    """Run on session issue. Do not overwrite existing or archived months."""
    if not preferences(s, s.uid).get("renewBudget"):
        return
    start, end = ledger.period()
    budgets = m.budgets
    if s.rows(budgets, budgets.c.start == start):
        return
    prior = s.rows(budgets, budgets.c.start < start)
    if not prior:
        return
    previous = max(prior, key=lambda b: (b.start, b.created))
    if previous.status != "active":
        return
    from .auth import new_id

    key = new_id()
    statement = insert(budgets).values(
        uid=s.uid,
        id=key,
        name=previous.name,
        amount=previous.amount,
        start=start,
        end=end,
    )
    if not s.db.execute(
        statement.on_conflict_do_nothing().returning(budgets.c.id)
    ).scalar():
        return
    for item in s.rows(m.categories, m.categories.c.budget == previous.id):
        s.add(m.categories, budget=key, name=item.name, amount=item.amount)


@router.get("")
def load(s: Store = Depends()):
    prefs = preferences(s, s.uid)
    return {
        "renew": prefs.get("renewBudget", False),
        "drafts": list(prefs.get("drafts", {}).values()),
    }


@router.post("/renew")
def renewal(body: Renewal, s: Store = Depends()):
    return change(s, s.uid, renewBudget=body.enabled)


@router.post("/drafts")
def save(body: Draft, s: Store = Depends()):
    require(body.expense is None and body.destination is None)
    s.active(m.accounts, body.account)
    require(body.date.year >= 1900 and body.date <= ledger.now())
    drafts = dict(preferences(s, s.uid).get("drafts", {}))
    data = body.model_dump(mode="json")
    require(not s.one(m.transactions, body.id, True), "Already posted")
    if body.id in drafts:
        require(drafts[body.id] == data, "Draft changed")
        return {"ok": True}
    require(len(drafts) < 20, "Review existing drafts before adding another")
    drafts[body.id] = data
    return change(s, s.uid, drafts=drafts)


@router.delete("/drafts/{key}")
def discard(key: schemas.Key, s: Store = Depends()):
    drafts = dict(preferences(s, s.uid).get("drafts", {}))
    drafts.pop(key, None)
    return change(s, s.uid, drafts=drafts)


@router.get("/gold")
def prices(s: Store = Depends()):
    c = m.plans.c
    rows = s.db.execute(
        s.query(m.plans)
        .where(c.profile == "personal", c.kind.in_(["buy", "sell", "price"]))
        .order_by(c.sequence.desc())
        .limit(365)
    ).mappings()
    observed = (
        [
            dict(time=r.as_of, price=r.price, kind="Gold API · observed")
            for r in s.db.execute(
                text(
                    "SELECT as_of,price FROM phone_demo.gold_daily ORDER BY day DESC LIMIT 365"
                )
            )
        ]
        if room_enabled()
        else []
    )
    return {
        "prices": observed
        + [
            {"time": r.created, "price": r.details["price"], "kind": r.kind}
            for r in rows
        ]
    }
