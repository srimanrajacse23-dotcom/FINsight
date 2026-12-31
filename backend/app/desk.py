"""Versioned planning worksheets. No endpoint here posts transactions."""

from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import Field

from . import scenarios
from .auth import new_id, now
from .insights import Profile, preferences_key
from .repository import Store, require
from .schemas import Input, Key, Name
from .work import change, preferences

router = APIRouter(prefix="/desk")

# Fields are supplied in the same order as values in each worksheet.
# Monetary quantities are integer hundredths. Percentages are basis points.
forms = {
    "personal": {
        "Subscriptions": ("Service", "Monthly cost", "Renewal date"),
        "Investments": ("Asset", "Cost basis", "Market value"),
        "Compare cover": ("Policy", "Annual premium", "Coverage"),
        "Savings plan": ("Goal", "Target", "Saved", "Monthly contribution"),
    },
    "business": {
        "Attendance": ("Employee", "Work date", "Minutes", "Hourly pay"),
        "Leave requests": ("Employee", "From date", "Through date"),
        "Purchase approvals": ("Supplier and order", "Units", "Unit price", "Tax %"),
        "Tax worksheet": ("Invoice", "Taxable sales", "Tax %", "Input credit"),
    },
    "freelancer": {
        "Contracts": ("Client and scope", "Start date", "End date", "Fee", "Deposit"),
        "Retainers": (
            "Client",
            "Monthly fee",
            "Hours included",
            "Hours worked",
            "Overage rate",
        ),
        "Foreign receipts": (
            "Client",
            "Currency",
            "Foreign amount",
            "INR per unit",
            "Platform %",
        ),
        "Pricing": ("Project", "Hours", "Hourly rate", "Expenses", "Margin %"),
        "Pipeline": ("Opportunity", "Proposal value", "Chance %", "Decision date"),
    },
    "merchant": {
        "Loyalty": ("Customer", "Eligible sales", "Reward %", "Redeemed"),
        "Promotions": ("Offer", "Unit price", "Discount %", "Unit cost", "Units"),
        "Store closing": (
            "Store",
            "Cashier",
            "Work date",
            "Opening",
            "Cash sales",
            "Cash out",
            "Counted",
        ),
        "Reorder plan": (
            "Product",
            "Units sold",
            "Days observed",
            "Lead days",
            "On hand",
            "On order",
        ),
    },
}
counts = {
    "Units",
    "Minutes",
    "Hours",
    "Hours included",
    "Hours worked",
    "Units sold",
    "Days observed",
    "Lead days",
    "On hand",
    "On order",
}
for profile_name, additions in scenarios.extra.items():
    forms[profile_name].update(additions)
counts.update(scenarios.counts)
texts = {"Currency", "Cashier"}
approval = {"Leave requests", "Purchase approvals"}
dated = {"Attendance", "Store closing"}


def field_type(label, index):
    if not index or label in texts:
        return "text"
    if label.endswith("date"):
        return "date"
    if label.endswith("%"):
        return "percent"
    if label in counts:
        return "count"
    return "amount"


def calculate(kind, v):
    def pct(a, b):
        return (a * b + 5000) // 10000

    if kind == "Subscriptions":
        return {"Annual cost": v[1] * 12}
    if kind == "Investments":
        return {"Current value": v[2], "Unrealised change": v[2] - v[1]}
    if kind == "Compare cover":
        require(v[2] > 0, "Enter a positive coverage amount")
        return {"Annual cost per ₹1 lakh": (v[1] * 10000000 + v[2] // 2) // v[2]}
    if kind == "Savings plan":
        require(v[3] > 0, "Enter a monthly contribution")
        gap = max(0, v[1] - v[2])
        return {"Remaining": gap, "Months": (gap + v[3] - 1) // v[3]}
    if kind == "Attendance":
        require(0 < v[2] <= 1440, "Enter minutes within one day")
        return {"Minutes": v[2], "Gross pay": (v[2] * v[3] + 30) // 60}
    if kind in {"Leave requests", "Contracts"}:
        require(v[2] >= v[1], "End date must follow or match start")
        if kind == "Leave requests":
            return {
                "Calendar days": (
                    date.fromisoformat(v[2]) - date.fromisoformat(v[1])
                ).days
                + 1
            }
        require(v[4] <= v[3], "Deposit exceeds the fee")
        return {"Balance due": v[3] - v[4]}
    if kind == "Purchase approvals":
        tax = pct(v[1] * v[2], v[3])
        return {"Tax": tax, "Order total": v[1] * v[2] + tax}
    if kind == "Tax worksheet":
        tax = pct(v[1], v[2])
        return {"Output tax": tax, "Tax less credit": tax - v[3]}
    if kind == "Retainers":
        extra = max(0, v[3] - v[2])
        return {"Extra hours": extra, "Estimated bill": v[1] + extra * v[4]}
    if kind == "Foreign receipts":
        require(
            v[1] in {"USD", "EUR", "GBP", "SGD", "AUD", "CAD", "MYR", "AED"}
            and v[3] > 0,
            "Use USD, EUR, GBP, SGD, AUD, CAD, MYR or AED and a positive rate",
        )
        gross = (v[2] * v[3] + 50) // 100
        return {"Converted gross": gross, "Net after fees": gross - pct(gross, v[4])}
    if kind == "Pricing":
        require(v[4] < 10000, "Margin must be below 100%")
        cost = v[1] * v[2] + v[3]
        return {
            "Cost": cost,
            "Minimum quote": (cost * 10000 + 9999 - v[4]) // (10000 - v[4]),
        }
    if kind == "Pipeline":
        return {"Proposed": v[1], "Weighted value": pct(v[1], v[2])}
    if kind == "Loyalty":
        earned = pct(v[1], v[2])
        require(v[3] <= earned, "Redemption exceeds earned rewards")
        return {"Earned": earned, "Reward balance": earned - v[3]}
    if kind == "Promotions":
        net = v[1] - pct(v[1], v[2])
        return {"Sale price": net, "Gross margin": (net - v[3]) * v[4]}
    if kind == "Store closing":
        expected = v[3] + v[4] - v[5]
        return {"Expected cash": expected, "Variance": v[6] - expected}
    if kind == "Reorder plan":
        require(v[2] > 0, "Enter days observed")
        demand = (v[1] * v[3] + v[2] - 1) // v[2]
        return {
            "Projected units": demand,
            "Units to order": max(0, demand - v[4] - v[5]),
        }
    return scenarios.calculate(kind, v)


def validate(labels, values):
    require(len(labels) == len(values), "Complete all fields")
    for i, (label, value) in enumerate(zip(labels, values)):
        t = field_type(label, i)
        if t == "text":
            require(
                isinstance(value, str)
                and 0 < len(value.strip()) <= 100
                and all(c.isprintable() for c in value),
                "Check text fields",
            )
        elif t == "date":
            try:
                valid = (
                    isinstance(value, str)
                    and date.fromisoformat(value).isoformat() == value
                )
            except ValueError:
                valid = False
            require(valid, "Choose a valid date")
        else:
            require(
                type(value) is int
                and 0
                <= value
                <= dict(percent=10000, count=1000000, amount=999999999999)[t],
                "Check numeric fields",
            )


class Edit(Input):
    version: int = Field(ge=0, strict=True)
    kind: Name
    action: Literal[
        "add",
        "remove",
        "approve",
        "decline",
        "link",
        "order",
        "receive",
        "close",
        "return",
        "submit",
        "accept",
        "finish",
        "cancel",
        "share",
        "pause",
        "resume",
    ]
    due: date | None = None
    hours: int | None = Field(default=None, strict=True, gt=0, le=1000000)
    product: Key | None = None
    quantity: int | None = Field(default=None, strict=True, gt=0, le=1000000)
    key: Key | None = None
    values: list[str | int] = Field(default_factory=list, max_length=8)


def records(s, p):
    return preferences(s, preferences_key(p, s)).get("desk", {"version": 0, "rows": []})


@router.get("/{profile}")
def get(profile: Profile, s: Store = Depends()):
    return dict(
        **records(s, profile),
        scenarios=list(scenarios.extra[profile]),
        products=destinations(profile, s),
        forms={
            k: [
                dict(label=field, type=field_type(field, i))
                for i, field in enumerate(labels)
            ]
            for k, labels in forms[profile].items()
        },
    )


@router.post("/{profile}")
def edit(profile: Profile, b: Edit, s: Store = Depends()):
    desk = records(s, profile)
    if b.action == "add" and b.key:
        existing = next((r for r in desk["rows"] if r.get("draft") == b.key), None)
        if existing:
            require(
                existing["kind"] == b.kind and existing["values"] == b.values,
                "Draft changed",
            )
            return {"ok": True}
    require(
        b.version == desk["version"],
        "Another device saved changes. Refresh before editing.",
    )
    require(b.kind in forms[profile], "Choose a worksheet in this profile")
    rows = list(desk["rows"])
    if b.action == "add":
        require(len(rows) < 200, "Archive a record before adding more")
        validate(forms[profile][b.kind], b.values)
        if b.kind in dated:
            length = 2 if b.kind == "Attendance" else 3
            require(
                not any(
                    r["kind"] == b.kind and r["values"][:length] == b.values[:length]
                    for r in rows
                ),
                "A record already exists for this day",
            )
        metrics = calculate(b.kind, b.values)
        require(
            all(abs(n) <= 40000000000000 for n in metrics.values()),
            "Total exceeds worksheet limit",
        )
        rows.insert(
            0,
            dict(
                id=new_id(),
                draft=b.key,
                kind=b.kind,
                values=b.values,
                metrics=metrics,
                status="Pending" if b.kind in approval else "Saved",
                created=now().isoformat(),
            ),
        )
    else:
        row = next((r for r in rows if r["id"] == b.key and r["kind"] == b.kind), None)
        require(row, "Record no longer available")
        if b.kind == "Contracts":
            status = (
                preferences(s, profile)
                .get("agreements", {})
                .get(b.key, {})
                .get("status")
            )
            require(status != "pending", "Withdraw the offer first")
            require(
                status != "signed" or b.action in ("finish", "link"),
                "Signed terms are locked",
            )
        if b.action == "link":
            require(
                row["status"] in ("Approved", "Saved", "Accepted", "Won"),
                "Already linked or not approved",
            )
            rows[rows.index(row)] = convert(s, profile, row, b)
        elif b.action == "share":
            require(
                b.kind == "Group split"
                and b.quantity
                and b.quantity <= row["values"][2]
                and row["status"] == "Saved",
                "Choose an open participant",
            )
            paid = row.get("paid", [])
            require(b.quantity not in paid, "Already settled")
            remaining = row["values"][2] - len(paid) - 1
            rows[rows.index(row)] = dict(
                row,
                paid=paid + [b.quantity],
                status="Saved" if remaining else "Settled",
            )
        elif b.action in {"receive", "return"}:
            require(
                row["kind"] == "Purchase approvals"
                and row["status"] in ("Ordered", "Received", "Partial"),
                "Check the order stage",
            )
            total = row["values"][1]
            delivered = row.get(
                "delivered", total if row["status"] == "Received" else 0
            )
            qty = b.quantity or (total - delivered if b.action == "receive" else 0)
            history = row.get("deliveries", [])
            require(
                qty > 0 and len(history) < 200,
                "Enter a positive quantity within the order",
            )
            delivered += qty if b.action == "receive" else -qty
            require(
                0 <= delivered <= total,
                "Quantity exceeds outstanding or received units",
            )
            stage = (
                "Received"
                if delivered == total
                else "Partial"
                if delivered
                else "Ordered"
            )
            rows[rows.index(row)] = dict(
                row,
                status=stage,
                delivered=delivered,
                deliveries=history
                + [dict(action=b.action, quantity=qty, at=now().isoformat())],
            )
        elif b.action in {
            "submit",
            "accept",
            "finish",
            "cancel",
            "pause",
            "resume",
        }:
            transitions = {
                "Contracts": {
                    "Saved": {"submit": "Sent"},
                    "Sent": {"accept": "Accepted", "cancel": "Cancelled"},
                    "Accepted": {"finish": "Completed", "cancel": "Cancelled"},
                },
                "Pipeline": {
                    "Saved": {"submit": "Sent"},
                    "Sent": {"accept": "Won", "cancel": "Lost"},
                },
                "Subscriptions": {
                    "Saved": {"pause": "Paused", "cancel": "Cancelled"},
                    "Paused": {"resume": "Saved", "cancel": "Cancelled"},
                },
            }
            stage = transitions.get(b.kind, {}).get(row["status"], {}).get(b.action)
            require(stage, "Check the current stage")
            rows[rows.index(row)] = dict(
                row,
                status=stage,
                stages={**row.get("stages", {}), stage: now().isoformat()},
            )
        elif b.action in ("order", "close"):
            before, after = {
                "order": ("Linked", "Ordered"),
                "close": ("Received", "Closed"),
            }[b.action]
            require(
                row["kind"] == "Purchase approvals" and row["status"] == before,
                "Check the purchase stage",
            )
            rows[rows.index(row)] = dict(
                row,
                status=after,
                stages={**row.get("stages", {}), after: now().isoformat()},
            )
        elif b.action == "remove":
            rows.remove(row)
        else:
            require(row["status"] == "Pending", "Already reviewed")
            rows[rows.index(row)] = dict(
                row,
                status="Approved" if b.action == "approve" else "Declined",
                reviewed=now().isoformat(),
            )
    return change(
        s, preferences_key(profile, s), desk=dict(version=b.version + 1, rows=rows)
    )


class LinkedStore(Store):
    """Defer commit until both the destination and the source link are recorded."""

    def save(self, result):
        return result


def destinations(profile, s):
    if profile != "merchant":
        return []
    from .planner import records as plans
    from .studio import project

    return [
        dict(id=k, name=v["name"], units=v["units"])
        for k, v in project(plans(s, profile))["items"].items()
        if v.get("units", 0) > 0
    ]


def convert(s, profile, row, b):
    from datetime import datetime, time
    from types import SimpleNamespace

    from fastapi import HTTPException
    from pydantic import ValidationError

    from . import api, planner, schemas, work
    from .ledger import zone

    linked = LinkedStore(SimpleNamespace(id=s.uid), s.db)
    rid = new_id()
    k = row["kind"]
    v = row["values"]
    m = calculate(k, v)
    today = now().astimezone(zone).date()
    name = v[0]
    try:
        if k == "Subscriptions":
            due = datetime.combine(date.fromisoformat(v[2]), time.min, zone)
            rid = api.bill(
                schemas.Bill(
                    name=name,
                    amount=v[1],
                    due=due,
                    frequency="monthly",
                    category="Subscriptions",
                ),
                linked,
            )["id"]
        elif k in ("Attendance", "Tax worksheet", "Purchase approvals"):
            if k == "Purchase approvals":
                require(row["status"] == "Approved", "Approve the purchase first")
            if k == "Attendance":
                name = f"Pay {v[1]} · {name}"[:100]
            if k == "Tax worksheet":
                name = f"Tax · {name}"[:100]
            amount = m[
                {
                    "Attendance": "Gross pay",
                    "Tax worksheet": "Tax less credit",
                    "Purchase approvals": "Order total",
                }[k]
            ]
            require(b.due, "Choose a due date")
            planner.record(
                profile,
                planner.Invoice(
                    id=rid, kind="payable", name=name, amount=amount, due=b.due
                ),
                linked,
            )
        elif k in ("Pricing", "Contracts", "Retainers", "Pipeline"):
            amount = {
                "Pricing": m.get("Minimum quote"),
                "Contracts": m.get("Balance due"),
                "Pipeline": m.get("Proposed"),
                "Retainers": m.get("Estimated bill"),
            }[k]
            require(b.due and b.hours, "Enter hours and a project deadline")
            planner.record(
                profile,
                planner.Project(
                    id=rid,
                    kind="project",
                    name=name,
                    amount=amount,
                    hours=b.hours,
                    due=b.due,
                ),
                linked,
            )
        elif k == "Foreign receipts":
            work.post(
                profile,
                work.Entry(
                    id=rid,
                    kind="receipt",
                    label=name,
                    amount=m["Net after fees"],
                    day=today,
                ),
                linked,
            )
        elif k == "Promotions":
            require(
                b.product and b.quantity and b.quantity <= v[4],
                "Choose stock and a quantity within the promotion",
            )
            planner.record(
                profile,
                planner.Movement(
                    id=rid,
                    kind="sale",
                    parent=b.product,
                    units=b.quantity,
                    price=m["Sale price"],
                ),
                linked,
            )
        else:
            require(False, "No linked action for this worksheet")
    except ValidationError as exc:
        raise HTTPException(
            409, "Check amount, date, name and quantity limits."
        ) from exc
    return dict(
        row,
        status="Linked",
        linked=rid,
        linkedAt=now().isoformat(),
        linkDetails=b.model_dump(
            mode="json",
            include={"due", "hours", "product", "quantity"},
            exclude_none=True,
        ),
    )
