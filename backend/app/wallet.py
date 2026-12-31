"""FINsight-only simulated receiving addresses. Never expose a payee account key."""

import re
from datetime import datetime, timedelta
from types import SimpleNamespace
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import Field
from sqlalchemy import or_, select

from .auth import new_id, now
from .models import accounts, bills, payments, transactions, users, wallet, work_entries
from .repository import Store, require
from .schemas import Amount, Input, Key, Name

router = APIRouter(prefix="/wallet")
operators = ["Airtel", "Jio", "Vi", "BSNL"]
categories = [
    "Electricity",
    "Water",
    "Broadband",
    "DTH",
    "Gas",
    "Credit card",
    "Loan EMI",
    "Insurance",
    "Education",
    "Other",
]
plans = {
    "Starter": (19900, "28 days · 2 GB total"),
    "Daily": (34900, "28 days · 1.5 GB/day"),
    "Plus": (59900, "56 days · 2 GB/day"),
}
c = wallet.c


def events(s, kind, **values):
    return s.add(wallet, kind=kind, details=values)


def find(s, key, kind):
    row = (
        s.db.execute(select(wallet).where(c.id == key, c.kind == kind))
        .mappings()
        .first()
    )
    require(row, "Unknown FINsight recipient or request.")
    return row


def address(s, key, lock=False):
    a = find(s, key, "address")
    require(a.uid != s.uid, "Use an own-account transfer instead.")
    q = select(users.c.name).where(users.c.id == a.uid, users.c.status == "active")
    name = s.db.scalar(q.with_for_update(nowait=True) if lock else q)
    require(name, "Recipient unavailable.")
    if a.details["account"]:
        require(
            s.db.scalar(
                select(accounts.c.id).where(
                    accounts.c.uid == a.uid,
                    accounts.c.id == a.details["account"],
                    accounts.c.status == "active",
                )
            ),
            "Receiving account unavailable.",
        )
    return a, dict(handle=a.id, name=name, profile=a.details["profile"])


class Receive(Input):
    profile: Literal["personal", "merchant", "business", "freelancer"]
    invoice: Key | None = None
    account: Key | None = None
    amount: Amount | None = None
    note: Name
    hours: Literal[1, 24, 168] = 24


@router.post("/receive")
def receive(body: Receive, s: Store = Depends()):
    from . import business, planner, studio

    require((body.profile == "personal") == bool(body.account))
    if body.account:
        s.active(accounts, body.account)
    target = dict(account=body.account, profile=body.profile)
    require(
        body.profile == "merchant"
        or (body.profile in ("business", "freelancer")) == bool(body.invoice)
    )
    if body.invoice:
        require(
            body.amount
            and body.amount
            <= (
                business.outstanding(
                    planner.records(s, "business"), body.invoice, "invoice"
                )
                if body.profile == "business"
                else studio.outstanding(planner.records(s, body.profile), body.invoice)
            )
        )
        target["invoice"] = body.invoice
    old = s.rows(wallet, c.kind == "address", c.details == target)
    a = (
        old[0]
        if old
        else s.add(wallet, id="fin-" + new_id()[:16], kind="address", details=target)
    )
    expires = now() + timedelta(hours=body.hours)
    r = events(
        s,
        "request",
        handle=a.id,
        amount=body.amount,
        note=body.note,
        expires=expires.isoformat(),
    )
    return s.save(
        dict(
            handle=a.id, code=f"FIN1:INR:{a.id}:{r.id}", expires=expires, reference=r.id
        )
    )


class Lookup(Input):
    code: str = Field(min_length=1, max_length=128)


def lookup(s, code, lock=False):
    from . import business, planner, studio

    if re.fullmatch(r"fin-[0-9a-f]{16}", code):
        a, public = address(s, code, lock)
        require(not a.details.get("invoice"), "Use an invoice QR code")
        return public
    require(
        re.fullmatch(r"FIN1:INR:fin-[0-9a-f]{16}:[0-9a-f]{32}", code),
        "Use a FINsight INR code. UPI and other formats are unsupported.",
    )
    _, _, handle, key = code.split(":")
    a, public = address(s, handle, lock)
    r = find(s, key, "request")
    d = r.details
    require(
        r.uid == a.uid
        and d["handle"] == handle
        and not d.get("used")
        and datetime.fromisoformat(d["expires"]) > now(),
        "Request expired, mismatched or already paid.",
    )
    if public["profile"] == "business":
        receiver = Store(SimpleNamespace(id=a.uid), s.db)
        require(
            d["amount"]
            <= business.outstanding(
                planner.records(receiver, "business"), a.details["invoice"], "invoice"
            ),
            "Invoice balance changed",
        )
    elif a.details.get("invoice"):
        receiver = Store(SimpleNamespace(id=a.uid), s.db)
        require(
            d["amount"]
            <= studio.outstanding(
                planner.records(receiver, public["profile"]), a.details["invoice"]
            ),
            "Invoice balance changed",
        )
    return public | d | dict(reference=key)


@router.post("/lookup")
def verify(body: Lookup, s: Store = Depends()):
    public = lookup(s, body.code)
    # Invoice-bound handles require a fresh request for every payment.
    if find(s, public["handle"], "address").details.get("invoice"):
        return public | {"invoiceOnly": True}
    return public


class Contact(Input):
    handle: Key
    label: Name
    action: Literal["save", "favourite", "remove"]


@router.post("/contact")
def contact(body: Contact, s: Store = Depends()):
    rows = s.rows(
        wallet, c.kind == "contact", c.details["handle"].astext == body.handle
    )
    if body.action == "remove":
        if rows:
            s.db.execute(wallet.delete().where(c.uid == s.uid, c.id == rows[0].id))
    else:
        recipient, public = address(s, body.handle)
        require(
            not recipient.details.get("invoice"),
            "Invoice codes cannot be saved as beneficiaries.",
        )
        details = public | dict(label=body.label, favourite=body.action == "favourite")
        if rows:
            s.update(wallet, rows[0].id, details=details)
        else:
            s.add(wallet, kind="contact", details=details)
    return s.save(dict(ok=True))


@router.get("/home")
def home(s: Store = Depends()):
    contacts = [r.details for r in s.rows(wallet, c.kind == "contact")]
    recent = {}
    for r in s.rows(wallet, c.kind == "sent"):
        d = r.details
        if d.get("invoiceOnly"):
            continue
        item = recent.setdefault(
            d["handle"], dict(handle=d["handle"], name=d["name"], count=0)
        )
        item["count"] += 1
    return dict(
        accounts=[
            dict(key=a.id, name=a.name, balance=a.balance, updated=a.updated)
            for a in s.rows(accounts, accounts.c.status == "active")
        ],
        contacts=contacts,
        recent=list(recent.values())[:8],
        frequent=sorted(recent.values(), key=lambda v: -v["count"])[:8],
        operators=operators,
        categories=categories,
        plans=[dict(name=k, amount=v[0], detail=v[1]) for k, v in plans.items()],
    )


class Order(Input):
    id: Key
    account: Key
    kind: Literal["recipient", "recharge", "bill"]
    amount: Amount
    code: str = Field(default="", max_length=128)
    note: Name = "Payment"
    provider: Name | None = None
    customer: str = Field(default="", max_length=32)
    plan: Name | None = None
    service: Literal["Prepaid", "Postpaid"] | None = None
    due: datetime | None = None


def intent(s, key):
    return (
        s.db.execute(
            s.query(wallet).where(c.kind == "intent", c.details["id"].astext == key)
        )
        .mappings()
        .first()
    )


@router.post("/review")
def review(body: Order, s: Store = Depends()):
    from . import ledger

    value = body.model_dump(mode="json")
    old = intent(s, body.id)
    if old:
        require(old.details["order"] == value, "Payment reference conflict.")
        return s.one(payments, body.id)
    require(not s.one(payments, body.id, True), "Payment reference already used.")
    note = body.note
    public = {}
    bill = None
    if body.kind == "recipient":
        public = lookup(s, body.code)
        require(
            public.get("amount") in (None, body.amount), "Requested amount changed."
        )
        name = (
            public["name"][:54] + " · " + public["profile"] + " · " + public["handle"]
        )
        note = public.get("note", note)
    elif body.kind == "recharge":
        require(
            body.provider in operators
            and body.plan in plans
            and body.service
            and re.fullmatch("[6-9][0-9]{9}", body.customer),
            "Check operator, plan and mobile number.",
        )
        require(body.amount == plans[body.plan][0], "Choose a current plan.")
        name = body.provider
        note = f"{body.service} · {body.customer} · {body.plan} · {plans[body.plan][1]}"
    else:
        require(
            body.provider in categories
            and re.fullmatch("[a-zA-Z0-9_-]{1,32}", body.customer)
            and body.due
            and body.due.tzinfo
            and 1900 <= body.due.year <= 9900,
            "Check bill details.",
        )
        name = f"Demo {body.provider}"
        note = f"{name} · {body.customer}"
        bill = s.add(
            bills,
            name=note,
            amount=body.amount,
            frequency="once",
            category=body.provider,
            due=body.due,
            anchor=body.due.day,
        ).id
    row = ledger.review(
        s,
        dict(
            id=body.id,
            account=body.account,
            amount=body.amount,
            description=note,
            recipient=name,
            bill=bill,
        ),
    )
    events(s, "intent", id=body.id, order=value, public=public)
    return s.save(row)


def settle(s, p, order):
    from . import planner

    d = order.details
    if d["order"]["kind"] != "recipient":
        return
    public = lookup(s, d["order"]["code"], True)
    require(public == d["public"], "Recipient changed. Cancel this review.")
    a = find(s, public["handle"], "address")
    ref = new_id()
    if a.details["account"]:
        row = (
            s.db.execute(
                transactions.insert()
                .values(
                    uid=a.uid,
                    id=ref,
                    account=a.details["account"],
                    kind="income",
                    amount=p.amount,
                    date=now(),
                    description="FINsight receipt",
                    category="Received",
                    merchant="FINsight",
                    source="payment",
                )
                .returning(transactions)
            )
            .mappings()
            .one()
        )
        s.db.execute(
            accounts.update()
            .where(accounts.c.uid == a.uid, accounts.c.id == row.account)
            .values(balance=accounts.c.balance + p.amount, updated=now())
        )
    elif public["profile"] == "business":
        receiver = Store(SimpleNamespace(id=a.uid), s.db)
        rows = planner.records(receiver, "business")
        require(len(rows) < 5000)
        require(
            not any(r.details.get("reference") == public["reference"] for r in rows),
            "Reference already recorded",
        )
        receiver.add(
            planner.plans,
            id=ref,
            profile="business",
            kind="collect",
            sequence=len(rows) + 1,
            details=dict(
                parent=a.details["invoice"],
                amount=p.amount,
                method="QR",
                reference=public["reference"],
            ),
        )
        ref = "plan-" + ref
        receiver.add(
            work_entries,
            id=ref,
            profile="business",
            kind="receipt",
            label="Invoice QR receipt",
            amount=p.amount,
            posted=now(),
        )
    elif a.details.get("invoice"):
        from . import studio

        receiver = Store(SimpleNamespace(id=a.uid), s.db)
        profile = public["profile"]
        rows = planner.records(receiver, profile)
        payment = dict(
            parent=a.details["invoice"],
            amount=p.amount,
            method="QR",
            reference=public["reference"],
        )
        entry = studio.settlement(receiver, profile, rows, payment)
        receiver.add(
            planner.plans,
            id=ref,
            profile=profile,
            kind="x_payment",
            sequence=len(rows) + 1,
            details=payment,
        )
        ref = entry
    else:
        s.db.execute(
            work_entries.insert().values(
                uid=a.uid,
                id=ref,
                profile="merchant",
                kind="sale",
                label="QR sale " + ref[:10],
                amount=p.amount,
                posted=now(),
            )
        )
    if "reference" in public:
        r = find(s, public["reference"], "request")
        s.db.execute(
            wallet.update()
            .where(c.id == r.id)
            .values(details=r.details | {"used": True}, updated=now())
        )
    events(
        s,
        "sent",
        id=p.id,
        handle=a.id,
        name=public["name"],
        receipt=ref,
        invoiceOnly=bool(a.details.get("invoice")),
    )
    s.db.execute(
        wallet.insert().values(
            uid=a.uid,
            id=new_id(),
            kind="received",
            details=dict(
                entry=ref,
                amount=p.amount,
                profile=public["profile"],
                reference=public.get("reference", ref),
            ),
        )
    )


@router.get("/history")
def history(term: str = "", status: str = "", page: int = 0, s: Store = Depends()):
    require(0 <= page <= 100000 and len(term) <= 100)
    t = payments.c
    q = s.query(payments)
    if status:
        q = q.where(t.status == status)
    if term:
        q = q.where(
            or_(
                *(
                    v.icontains(term, autoescape=True)
                    for v in (t.recipient, t.description, t.id)
                )
            )
        )
    rows = (
        s.db.execute(q.order_by(t.created.desc(), t.id).offset(page * 20).limit(21))
        .mappings()
        .all()
    )
    return dict(
        items=[
            dict(
                id=r.id,
                name=r.recipient,
                amount=r.amount,
                status=r.status,
                note=r.description,
                created=r.created,
                updated=r.updated,
                entry=r.entry,
            )
            for r in rows[:20]
        ],
        more=len(rows) > 20,
    )


@router.get("/receipt/{key}")
def receipt(key: str, s: Store = Depends()):
    p = s.one(payments, key)
    details = intent(s, key)
    public = details.details["public"] if details else {}
    log = s.rows(wallet, c.kind == "audit", c.details["id"].astext == key)
    timeline = [dict(status=r.details["status"], date=r.created) for r in reversed(log)]
    if not timeline or timeline[0]["status"] != "pending":
        timeline.insert(0, dict(status="pending", date=p.created))
    if timeline[-1]["status"] != p.status:
        timeline.append(dict(status=p.status, date=p.updated))
    return dict(
        id=p.id,
        account=s.one(accounts, p.account).name,
        name=p.recipient,
        note=p.description,
        amount=p.amount,
        status=p.status,
        entry=p.entry,
        handle=public.get("handle"),
        reference=public.get("reference"),
        timeline=timeline,
        issues=[
            dict(status=x.details["status"], note=x.details["note"], date=x.created)
            for x in reversed(issues(s, key))
        ],
    )


@router.get("/incoming/{profile}")
def incoming(
    profile: Literal["personal", "merchant"], page: int = 0, s: Store = Depends()
):
    require(0 <= page <= 100000)
    q = s.query(wallet).where(
        c.kind == "received", c.details["profile"].astext == profile
    )
    rows = (
        s.db.execute(q.order_by(c.created.desc(), c.id).offset(page * 20).limit(21))
        .mappings()
        .all()
    )
    return dict(
        items=[dict(**r.details, date=r.created) for r in rows[:20]],
        more=len(rows) > 20,
    )


@router.get("/request/{key}")
def request_state(key: Key, s: Store = Depends()):
    row = s.one(wallet, key)
    require(row.kind == "request")
    if row.details.get("used"):
        return {"state": "paid"}
    expired = datetime.fromisoformat(row.details["expires"]) <= now()
    return {"state": "expired" if expired else "pending"}


class Limits(Input):
    single: Amount | None = None
    daily: Amount | None = None
    revision: int = Field(strict=True, ge=0)


@router.get("/limits")
def limits(s: Store = Depends()):
    from sqlalchemy import func

    from .ledger import zone

    latest = (
        s.db.execute(
            s.query(wallet)
            .where(c.kind == "limits")
            .order_by(c.created.desc(), c.id)
            .limit(1)
        )
        .mappings()
        .first()
    )
    caps = latest.details if latest else dict(single=None, daily=None, revision=0)
    start = now().astimezone(zone).replace(hour=0, minute=0, second=0, microsecond=0)
    spent = s.db.scalar(
        select(func.sum(payments.c.amount)).where(
            payments.c.uid == s.uid,
            payments.c.status == "successful",
            payments.c.updated >= start,
            payments.c.updated < start + timedelta(days=1),
        )
    )
    return dict(**caps, spent=int(spent or 0))


@router.post("/limits")
def update_limits(body: Limits, s: Store = Depends()):
    require(
        body.revision == limits(s)["revision"],
        "Payment limits changed. Reopen settings.",
    )
    require(
        not body.single or not body.daily or body.single <= body.daily,
        "Single limit exceeds daily limit",
    )
    events(
        s, "limits", single=body.single, daily=body.daily, revision=body.revision + 1
    )
    return s.save({"ok": True})


class Issue(Input):
    action: Literal["open", "review", "resolve", "reopen"] | None = None
    note: Name
    version: int = Field(strict=True, ge=0)


def issues(s, key):
    return s.rows(wallet, c.kind == "issue", c.details["payment"].astext == key)


@router.post("/issue/{key}")
def issue(key: str, body: Issue, s: Store = Depends()):
    payment = s.one(payments, key)
    require(payment.status == "successful", "Choose a successful payment")
    history = issues(s, key)
    require(
        len(history) == body.version and len(history) < 50,
        "Review changed or reached its history limit",
    )
    last = history[0].details["status"] if history else "New"
    action = body.action or ("resolve" if history else "open")
    stage = {
        "New": {"open": "Flagged"},
        "Flagged": {"review": "Investigating", "resolve": "Resolved"},
        "Investigating": {"resolve": "Resolved"},
        "Resolved": {"reopen": "Flagged"},
    }[last].get(action)
    require(stage, "Check the latest issue status")
    events(
        s,
        "issue",
        payment=key,
        note=body.note,
        status=stage,
    )
    return s.save({"ok": True})
