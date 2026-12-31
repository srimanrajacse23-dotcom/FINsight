from calendar import monthrange
from datetime import timedelta
from zoneinfo import ZoneInfo

from .models import accounts, bills, goals, payments, wallet
from .models import transactions as tx
from .repository import new_id, now, require
from .wallet import events, intent, settle

zone = ZoneInfo("Asia/Kolkata")


def shift(d, n, anchor):
    month = d.month - 1 + n
    y, m = d.year + month // 12, month % 12 + 1
    return d.replace(year=y, month=m, day=min(anchor, monthrange(y, m)[1]))


def period():
    start = (
        now().astimezone(zone).replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    )
    return start, shift(start, 1, 1)


def check_entry(s, v):
    source = s.active(accounts, v["account"])
    require(v["date"] <= now() and v["date"].year >= 1900, "Check transaction date")
    require((v["kind"] == "transfer") == (v["destination"] is not None))
    require((v["kind"] == "refund") == (v["expense"] is not None))
    if v["destination"]:
        s.active(accounts, v["destination"])
        require(v["destination"] != v["account"])
        require(source.balance >= v["amount"], "Insufficient transfer balance")
    if v["expense"]:
        e = s.one(tx, v["expense"])
        require(
            e.kind == "expense"
            and e.status == "posted"
            and e.account == v["account"]
            and e.date <= v["date"],
            "Invalid refund",
        )
        used = sum(
            r.amount for r in s.rows(tx, tx.c.expense == e.id, tx.c.status == "posted")
        )
        require(used + v["amount"] <= e.amount, "Excess refund")
        v["category"] = e.category


def adjust(s, row, sign=1):
    if row.status != "posted":
        return
    delta = sign * row.amount
    if row.kind in ("expense", "transfer"):
        delta = -delta
    s.update(accounts, row.account, balance=accounts.c.balance + delta)
    if row.destination:
        s.update(accounts, row.destination, balance=accounts.c.balance - delta)


def post(s, body):
    v = body.model_dump(exclude_none=False)
    key = v.pop("id") or new_id()
    existing = s.one(tx, key, True)
    if existing:
        check_entry_identity = dict(v)
        if existing.kind == "refund":
            check_entry_identity.pop("category")
        require(
            existing.source == "manual"
            and all(existing[k] == val for k, val in check_entry_identity.items()),
            "Request ID already used",
        )
        return existing
    check_entry(s, v)
    row = s.add(tx, id=key, source="manual", **v)
    adjust(s, row)
    return row


def change(s, key, revision, body=None):
    row = s.one(tx, key)
    require(
        row.revision == revision and row.status == "posted",
        "Transaction changed. Reload first.",
    )
    require(
        not s.rows(tx, tx.c.expense == key, tx.c.status == "posted"),
        "Reverse refunds first",
    )
    if row.source == "payment":
        require(
            not s.rows(
                wallet,
                wallet.c.kind == "received",
                wallet.c.details["entry"].astext == key,
            ),
            "Received transfers cannot be reversed independently.",
        )
    s.active(accounts, row.account)
    if row.destination:
        target = s.active(accounts, row.destination)
        require(target.balance >= row.amount, "Insufficient balance to undo transfer")
    events(
        s,
        "correction",
        entry=key,
        revision=row.revision,
        title=row.description or row.merchant or row.kind,
        category=row.category,
        amount=row.amount,
        action="Edited" if body else "Reversed",
    )
    adjust(s, row, -1)
    if body:
        require(
            row.source == "manual"
            and row.kind == body.kind
            and row.kind in ("income", "expense")
        )
        v = body.model_dump(exclude={"revision"})
        check_entry(s, v)
        edited = s.update(tx, key, **v, revision=revision + 1)
        adjust(s, edited)
        return edited
    if row.bill:
        s.update(bills, row.bill, status="active")
    for p in s.rows(payments, payments.c.entry == key):
        require(
            not s.rows(
                wallet, wallet.c.kind == "sent", wallet.c.details["id"].astext == p.id
            ),
            "Settled recipient payments cannot be reversed independently.",
        )
        transition(s, p.id, "reversed")
    return s.update(tx, key, status="reversed", revision=revision + 1)


def verify_no_review(s, bill):
    require(
        not s.rows(payments, payments.c.bill == bill, payments.c.status == "pending"),
        "A review is already open. Refresh the bill.",
    )


def review(s, v):
    existing = s.one(payments, v["id"], True)
    if existing:
        require(
            all(existing[k] == value for k, value in v.items()),
            "Payment ID already used",
        )
        return existing
    s.active(accounts, v["account"])
    if v.get("bill"):
        b = s.active(bills, v["bill"])
        verify_no_review(s, b.id)
        require(b.amount == v["amount"])
    row = s.add(payments, **v)
    events(s, "audit", id=row.id, status="pending", amount=row.amount)
    return row


def transition(s, key, status, **values):
    row = s.update(payments, key, status=status, **values)
    events(s, "audit", id=key, status=status, amount=row.amount, entry=row.entry)
    return row


def successor(s, b):
    if b.frequency == "once" or s.one(bills, b.id + "+", True):
        return
    d = b.due.astimezone(zone)
    due = (
        d + timedelta(days=7)
        if b.frequency == "weekly"
        else shift(
            d, {"monthly": 1, "quarterly": 3, "yearly": 12}[b.frequency], b.anchor
        )
    )
    s.add(
        bills,
        id=b.id + "+",
        name=b.name,
        amount=b.amount,
        category=b.category,
        frequency=b.frequency,
        due=due,
        anchor=b.anchor,
    )


def resolve(s, key, cancel=False):
    p = s.one(payments, key)
    if p.status != "pending":
        return p
    if cancel:
        return transition(s, key, "cancelled")
    from .wallet import limits

    caps = limits(s)
    require(
        not caps["single"] or p.amount <= caps["single"],
        "Payment exceeds your single payment limit",
    )
    require(
        not caps["daily"] or p.amount + caps["spent"] <= caps["daily"],
        "Daily payment limit reached",
    )
    account = s.active(accounts, p.account)
    b = s.one(bills, p.bill) if p.bill else None
    if account.balance < p.amount or (
        b and (b.status != "active" or b.amount != p.amount)
    ):
        return transition(s, key, "failed")
    order = intent(s, key)
    if order:
        settle(s, p, order)
    entry = s.add(
        tx,
        account=p.account,
        kind="expense",
        amount=p.amount,
        date=now(),
        bill=p.bill,
        description=p.description,
        merchant=p.recipient,
        category=b.category
        if b
        else "Recharge"
        if order and order.details["order"]["kind"] == "recharge"
        else "Other",
        source="recurring" if b else "payment",
    )
    adjust(s, entry)
    if b:
        s.update(bills, b.id, status="paid")
        successor(s, b)
    return transition(s, key, "successful", entry=entry.id)


def contribute(s, key, amount):
    g = s.active(goals, key)
    require(g.saved + amount <= g.target, "Contribution exceeds target")
    available = sum(a.balance for a in s.rows(accounts)) - sum(
        x.saved for x in s.rows(goals, goals.c.status != "archived")
    )
    require(available >= amount, "Insufficient unreserved balance")
    return s.update(goals, key, saved=g.saved + amount)
