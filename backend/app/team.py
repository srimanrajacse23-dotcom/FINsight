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
    outlet: Name | None = None
    restock: bool = Field(default=False, strict=True)
    rate: int = Field(default=0, ge=0, le=100, strict=True)


class Command(Input):
    owner: Key
    grant: Key
    revision: int = Field(ge=0, strict=True)
    action: Literal["approve", "decline", "sale", "restock", "time", "revoke"]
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
    if g.get("outlet"):
        extra["outlet"] = g["outlet"]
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
        inventory=inventory(s) if p == "merchant" else None,
        customers=work.preferences(s, p).get("customers", {}),
        member=s.uid,
        role=roles[p],
        choices=choices(s, p),
        grants=list(team(s, p).values()),
        assignments=assignments,
        events=history(s, p),
        outlets=work.preferences(s, p).get("outlets", {}),
        rewardVersion=work.preferences(s, p).get("rewardVersion", 0),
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
    require(p == "merchant" or not (b.outlet or b.restock))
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
    elif p == "merchant" and b.action == "restock":
        require(
            g.get("restock") and b.amount and b.amount <= 100 and not b.customer,
            "Stock access required",
        )
        planner.record(
            p,
            planner.Movement(id=key, kind="restock", parent=g["item"], units=b.amount),
            owner,
        )
        outlet = (g.get("outlet") or "main").casefold()
        if outlet in work.preferences(owner, p).get("bins", {}):
            move(owner, g["item"], "main", outlet, b.amount)
        details = dict(record=key, description=f"{g['product']} +{b.amount} units")
    elif p == "merchant":
        require(
            b.action == "sale"
            and b.amount
            and b.amount <= 100
            and g["price"] * b.amount <= 999999999999,
            "Enter 1–100 units within sale limits",
        )
        total = b.amount * g["price"]
        outlet = (g.get("outlet") or "main").casefold()
        if outlet in work.preferences(owner, p).get("bins", {}):
            move(owner, g["item"], outlet, "main", b.amount)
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
            customers = work.preferences(owner, p).get("customers", {}).copy()
            old = customers.get(customer, {})
            spend = old.get("spend", 0) + total
            customers[customer] = dict(
                spend=spend,
                visits=old.get("visits", 0) + 1,
                last=now().date().isoformat(),
                tier="Gold"
                if spend >= 500000
                else "Silver"
                if spend >= 100000
                else "Member",
            )
            work.change(owner, p, teamRewards=rewards, customers=customers)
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
    if p == "merchant" and g.get("outlet"):
        outlets = work.preferences(owner, p).get("outlets", {}).copy()
        k = g["outlet"].casefold()
        require(k in outlets or len(outlets) < 100, "Location register full")
        totals = outlets.get(k, dict(sales=0, sold=0, received=0)).copy()
        totals["sales"] += details.get("total", 0)
        totals["sold" if b.action == "sale" else "received"] += b.amount
        outlets[k] = totals
        work.change(owner, p, outlets=outlets)
    group[s.uid] = dict(g, revision=g["revision"] + 1)
    return log(target, p, group, b.action.capitalize(), g, **details)


class Redemption(Input):
    customer: Name
    points: int = Field(strict=True, ge=1, le=999999999999)
    version: int = Field(strict=True, ge=0)
    benefit: Name


@router.post("/merchant/redeem")
def redeem(b: Redemption, s: Store = Depends()):
    p = "merchant"
    owner = locked(s, s.uid)
    prefs = work.preferences(owner, p)
    rewards = prefs.get("teamRewards", {}).copy()
    k = b.customer.casefold()
    require(
        b.version == prefs.get("rewardVersion", 0) and rewards.get(k, 0) >= b.points,
        "Refresh and check the points balance",
    )
    rewards[k] -= b.points
    work.change(owner, p, teamRewards=rewards, rewardVersion=b.version + 1)
    return log(
        s,
        p,
        team(owner, p),
        "Redeemed",
        {"label": "Owner"},
        description=b.benefit,
        customer=k,
        points=-b.points,
    )


class Transfer(Input):
    item: Key
    source: Name
    destination: Name
    units: int = Field(strict=True, ge=1, le=1000000)
    version: int = Field(strict=True, ge=0)
    expected: int = Field(strict=True, ge=0)


def inventory(s):
    prefs = work.preferences(s, "merchant")
    bins = prefs.get("bins", {})
    return dict(
        version=prefs.get("stockVersion", 0),
        bins=bins,
        main={
            k: v["units"]
            for k, v in studio.project(planner.records(s, "merchant"))["items"].items()
        },
    )


def move(owner, key, source, destination, qty):
    p = "merchant"
    data = inventory(owner)
    require(
        key in data["main"] and source != destination,
        "Choose a product and two different stores",
    )
    bins = {k: v.copy() for k, v in data["bins"].items()}
    if source != "main":
        require(
            bins.get(source, {}).get(key, 0) >= qty,
            "Insufficient stock at this location",
        )
        bins[source][key] -= qty
    if destination != "main":
        require(destination in bins or len(bins) < 50, "Maximum 50 stores")
        stock = bins.setdefault(destination, {})
        stock[key] = stock.get(key, 0) + qty
    if destination == "main":
        work.change(owner, p, bins=bins, stockVersion=data["version"] + 1)
    if "main" in (source, destination):
        studio.record(
            p,
            studio.Command(
                id=new_id(),
                kind="transfer" if source == "main" else "restore",
                parent=key,
                units=qty,
            ),
            owner,
        )
    if destination != "main":
        work.change(owner, p, bins=bins, stockVersion=data["version"] + 1)


@router.post("/merchant/transfer")
def transfer(b: Transfer, s: Store = Depends()):
    owner = locked(s, s.uid)
    source, destination = b.source.casefold(), b.destination.casefold()
    data = inventory(owner)
    require(
        data["version"] == b.version and data["main"].get(b.item) == b.expected,
        "Refresh stock before moving items",
    )
    require(
        all(n.isprintable() and len(n) <= 48 for n in (source, destination)),
        "Check store names",
    )
    move(owner, b.item, source, destination, b.units)
    name = next(v["name"] for v in choices(owner, "merchant") if v["id"] == b.item)
    return log(
        s,
        "merchant",
        team(owner, "merchant"),
        "Transfer",
        {"label": "Owner"},
        description=f"{name} × {b.units} · {source} → {destination}",
        record=b.item,
    )
