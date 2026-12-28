"""Append-only simulations, receivables, projects and inventory. All prices in paise."""

from datetime import date
from typing import Annotated, Literal, Union

from fastapi import APIRouter, Depends
from pydantic import Field

from . import business, work
from .auth import now
from .ledger import zone
from .models import accounts, plans, policies
from .repository import Store, require
from .schemas import Amount, Input, Key, Name

router = APIRouter(prefix="/planner")
Profile = Literal["personal", "business", "freelancer", "merchant"]
Units = Annotated[int, Field(strict=True, gt=0, le=1000000)]


class Trade(Input):
    id: Key
    kind: Literal["buy", "sell"]
    mg: Units
    price: Amount


class Price(Input):
    id: Key
    kind: Literal["price"]
    price: Amount


class Invoice(Input):
    party: Key | None = None
    category: Literal["Direct costs", "Overheads"] | None = None
    id: Key
    kind: Literal["invoice", "payable"]
    name: Name
    amount: Amount
    due: date


class Product(Input):
    id: Key
    kind: Literal["product"]
    name: Name
    cost: Amount
    units: Units


class Movement(Input):
    id: Key
    kind: Literal["restock", "sale"]
    parent: Key
    units: Units
    price: Amount | None = None


class Project(Input):
    party: Key | None = None
    id: Key
    kind: Literal["project"]
    name: Name
    amount: Amount
    hours: Units
    due: date


class Allocation(Input):
    method: Literal["Cash", "Bank"] | None = None
    reference: Name | None = None
    id: Key
    kind: Literal["collect", "pay", "expense"]
    parent: Key
    amount: Amount


class Claim(Input):
    id: Key
    kind: Literal["claim"]
    parent: Key
    name: Name
    amount: Amount


class Decision(Input):
    id: Key
    kind: Literal["reimbursed", "declined"]
    parent: Key
    amount: Amount | None = None


class Valuation(Input):
    id: Key
    kind: Literal["worth"]
    assets: int = Field(strict=True, ge=0, le=999999999999)
    debts: int = Field(strict=True, ge=0, le=999999999999)
    cash: int = Field(strict=True, ge=-9007199254740991, le=9007199254740991)


Action = Annotated[
    Union[
        Trade,
        Price,
        Invoice,
        Product,
        Movement,
        Project,
        Allocation,
        Claim,
        Decision,
        Valuation,
    ],
    Field(discriminator="kind"),
]
allowed = {
    "personal": {"worth", "buy", "sell", "price", "claim", "reimbursed", "declined"},
    "business": {"invoice", "payable", "collect", "pay"},
    "freelancer": {"project", "collect", "expense"},
    "merchant": {"product", "restock", "sale"},
}


def portfolio(rows):
    mg = cost = realised = price = 0
    updated = None
    for row in rows:
        if row.kind not in ("price", "buy", "sell"):
            continue
        price = row.details["price"]
        updated = row.created
        units = row.details.get("mg", 0)
        value = (units * price + 500) // 1000
        if row.kind == "buy":
            cost += value
            mg += units
        elif row.kind == "sell":
            basis = (cost * units + mg // 2) // mg
            realised += value - basis
            cost -= basis
            mg -= units
    value = (mg * price + 500) // 1000
    require(
        max(cost, value, abs(realised)) <= 9007199254740991, "Portfolio limit reached"
    )
    return dict(
        mg=mg, cost=cost, realised=realised, price=price, value=value, updated=updated
    )


def records(s, profile):
    return (
        s.db.execute(
            s.query(plans).where(plans.c.profile == profile).order_by(plans.c.sequence)
        )
        .mappings()
        .all()
    )


@router.get("/{profile}")
def overview(profile: Profile, s: Store = Depends()):
    rows = records(s, profile)
    if profile == "business":
        items = [
            dict(**i, expenses=0, closed=i["remaining"] == 0)
            for i in business.project(rows)[1].values()
            if i["kind"] in ("invoice", "payable")
        ]
        for i in items:
            i["amount"] -= i["credited"]
        return dict(
            gold=portfolio([]),
            worth=[],
            items=items[::-1],
            activity=[
                dict(kind=r.kind, day=business.day(r), **r.details)
                for r in rows[:-31:-1]
                if r.kind in allowed[profile]
            ],
        )
    if profile in ("freelancer", "merchant"):
        from .studio import project

        items = list(project(rows)["items"].values())
        for i in items:
            i.pop("image", None)
            i["kind"] = "product" if profile == "merchant" else "project"
            i["closed"] = profile == "freelancer" and i["paid"] == i["amount"]
        return dict(
            gold=portfolio([]),
            worth=[],
            items=items[::-1],
            activity=[
                dict(kind=r.kind, day=business.day(r), **r.details)
                for r in rows[:-31:-1]
                if not r.kind.startswith("x_")
            ],
        )
    summaries = {}
    for row in rows:
        d = row.details
        if "name" in d:
            summaries[row.id] = dict(
                id=row.id, kind=row.kind, **d, paid=0, expenses=0, closed=False
            )
        elif "parent" in d:
            item = summaries[d["parent"]]
            if row.kind in ("sale", "restock"):
                qty = d["units"]
                item["units"] += qty if row.kind == "restock" else -qty
                if row.kind == "sale":
                    item["paid"] += qty * d["price"]
                    item["expenses"] += qty * item["cost"]
            elif row.kind == "expense":
                item["expenses"] += d["amount"]
            else:
                item["paid"] += d.get("amount") or 0
                item["closed"] = (
                    row.kind in ("reimbursed", "declined")
                    or item["paid"] == item["amount"]
                )
    return dict(
        gold=portfolio(rows),
        worth=[
            dict(day=r.created.astimezone(zone).date(), **r.details)
            for r in rows
            if r.kind == "worth"
        ][-24:][::-1],
        items=list(reversed(list(summaries.values()))),
        activity=[
            dict(kind=r.kind, day=r.created.astimezone(zone).date(), **r.details)
            for r in rows[:-31:-1]
        ],
    )


@router.post("/{profile}")
def record(profile: Profile, body: Action, s: Store = Depends()):
    kind = body.kind
    require(kind in allowed[profile], "Wrong profile for this action")
    details = body.model_dump(mode="json", exclude={"kind", "id"})
    if isinstance(body, (Invoice, Allocation, Project)):
        details = {k: v for k, v in details.items() if v is not None}
    old = s.one(plans, body.id, True)
    if old:
        require(
            (old.profile, old.kind, old.details) == (profile, kind, details),
            "Action identifier already used",
        )
        return {"id": body.id}
    rows = records(s, profile)
    require(len(rows) < 5000, "Planning record limit reached")
    if isinstance(body, Invoice):
        require(not body.category or kind == "payable")
        if body.party:
            require(
                business.project(rows)[0].get(body.party, {}).get("kind")
                == ("customer" if kind == "invoice" else "vendor")
            )
    if isinstance(body, Allocation) and profile == "business":
        s.one(plans, body.parent)
        require(
            body.amount
            <= business.outstanding(
                rows, body.parent, "invoice" if kind == "collect" else "payable"
            ),
            "Amount exceeds outstanding balance",
        )
        if body.reference:
            require(
                not any(r.details.get("reference") == body.reference for r in rows),
                "Reference already recorded",
            )
    if profile in ("merchant", "freelancer"):
        from .studio import project

        state = project(rows)
        if isinstance(body, Project) and body.party:
            require(body.party in state["people"], "Client not found")
        if kind == "collect":
            item = state["items"].get(body.parent)
            if item:
                require(
                    body.amount <= item["amount"] - item["paid"] - item["reserved"],
                    "Record invoiced payments in the project workspace",
                )
    posting = None
    if isinstance(body, (Trade, Price)):
        if isinstance(body, Trade):
            require((body.mg * body.price + 500) // 1000 > 0, "Trade below one paise")
            if kind == "sell":
                require(
                    body.mg <= portfolio(rows)["mg"], "Insufficient simulated holdings"
                )
    elif isinstance(body, Valuation):
        require(
            body.cash == sum(r.balance for r in s.rows(accounts)),
            "Balance changed. Refresh before recording.",
        )
        require(
            abs(body.cash + body.assets - body.debts) <= 9007199254740991,
            "Amount limit reached",
        )
    elif isinstance(body, Claim):
        s.active(policies, body.parent)
    elif isinstance(body, (Decision, Movement, Allocation)):
        parent = s.one(plans, body.parent)
        require(parent.profile == profile)
        links = [
            r
            for r in rows
            if r.details.get("parent") == parent.id and r.kind != "claim"
        ]
        d = parent.details
        if isinstance(body, Decision):
            require(parent.kind == "claim" and not links, "Claim already resolved")
            require(
                (kind == "reimbursed") == bool(body.amount)
                and (body.amount or 0) <= d["amount"]
            )
        elif isinstance(body, Movement):
            require(parent.kind == "product" and (kind == "sale") == bool(body.price))
            if kind == "sale":
                available = state["items"][body.parent]["units"]
                require(
                    state["items"][body.parent].get("day", "9999")
                    >= now().astimezone(zone).date().isoformat(),
                    "Expired stock",
                )
                require(available >= body.units, "Insufficient stock")
                require(
                    body.units * body.price <= 999999999999
                    and body.units * d["cost"] <= 999999999999,
                    "Sale exceeds limit",
                )
                posting = ("sale", body.units * body.price)
        else:
            require(
                profile == "business"
                or parent.kind
                in {
                    "collect": ("invoice", "project"),
                    "pay": ("payable",),
                    "expense": ("project",),
                }[kind]
            )
            if kind != "expense":
                paid = sum(r.details["amount"] for r in links if r.kind == kind)
                require(
                    paid + body.amount
                    <= (
                        state["items"][parent.id]["amount"]
                        if profile == "freelancer"
                        else d["amount"]
                    ),
                    "Amount exceeds outstanding balance",
                )
            posting = (
                {"collect": "receipt", "pay": "payment", "expense": "expense"}[kind],
                body.amount,
            )
    s.add(
        plans,
        id=body.id,
        profile=profile,
        kind=kind,
        details=details,
        sequence=len(rows) + 1,
    )
    if isinstance(body, (Trade, Price)):
        portfolio(records(s, profile))
    if profile == "merchant":
        from .studio import validate_stock

        validate_stock(records(s, profile))
    if posting:
        # Save both records in work.post's single transaction.
        entry_id = "plan-" + body.id[:80]
        require(
            not s.one(work.entries, entry_id, True), "Entry identifier already used"
        )
        work.post(
            profile,
            work.Entry(
                id=entry_id,
                kind=posting[0],
                amount=posting[1],
                label=business.project(rows)[1][parent.id]["name"]
                if profile == "business"
                else parent.details["name"],
                day=now().astimezone(zone).date(),
            ),
            s,
        )
        return {"id": body.id}
    return s.save({"id": body.id})
