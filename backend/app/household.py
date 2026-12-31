"""Shared, non-posting household envelopes. No access to members' ledgers."""

from datetime import timedelta
from types import SimpleNamespace
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import Field
from sqlalchemy import select

from . import ledger, work
from . import models as m
from .auth import now
from .repository import Store, require
from .schemas import Amount, Input, Key, Name

router = APIRouter(prefix="/household")


class Edit(Input):
    action: Literal["budget", "invite", "remove", "join", "leave", "expense", "undo"]
    owner: Key
    revision: int = Field(strict=True, ge=0)
    member: Key | None = None
    label: Name | None = None
    amount: Amount | None = None
    month: str = Field(pattern=r"^\d{4}-\d{2}$")


def month():
    return now().astimezone(ledger.zone).strftime("%Y-%m")


def present(uid, owner, name, plan, current):
    mine = uid == owner
    members = plan.get("members", {})
    active = mine or members[uid]["accepted"]
    info = dict(
        owner=owner,
        name=name,
        revision=plan.get("revision", 0),
        mine=mine,
        active=active,
    )
    if not active:
        return info
    rows = plan.get("months", {}).get(current, [])
    return dict(
        **info,
        limit=plan.get("limit"),
        spent=sum(r["amount"] for r in rows),
        members=[dict(id=k, **v) for k, v in members.items()] if mine else [],
        entries=[
            dict(
                label=r["label"],
                by=r["by"],
                amount=r["amount"],
                date=r["date"],
                canUndo=i == 0 and (mine or uid == r["author"]),
            )
            for i, r in enumerate(rows)
        ],
    )


@router.get("")
def view(s: Store = Depends()):
    current = month()
    plans = [
        present(
            s.uid,
            s.uid,
            "My household",
            work.preferences(s, s.uid).get("household", {}),
            current,
        )
    ]
    for r in s.db.execute(
        select(
            m.profiles.c.uid,
            m.profiles.c.preferences["household"].label("plan"),
            m.users.c.name,
        )
        .join(m.users, m.profiles.c.uid == m.users.c.id)
        .where(
            m.profiles.c.kind == "personal",
            m.users.c.status == "active",
            m.profiles.c.preferences["household"]["members"][s.uid].is_not(None),
        )
    ).mappings():
        plans.append(present(s.uid, r.uid, r.name, r.plan, current))
    return dict(id=s.uid, month=current, plans=plans)


@router.post("")
def edit(b: Edit, s: Store = Depends()):
    mine = s.uid == b.owner
    require(b.month == month(), "Month changed. Refresh first.")
    if not mine:
        require(b.action in ("join", "leave", "expense", "undo"), "Owner only")
        require(
            s.db.scalar(
                select(m.users.c.id)
                .where(m.users.c.id == b.owner, m.users.c.status == "active")
                .with_for_update(skip_locked=True)
            ),
            "Household busy or unavailable",
        )
    target = Store(SimpleNamespace(id=b.owner), s.db)
    plan = work.preferences(target, b.owner).get("household", {}).copy()
    members = plan.get("members", {}).copy()
    grant = members.get(s.uid)
    require(mine or grant, "Invitation unavailable")
    require(
        plan.get("revision", 0) == b.revision,
        "Household changed. Refresh before trying again.",
    )
    if b.action == "budget":
        require(b.amount, "Enter a monthly spending limit")
        plan["limit"] = b.amount
    elif b.action == "invite":
        require(
            plan.get("limit")
            and b.label
            and b.member
            and b.member != s.uid
            and b.member not in members
            and len(members) < 10,
            "Set a budget and choose a new member",
        )
        require(
            s.db.scalar(
                select(m.users.c.id).where(
                    m.users.c.id == b.member, m.users.c.status == "active"
                )
            ),
            "Check the household ID",
        )
        members[b.member] = dict(label=b.label, accepted=False)
    elif b.action == "join":
        require(grant and not grant["accepted"], "Invitation unavailable")
        members[s.uid] = dict(grant, accepted=True)
    elif b.action in ("leave", "remove"):
        key = s.uid if b.action == "leave" else b.member
        require(key in members, "Member unavailable")
        del members[key]
    else:
        require(
            plan.get("limit") and (mine or grant["accepted"]),
            "Accept the invitation first",
        )
        months = plan.get("months", {}).copy()
        rows = months.get(b.month, []).copy()
        if b.action == "expense":
            require(
                b.label and b.amount and len(rows) < 300,
                "Enter a label and amount. Limit 300 entries per month.",
            )
            rows.insert(
                0,
                dict(
                    label=b.label,
                    amount=b.amount,
                    author=s.uid,
                    by="Owner" if mine else grant["label"],
                    date=now().astimezone(ledger.zone).date().isoformat(),
                ),
            )
        else:
            require(
                rows and (mine or rows[0]["author"] == s.uid),
                "Only the author or owner can undo the latest expense",
            )
            rows.pop(0)
        months[b.month] = rows
        plan["months"] = {k: months[k] for k in sorted(months)[-12:]}
    plan.update(members=members, revision=b.revision + 1)
    return work.change(target, b.owner, household=plan)


@router.get("/commitments")
def commitments(s: Store = Depends()):
    today = now().astimezone(ledger.zone).date()
    rows = []
    ids = set(s.db.scalars(select(m.bills.c.id).where(m.bills.c.uid == s.uid)))
    for b in s.rows(m.bills, m.bills.c.status == "active"):
        due = b.due.astimezone(ledger.zone)
        step = {"monthly": 1, "quarterly": 3, "yearly": 12}.get(b.frequency)
        for i in range(15):
            days = (due.date() - today).days
            if days > 90:
                break
            rows.append(
                dict(
                    name=b.name,
                    date=due.date().isoformat(),
                    amount=b.amount,
                    days=days,
                    frequency=b.frequency,
                    projected=i > 0,
                )
            )
            if days < 0 or b.frequency == "once" or b.id + "+" in ids:
                break
            due = ledger.shift(due, step, b.anchor) if step else due + timedelta(days=7)
    rows.sort(key=lambda r: r["date"])
    cases = {}
    for item in s.rows(m.wallet, m.wallet.c.kind == "issue"):
        key = item.details["payment"]
        if key not in cases:
            cases[key] = dict(
                id=key,
                status=item.details["status"],
                note=item.details["note"],
                date=item.created.astimezone(ledger.zone).date().isoformat(),
                version=0,
            )
        cases[key]["version"] += 1
    totals = [sum(r["amount"] for r in rows if r["days"] <= n) for n in (7, 30, 90)]
    require(totals[-1] <= 9007199254740991, "Commitments exceed the reporting limit")
    return dict(
        items=rows,
        totals=totals,
        cases=list(cases.values()),
    )


class Question(Input):
    question: Name
    decline: int = Field(strict=True, ge=0, le=100, default=0)
    extra: int = Field(strict=True, ge=0, le=999999999999, default=0)


@router.post("/coach/{profile}")
def coach(
    profile: Literal["personal", "business", "merchant", "freelancer"],
    b: Question,
    s: Store = Depends(),
):
    from .insights import overview
    from .intelligence import embedded
    from .intelligence.analytics import money

    topic = embedded.predict(b.question, work=profile != "personal")
    require(
        topic != "unknown", "Ask about income, spending, forecast or financial health."
    )
    data = overview(profile, s)
    current = data["totals"]
    prior = data["months"][1]
    evidence = []
    if topic in ("spending", "income", "comparison"):
        key = "income" if topic == "income" else "expenses"
        text = f"{key.capitalize()} so far: {money(current[key])}. Last full month: {money(prior[key])}."
        evidence.append(
            f"{current['month']} is incomplete. The comparison period is {prior['month']}."
        )
    elif topic == "balance":
        text = f"Month-to-date net flow: {money(current['net'])}."
        evidence.append(
            "Net flow measures the period, not your available account balance."
        )
    elif topic == "forecast":
        text = "The next-month estimate uses three completed months."
    else:
        keywords = {
            "operations": "stock invoice due unbilled",
            "bills": "bill due",
            "savings": "saving",
            "budget": "budget",
            "categories": "category expense",
            "patterns": "unusual",
            "health": "health risk",
            "affordability": "afford",
        }
        match = max(
            data["coach"],
            key=lambda a: sum(
                word in a["question"].lower()
                for word in keywords.get(topic, "").split()
            ),
            default=None,
        )
        require(
            match
            and any(
                word in match["question"].lower()
                for word in keywords.get(topic, "").split()
            ),
            "Try a suggested topic or open the detailed Coach.",
        )
        text = match["answer"]
        evidence = [match["question"], *match["evidence"][:3]]
    income = current["forecastIncome"]
    costs = current["forecastExpenses"]
    estimate = None
    if income is not None and costs is not None:
        reduced = income * (100 - b.decline) // 100
        net = reduced - costs - b.extra
        require(abs(net) <= 9007199254740991, "Scenario exceeds the amount limit")
        estimate = dict(income=income, costs=costs, net=net, baseline=income - costs)
        evidence.append(
            "Averages from "
            + ", ".join(r["month"] for r in data["months"][1:4])
            + ". Future receipts and costs can differ."
        )
    else:
        evidence.append(
            "Add activity in each of the last three completed months for a stress estimate."
        )
    action = {
        "personal": "Check upcoming bills before committing more.",
        "business": "Review overdue invoices and supplier commitments.",
        "freelancer": "Compare client deadlines with expected deposits.",
        "merchant": "Check slow stock before replenishing.",
    }[profile]
    return dict(
        topic=topic, answer=text, evidence=evidence, estimate=estimate, action=action
    )
