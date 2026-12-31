"""Scoped, revocable work assignments in the current workspace only."""

from types import SimpleNamespace
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import Field
from sqlalchemy import select

from . import desk, planner, studio, work
from .auth import new_id, now
from .models import profiles, users
from .repository import Store, require
from .schemas import Amount, Input, Key, Name

router = APIRouter(prefix="/team")
roles = {
    "business": "Request reviewer",
    "merchant": "Cashier",
    "freelancer": "Timekeeper",
}


class Grant(Input):
    member: Key
    label: Name
    item: Key | None = None
    price: Amount | None = None
    rate: int = Field(default=0, ge=0, le=100, strict=True)


class Command(Input):
    owner: Key
    grant: Key
    revision: int = Field(ge=0, strict=True)
    action: Literal["approve", "decline", "sale", "time", "revoke"]
    request: Key | None = None
    amount: int | None = Field(default=None, ge=1, le=1440, strict=True)
    customer: Name | None = None


def choices(s, p):
    if p == "business":
        return []
    items = studio.project(planner.records(s, p))["items"]
    return [
        dict(id=k, name=v["name"])
        for k, v in items.items()
        if p == "freelancer" or "units" in v
    ]


def team(s, p):
    return work.preferences(s, p).get("team", {})


def history(s, p):
    return work.preferences(s, p).get("teamLog", [])


def log(s, p, group, title, g, **extra):
    entry = dict(
        at=now().isoformat(), title=title, role=roles[p], label=g["label"], **extra
    )
    return work.change(s, p, team=group, teamLog=[entry, *history(s, p)[:99]])


@router.get("/{p}")
def overview(p: work.Profile, s: Store = Depends()):
    assignments = []
    for r in s.db.execute(
        select(profiles.c.uid, profiles.c.preferences, users.c.name)
        .join(users, profiles.c.uid == users.c.id)
        .where(
            profiles.c.kind == p,
            users.c.status == "active",
            profiles.c.preferences["team"][s.uid].is_not(None),
        )
    ).mappings():
        g = r.preferences["team"][s.uid]
        pending = []
        if p == "business":
            for row in r.preferences.get("desk", {}).get("rows", []):
                if row["status"] == "Pending" and row["kind"] in desk.approval:
                    pending.append(
                        dict(
                            id=row["id"],
                            kind=row["kind"],
                            name=row["values"][0],
                            details=row["values"][1:]
                            if row["kind"] == "Leave requests"
                            else [],
                            total=row["metrics"].get("Order total"),
                        )
                    )
        assignments.append(dict(owner=r.uid, name=r.name, grant=g, pending=pending))
    return dict(
        member=s.uid,
        role=roles[p],
        choices=choices(s, p),
        grants=list(team(s, p).values()),
        assignments=assignments,
        events=history(s, p),
        rewards=work.preferences(s, p).get("teamRewards", {}),
    )


def locked(s, uid):
    require(
        s.db.scalar(
            select(users.c.id)
            .where(users.c.id == uid, users.c.status == "active")
            .with_for_update()
        ),
        "Workspace unavailable",
    )
    return desk.LinkedStore(SimpleNamespace(id=uid), s.db)


@router.post("/{p}/grant")
def assign(p: work.Profile, b: Grant, s: Store = Depends()):
    owner = locked(s, s.uid)
    require(
        b.member != s.uid
        and s.db.scalar(
            select(users.c.id).where(users.c.id == b.member, users.c.status == "active")
        ),
        "Use a teammate ID from this workspace",
    )
    group = team(owner, p).copy()
    require(
        len(group) < 20 and b.member not in group, "Revoke an existing assignment first"
    )
    require(
        (p == "merchant") == bool(b.price) and (p == "merchant" or not b.rate),
        "Check role fields",
    )
    item = next((v for v in choices(owner, p) if v["id"] == b.item), None)
    require((p == "business" and not b.item) or item, "Select an available item")
    g = dict(
        **b.model_dump(),
        id=new_id(),
        revision=0,
        product=item["name"] if item else None,
    )
    group[b.member] = g
    return log(s, p, group, "Granted", g)


@router.post("/{p}/act")
def act(p: work.Profile, b: Command, s: Store = Depends()):
    owner = locked(s, b.owner)
    target = Store(SimpleNamespace(id=b.owner), s.db)
    group = team(owner, p).copy()
    if b.action == "revoke":
        require(s.uid == b.owner, "Only the owner can revoke access")
        g = next((v for v in group.values() if v["id"] == b.grant), None)
        require(g, "Already revoked")
        del group[g["member"]]
        return log(target, p, group, "Revoked", g)
    g = group.get(s.uid)
    require(
        g and g["id"] == b.grant and g["revision"] == b.revision,
        "Assignment changed. Refresh and check the latest activity.",
    )
    key = new_id()
    details = {}
    if p == "business":
        d = desk.records(owner, p)
        row = next((r for r in d["rows"] if r["id"] == b.request), None)
        require(
            b.action in ("approve", "decline") and row and row["kind"] in desk.approval,
            "Choose a pending request",
        )
        desk.edit(
            p,
            desk.Edit(
                kind=row["kind"], version=d["version"], action=b.action, key=b.request
            ),
            owner,
        )
        details = dict(
            record=b.request, description=row["kind"] + " · " + row["values"][0]
        )
    elif p == "merchant":
        require(
            b.action == "sale"
            and b.amount
            and b.amount <= 100
            and g["price"] * b.amount <= 999999999999,
            "Enter 1–100 units within sale limits",
        )
        total = b.amount * g["price"]
        planner.record(
            p,
            planner.Movement(
                id=key, kind="sale", parent=g["item"], units=b.amount, price=g["price"]
            ),
            owner,
        )
        details = dict(
            record=key, description=f"{g['product']} × {b.amount}", total=total
        )
        if b.customer:
            require(g["rate"] > 0, "Rewards disabled")
            rewards = work.preferences(owner, p).get("teamRewards", {}).copy()
            customer = b.customer.strip().casefold()
            require(customer in rewards or len(rewards) < 200, "Reward register full")
            points = total * g["rate"] // 10000
            rewards[customer] = rewards.get(customer, 0) + points
            work.change(owner, p, teamRewards=rewards)
            details.update(points=points, customer=customer)
    else:
        require(b.action == "time" and b.amount, "Enter minutes")
        studio.record(
            p,
            studio.Command(
                id=key,
                kind="time",
                parent=g["item"],
                minutes=b.amount,
                day=studio.today(),
                billable=True,
            ),
            owner,
        )
        details = dict(record=key, description=f"{g['product']} · {b.amount} min")
    group[s.uid] = dict(g, revision=g["revision"] + 1)
    return log(target, p, group, b.action.capitalize(), g, **details)
