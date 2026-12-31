"""Append-only project billing and retail orders over the existing work registers."""

import base64
import io
from collections import Counter
from datetime import date, timedelta
from hashlib import sha256
from typing import Annotated, Literal

from fastapi import APIRouter, Depends
from PIL import Image
from pydantic import Field
from sqlalchemy import func, select

from .auth import new_id, now
from .ledger import zone
from .models import plans, work_entries
from .planner import Units, records
from .repository import Store, require
from .schemas import Amount, Input, Key, Name

router = APIRouter(prefix="/studio")
Profile = Literal["freelancer", "merchant"]
Zero = Annotated[int, Field(strict=True, ge=0, le=999999999999)]


class Line(Input):
    price: Amount | None = None
    product: Key
    units: Units


class Command(Input):
    id: Key
    kind: Key
    parent: Key | None = None
    party: Key | None = None
    name: Name | None = None
    contact: Name | None = None
    amount: Amount | None = None
    day: date | None = None
    minutes: Annotated[int, Field(strict=True, ge=1, le=1440)] | None = None
    billable: bool | None = None
    method: Literal["Cash", "Bank", "Card"] | None = None
    reference: Name | None = None
    image: str | None = Field(default=None, min_length=1, max_length=2800000)
    sku: Name | None = None
    barcode: Name | None = None
    category: Name | None = None
    variant: Name | None = None
    minimum: Zero | None = None
    units: Units | None = None
    tax: Annotated[int, Field(strict=True, ge=0, le=10000)] | None = None
    discount: Zero | None = None
    lines: list[Line] | None = Field(default=None, min_length=1, max_length=50)
    counted: int | None = Field(
        default=None, strict=True, ge=-9007199254740991, le=9007199254740991
    )
    entries: list[Key] | None = Field(default=None, min_length=1, max_length=5000)
    expected: Amount | None = None
    tender: Amount | None = None
    expectedUnits: Zero | None = None
    restock: bool | None = None


# Required fields, then optional fields. Reject irrelevant values before projection.
common = {
    "edit": ("parent name", "contact"),
    "payment": ("parent amount method", "reference"),
}
freelance = {
    "client": ("name", "contact"),
    "assign": ("parent party", ""),
    "task": ("parent name day", ""),
    "milestone": ("parent name day amount", ""),
    "done": ("parent", ""),
    "time": ("parent minutes day billable", "name"),
    "start": ("parent billable", "name"),
    "stop": ("parent", ""),
    "fixed": ("parent day amount name", ""),
    "hourly": ("parent day amount name", "expected entries"),
    "stage": ("parent day", ""),
}
retail = {
    "supplier": ("name", "contact"),
    "customer": ("name", "contact"),
    "catalog": (
        "parent sku amount minimum",
        "party barcode category variant day image",
    ),
    "order": ("parent units", ""),
    "receive": ("parent", "units expectedUnits"),
    "cancel_order": ("parent expectedUnits name", ""),
    "count": ("parent expectedUnits counted name", ""),
    "payment": ("parent amount method", "reference tender"),
    "damage": ("parent units name", ""),
    "adjust": ("parent units name", ""),
    "transfer": ("parent units", ""),
    "restore": ("parent units", ""),
    "bill": ("lines tax discount", "party expected"),
    "return": ("parent restock name", ""),
    "cost": ("name amount", ""),
    "open": ("counted", ""),
    "close": ("counted", ""),
}


def today():
    return now().astimezone(zone).date()


def project(rows):
    people, items, tasks, times, docs, orders = {}, {}, {}, {}, {}, {}
    history = []
    timer = None
    for r in rows:
        k = r.kind.removeprefix("x_")
        d = {key: value for key, value in r.details.items() if key != "_input"}
        day = r.created.astimezone(zone).date().isoformat()
        p = d.get("parent")
        if k in ("client", "supplier", "customer"):
            people[r.id] = dict(id=r.id, kind=k, **d)
        elif k == "edit":
            people[p].update(name=d["name"], contact=d.get("contact"))
        elif k in ("product", "project"):
            items[r.id] = dict(
                id=r.id,
                created=day,
                paid=0,
                expenses=0,
                reserved=0,
                stored=0,
                sold=0,
                minutes=0,
                **d,
            )
        elif k == "scope":
            items[p]["amount"] += d["amount"]
            items[p]["hours"] += d["hours"]
            items[p]["due"] = d["due"]
        elif k == "assign":
            items[p]["party"] = d["party"]
        elif k == "catalog":
            for field in ("barcode", "category", "variant", "day", "party"):
                items[p].pop(field, None)
            items[p].update({a: v for a, v in d.items() if a != "parent"})
        elif k in ("milestone", "task"):
            tasks[r.id] = dict(id=r.id, kind=k, done=False, billed=False, **d)
        elif k == "done":
            tasks[p]["done"] = True
        elif k == "start":
            timer = dict(id=r.id, started=r.created.isoformat(), **d)
        elif k in ("time", "stop"):
            if k == "stop":
                timer = None
            times[r.id] = dict(id=r.id, billed=False, **d)
            items[p]["minutes"] += d["minutes"]
        elif k in ("fixed", "hourly", "stage", "bill"):
            doc = dict(
                id=r.id,
                number=f"{'POS' if k == 'bill' else 'INV'}-{r.sequence:05}",
                kind=k,
                created=day,
                paid=0,
                returned=False,
                payments=[],
                **d,
            )
            docs[r.id] = doc
            if k == "bill":
                for line in d["lines"]:
                    i = items[line["product"]]
                    i["units"] -= line["units"]
                    i["sold"] += line["units"]
                    i["paid"] += line["units"] * line["price"]
                    i["expenses"] += line["units"] * i["cost"]
            else:
                items[p]["reserved"] += d["amount"]
                if k == "stage":
                    tasks[d["stage"]]["billed"] = True
                if k == "hourly" or "entries" in d:
                    for key in d["entries"]:
                        times[key]["billed"] = True
        elif k == "payment":
            doc = docs[p]
            doc["paid"] += d["amount"]
            doc["payments"].append(dict(day=day, **d))
            if doc["kind"] != "bill":
                i = items[doc["parent"]]
                i["reserved"] -= d["amount"]
                i["paid"] += d["amount"]
        elif k == "return":
            docs[p]["returned"] = True
            for line in docs[p]["lines"]:
                i = items[line["product"]]
                if d["restock"]:
                    i["units"] += line["units"]
                    i["expenses"] -= line["units"] * i["cost"]
                i["sold"] -= line["units"]
                i["paid"] -= line["units"] * line["price"]
        elif k == "order":
            orders[r.id] = dict(id=r.id, received=False, remaining=d["units"], **d)
        elif k in ("receive", "cancel_order"):
            order = orders[p]
            if k == "receive":
                qty = d.get("units", order["remaining"])
                order["remaining"] -= qty
                items[order["parent"]]["units"] += qty
            else:
                order["cancelled"] = order["remaining"]
                order["reason"] = d["name"]
                order["remaining"] = 0
            order["received"] = order["remaining"] == 0
        elif k == "count":
            items[p]["units"] = d["counted"]
            items[p]["expenses"] += max(0, -d["delta"]) * items[p]["cost"]
        elif k in ("sale", "restock", "damage", "adjust", "transfer", "restore"):
            i = items[p]
            qty = d["units"]
            i["units"] += qty if k in ("restock", "adjust", "restore") else -qty
            if k in ("transfer", "restore"):
                i["stored"] += qty if k == "transfer" else -qty
            if k == "sale":
                i["sold"] += qty
                i["paid"] += qty * d["price"]
                i["expenses"] += qty * i["cost"]
            if k == "damage":
                i["expenses"] += qty * i["cost"]
        elif k == "collect":
            items[p]["paid"] += d["amount"]
        elif k == "expense":
            items[p]["expenses"] += d["amount"]
        history.append(
            dict(
                id=r.id,
                kind=k,
                posted=day,
                **{a: v for a, v in d.items() if a != "image"},
            )
        )
    return dict(
        people=people,
        items=items,
        tasks=tasks,
        times=times,
        docs=docs,
        orders=orders,
        timer=timer,
        history=history,
    )


def outstanding(rows, key):
    doc = project(rows)["docs"].get(key)
    require(
        doc and not doc["returned"] and doc["paid"] < doc["amount"],
        "Invoice already settled or unavailable",
    )
    return doc["amount"] - doc["paid"]


def cash_total(s, profile, extra):
    c = work_entries.c
    total = (
        s.db.scalar(
            select(func.sum(c.amount)).where(c.uid == s.uid, c.profile == profile)
        )
        or 0
    )
    require(total + extra <= 9007199254740991, "Profile limit reached")


def settlement(s, profile, rows, d):
    require(len(rows) < 5000)
    require(d["amount"] <= outstanding(rows, d["parent"]), "Amount exceeds balance")
    if d.get("reference"):
        require(
            not any(r.details.get("reference") == d["reference"] for r in rows),
            "Duplicate payment reference",
        )
    cash_total(s, profile, d["amount"])
    doc = project(rows)["docs"][d["parent"]]
    entry = "linked-" + new_id()
    s.add(
        work_entries,
        id=entry,
        profile=profile,
        kind="sale" if profile == "merchant" else "receipt",
        label=doc["number"] + " · " + d["method"],
        amount=d["amount"],
        posted=now(),
    )
    d["entry"] = entry
    return entry


def closing(s):
    day = today()
    entries = s.rows(work_entries, work_entries.c.profile == "merchant")
    return sum(
        (1 if e.kind == "sale" else -1) * e.amount
        for e in entries
        if e.posted.astimezone(zone).date() == day
    )


@router.post("/{profile}")
def record(profile: Profile, body: Command, s: Store = Depends()):
    rows = records(s, profile)
    k = body.kind
    options = common | (retail if profile == "merchant" else freelance)
    require(k in options)
    d = body.model_dump(mode="json", exclude_none=True, exclude={"id", "kind"})
    required, optional = [set(q.split()) for q in options[k]]
    require(required <= set(d) <= required | optional, "Check required fields")
    if body.image:
        d["image"] = sha256(body.image.encode()).hexdigest()
    old = s.one(plans, body.id, True)
    if old:
        require(
            old.profile == profile
            and old.kind == "x_" + k
            and old.details.get("_input") == d,
            "Record ID already used",
        )
        return {"id": body.id}
    require(len(rows) < 5000, "Register full")
    d["_input"] = d.copy()
    b = project(rows)
    p = body.parent
    item = b["items"].get(p)
    party = b["people"].get(body.party)
    task = b["tasks"].get(p)
    if k == "edit":
        require(p in b["people"])
    if k == "assign":
        require(
            item and party and not item.get("party"), "Choose an unassigned project"
        )
    if k in ("task", "milestone", "time", "start", "fixed", "hourly"):
        require(item, "Choose a project")
    if k == "done":
        require(task and not task["done"])
    if body.day:
        require(date(1900, 1, 1) <= body.day <= date(2200, 1, 1), "Check date")
    if k == "time":
        require(date(1900, 1, 1) <= body.day <= today(), "Time cannot be in the future")
    if k == "start":
        require(not b["timer"], "A timer is already running")
    if k == "stop":
        t = b["timer"]
        require(t and t["id"] == p, "Timer already stopped")
        start = next(r.created for r in rows if r.id == p)
        elapsed = now() - start
        d.update(
            parent=t["parent"],
            day=start.astimezone(zone).date().isoformat(),
            minutes=max(1, (elapsed.days * 86400 + elapsed.seconds + 59) // 60),
            billable=t["billable"],
            name=t.get("name"),
        )
    if k in ("stage", "fixed", "hourly"):
        if k == "stage":
            require(
                task
                and task["kind"] == "milestone"
                and task["done"]
                and not task["billed"]
            )
            d.update(
                stage=p, parent=task["parent"], name=task["name"], amount=task["amount"]
            )
            item = b["items"][d["parent"]]
        if k == "hourly":
            time = [
                t
                for t in b["times"].values()
                if t["parent"] == p and t["billable"] and not t["billed"]
            ]
            if body.entries is not None:
                selected = set(body.entries)
                time = [t for t in time if t["id"] in selected]
                require(
                    len(time) == len(body.entries),
                    "Time selection changed. Refresh and review again.",
                )
            minutes = sum(t["minutes"] for t in time)
            d.update(
                rate=body.amount,
                minutes=minutes,
                amount=(minutes * body.amount + 30) // 60,
                entries=[t["id"] for t in time],
            )
        require(
            item.get("party")
            and 0 < d["amount"] <= item["amount"] - item["paid"] - item["reserved"],
            "Check client, unbilled time and project budget",
        )
        d["party"] = item["party"]
    if k == "catalog":
        require(item and (not body.party or party and party["kind"] == "supplier"))
        if body.image:
            try:
                raw = base64.b64decode(body.image, validate=True)
                require(len(raw) <= 2000000, "Choose a smaller product image")
                with Image.open(io.BytesIO(raw), formats=["PNG", "JPEG"]) as im:
                    require(im.width * im.height <= 10000000 and im.n_frames == 1)
                    im.thumbnail((128, 128))
                    output = io.BytesIO()
                    im.convert("RGB").save(output, format="JPEG", quality=75)
                    d["image"] = base64.b64encode(output.getvalue()).decode()
            except (ValueError, OSError, SyntaxError, Image.DecompressionBombError):
                require(False, "Choose a valid PNG or JPEG")
        for i in b["items"].values():
            if i != item:
                require(
                    {
                        x.strip().casefold()
                        for x in (i.get("sku"), i.get("barcode"))
                        if x
                    }.isdisjoint(
                        x.strip().casefold() for x in (body.sku, body.barcode) if x
                    ),
                    "SKU or barcode in use",
                )
    if k in ("order", "damage", "adjust", "transfer", "restore"):
        require(item)
        if k == "order":
            require(item.get("party"), "Assign a supplier first")
            d["party"] = item["party"]
        elif k != "adjust":
            require(
                body.units <= item["stored" if k == "restore" else "units"],
                "Insufficient stock",
            )
    if k == "restore":
        from .work import preferences

        held = sum(
            v.get(p, 0) for v in preferences(s, "merchant").get("bins", {}).values()
        )
        require(
            item["stored"] - body.units >= held,
            "Move reserved stock back through Team access",
        )
    if k in ("receive", "cancel_order"):
        order = b["orders"].get(p)
        require(order and order["remaining"], "Order closed")
        remaining = order["remaining"]
        require(
            body.expectedUnits in (None, remaining), "Delivery changed. Refresh first."
        )
        if k == "receive":
            require(
                (body.units or remaining) <= remaining,
                "Delivery exceeds outstanding quantity",
            )
            d["units"] = body.units or remaining
    if k == "count":
        require(
            item and item["units"] == body.expectedUnits,
            "Shelf changed. Recount before saving.",
        )
        require(0 <= body.counted <= 1000000, "Check shelf quantity")
        d["delta"] = body.counted - body.expectedUnits
    if body.tender is not None:
        require(
            body.method == "Cash" and body.tender >= body.amount, "Check cash tendered"
        )
        d["change"] = body.tender - body.amount
    if k == "bill":
        require(not body.party or party and party["kind"] == "customer")
        counts = Counter()
        for line in body.lines:
            if line.price is not None:
                require(
                    b["items"].get(line.product, {}).get("amount") == line.price,
                    "Price changed. Review this order again.",
                )
            counts[line.product] += line.units
        lines = []
        for key, qty in counts.items():
            i = b["items"].get(key)
            require(
                i and i.get("sku") and qty <= i["units"],
                "Check stock and selling prices",
            )
            require(
                not i.get("day") or i["day"] >= today().isoformat(), "Expired stock"
            )
            lines.append(
                dict(
                    product=key,
                    name=i["name"],
                    sku=i["sku"],
                    variant=i.get("variant"),
                    units=qty,
                    price=i["amount"],
                )
            )
        subtotal = sum(line["units"] * line["price"] for line in lines)
        base = subtotal - body.discount
        tax = (base * body.tax + 5000) // 10000
        require(0 < base <= base + tax <= 999999999999, "Check total and discount")
        d.update(lines=lines, amount=base + tax, taxAmount=tax, name="Retail sale")
    if body.expected is not None:
        require(
            body.expected == d["amount"], "Total changed. Refresh and review again."
        )
    if k == "payment":
        settlement(s, profile, rows, d)
    if k == "return":
        doc = b["docs"].get(p)
        require(
            doc and not doc["returned"] and doc["paid"] == doc["amount"],
            "Only settled sales can be returned once",
        )
        cash_total(s, profile, doc["paid"])
        for payment in doc["payments"]:
            s.add(
                work_entries,
                id=new_id(),
                profile=profile,
                kind="refund",
                label=body.name,
                sale=payment["entry"],
                posted=now(),
                amount=payment["amount"],
            )
    if k == "open":
        require(0 <= body.counted <= 999999999999, "Check the opening float")
        require(
            not any(
                v["kind"] in ("open", "close") and v["posted"] == str(today())
                for v in b["history"]
            ),
            "Opening already recorded or day closed",
        )
    if k == "close":
        expected = closing(s)
        require(abs(body.counted - expected) <= 9007199254740991)
        d.update(expected=expected, difference=body.counted - expected)
    s.add(
        plans,
        id=body.id,
        profile=profile,
        kind="x_" + k,
        sequence=len(rows) + 1,
        details=d,
    )
    if profile == "merchant":
        validate_stock(records(s, profile))
    return s.save({"id": body.id})


def validate_stock(rows):
    items = project(rows)["items"].values()
    require(
        sum(
            (i["units"] + i["stored"]) * i["cost"] + i["expenses"] + i["paid"]
            for i in items
        )
        <= 9007199254740991,
        "Inventory limit reached",
    )


@router.get("/{profile}")
def read(profile: Profile, s: Store = Depends()):
    from .ledger import shift
    from .models import users
    from .work import preferences

    b = project(records(s, profile))
    current = today()
    periods = [shift(current.replace(day=1), -n, 1).isoformat()[:7] for n in range(7)]
    totals = Counter()
    daily = Counter()
    annual = 0
    received = 0
    refunds = 0
    expenses = 0
    for row in s.rows(work_entries, work_entries.c.profile == profile):
        d = row.posted.astimezone(zone).date()
        if d == current:
            daily[row.kind] += row.amount
        if row.kind in ("sale", "receipt"):
            totals[d.isoformat()[:7]] += row.amount
            received += row.amount
            if d.year == current.year:
                annual += row.amount
        elif row.kind == "refund":
            refunds += row.amount
            totals[d.isoformat()[:7]] -= row.amount
        else:
            expenses += row.amount
    stock = costs = revenue = 0
    if profile == "merchant":
        expenses = sum(h["amount"] for h in b["history"] if h["kind"] == "cost")
        for i in b["items"].values():
            stock += (i["units"] + i["stored"]) * i["cost"]
            costs += i["expenses"]
            revenue += i["paid"]
            i["age"] = (current - date.fromisoformat(i["created"])).days
        for doc in b["docs"].values():
            if not doc["returned"]:
                revenue -= doc["discount"]
        require(
            max(stock, costs, revenue) <= 9007199254740991, "Inventory limit reached"
        )
    week = (current - timedelta(days=current.weekday())).isoformat()
    for i in b["items"].values():
        if profile == "freelancer":
            i["available"] = i["amount"] - i["paid"] - i["reserved"]
            i["unbilled"] = sum(
                t["minutes"]
                for t in b["times"].values()
                if t["parent"] == i["id"] and t["billable"] and not t["billed"]
            )
    return dict(
        **b,
        today=current,
        week=week,
        months=[totals[m] for m in periods],
        annual=annual,
        received=received,
        refunds=refunds,
        expenses=expenses,
        stock=stock,
        costs=costs,
        revenue=revenue,
        target=preferences(s, profile).get("target"),
        owner=s.db.scalar(select(users.c.name).where(users.c.id == s.uid)),
        todaySales=daily["sale"],
        todayRefunds=daily["refund"],
        daily=daily["sale"] - daily["refund"]
        if profile == "merchant"
        else daily["receipt"] - daily["expense"],
    )
