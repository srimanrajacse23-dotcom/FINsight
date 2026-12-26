"""Owner-only work ledgers. A Business reader can see monthly totals only."""

from collections import Counter
from datetime import date, datetime, time
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import EmailStr
from sqlalchemy import case, func, select

from .auth import now
from .ledger import period, shift, zone
from .models import profiles, users
from .models import work_entries as entries
from .repository import Store, require
from .schemas import Amount, Input, Key, Name

router = APIRouter(prefix="/work")
Profile = Literal["business", "freelancer", "merchant"]
kinds = {
    "business": ("receipt", "payment"),
    "freelancer": ("receipt", "expense"),
    "merchant": ("sale", "refund"),
}


class Entry(Input):
    id: Key
    kind: Literal["receipt", "payment", "expense", "sale", "refund"]
    label: Name
    amount: Amount
    day: date
    sale: Key | None = None


class Target(Input):
    amount: Amount


class Viewer(Input):
    email: EmailStr | None


def preferences(s, profile):
    row = s.one(profiles, profile, True)
    return row.preferences if row else {}


def change(s, profile, **values):
    prefs = preferences(s, profile) | values
    if s.one(profiles, profile, True):
        s.update(profiles, profile, preferences=prefs)
    else:
        s.add(profiles, id=profile, kind=profile, preferences=prefs)
    return s.save({"ok": True})


@router.post("/business/viewer")
def viewer(body: Viewer, s: Store = Depends()):
    uid = None
    if body.email:
        uid = s.db.scalar(
            select(users.c.id).where(
                users.c.email == str(body.email).lower(), users.c.status == "active"
            )
        )
        require(uid and uid != s.uid, "Choose another registered account.")
    return change(s, "business", viewer=uid)


@router.post("/{profile}/target")
def target(profile: Profile, body: Target, s: Store = Depends()):
    return change(s, profile, target=body.amount)


@router.post("/{profile}/entries")
def post(profile: Profile, body: Entry, s: Store = Depends()):
    require(body.kind in kinds[profile], "Invalid profile activity.")
    require(
        (body.kind == "refund") == bool(body.sale),
        "Choose the original sale for refunds.",
    )
    require(
        date(1900, 1, 1) <= body.day <= now().astimezone(zone).date(),
        "Check the entry date.",
    )
    posted = datetime.combine(body.day, time.min, zone)
    values = dict(profile=profile, posted=posted, **body.model_dump(exclude={"day"}))
    old = s.one(entries, body.id, True)
    if old:
        require(
            all(old[k] == v for k, v in values.items()),
            "Entry identifier already used.",
        )
        return {"id": old.id}
    c = entries.c
    if body.sale:
        sale = s.one(entries, body.sale)
        require(
            sale.profile == profile and sale.kind == "sale" and sale.posted <= posted,
            "Check sale and refund dates.",
        )
        refunded = (
            s.db.scalar(
                select(func.sum(c.amount)).where(c.uid == s.uid, c.sale == sale.id)
            )
            or 0
        )
        require(
            refunded + body.amount <= sale.amount,
            "Refund exceeds remaining sale value.",
        )
    total = (
        s.db.scalar(
            select(func.sum(c.amount)).where(c.uid == s.uid, c.profile == profile)
        )
        or 0
    )
    require(total + body.amount <= 9007199254740991, "Profile amount limit reached.")
    s.add(entries, **values)
    return s.save({"id": body.id})


def shared_totals(s, first, stop):
    p = profiles.c
    c = entries.c
    # Apply the viewer grant and the business constraint in the same query.
    q = (
        select(
            users.c.name,
            func.sum(case((c.kind == "receipt", c.amount), else_=-c.amount)),
        )
        .select_from(
            profiles.join(users, users.c.id == p.uid).outerjoin(
                entries,
                (c.uid == p.uid)
                & (c.profile == "business")
                & (c.posted >= first)
                & (c.posted < stop),
            )
        )
        .where(
            p.kind == "business",
            p.preferences["viewer"].astext == s.uid,
            users.c.status == "active",
        )
        .group_by(p.uid, users.c.name)
    )
    return [dict(name=name, net=int(net or 0)) for name, net in s.db.execute(q)]


@router.get("/{profile}")
def overview(profile: Profile, s: Store = Depends()):
    prefs = preferences(s, profile)
    first, stop = period()
    today = now().astimezone(zone).date()
    c = entries.c
    rows = (
        s.db.execute(
            s.query(entries)
            .where(c.profile == profile)
            .order_by(c.posted.desc(), c.created.desc(), c.id)
        )
        .mappings()
        .all()
    )
    credits = Counter()
    debits = Counter()
    refunded = Counter()
    daily = 0
    for r in rows:
        day = r.posted.astimezone(zone).date()
        incoming = r.kind == kinds[profile][0]
        (credits if incoming else debits)[day.replace(day=1)] += r.amount
        if day == today:
            daily += r.amount if incoming else -r.amount
        if r.sale:
            refunded[r.sale] += r.amount
    months = []
    for i in range(6):
        month = shift(first.date(), -i, 1)
        months.append(
            dict(
                month=month.isoformat()[:7],
                incoming=credits[month],
                outgoing=debits[month],
                net=credits[month] - debits[month],
            )
        )
    viewer = None
    if profile == "business" and prefs.get("viewer"):
        viewer = s.db.scalar(select(users.c.email).where(users.c.id == prefs["viewer"]))
    return dict(
        today=today,
        daily=daily,
        months=months,
        target=prefs.get("target"),
        viewer=viewer,
        shared=shared_totals(s, first, stop) if profile == "business" else [],
        entries=[
            dict(
                id=r.id,
                day=r.posted.astimezone(zone).date(),
                kind=r.kind,
                label=r.label,
                amount=r.amount,
                sale=r.sale,
                remaining=r.amount - refunded[r.id] if r.kind == "sale" else None,
            )
            for r in rows
        ],
    )
