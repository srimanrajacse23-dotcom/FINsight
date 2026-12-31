import base64
from datetime import date, datetime, time, timedelta
from typing import Annotated, Literal

from fastapi import APIRouter, Body, Depends, Query, UploadFile
from pydantic import AwareDatetime
from sqlalchemy import case, func, or_, select

from . import continuity, household, review_tools
from . import history as pages
from . import ledger as l
from . import models as m
from . import schemas as f
from .documents import limit, policy_values, public, storage
from .intelligence.forecast import commitments
from .personal_plan import ensure_editable
from .repository import Store, require

router = APIRouter()
router.include_router(pages.router)
router.include_router(continuity.router)
router.include_router(household.router)
router.include_router(review_tools.router)


def budget_rows(s):
    allocations = {}
    for c in s.rows(m.categories):
        allocations.setdefault(c.budget, {})[c.name] = c.amount
    return [dict(b, allocations=allocations.get(b.id, {})) for b in s.rows(m.budgets)]


def ledger_page(s, offset, metadata=None):
    c = m.transactions.c
    count, version = metadata or pages.revision(s)
    rows = (
        s.db.execute(
            s.query(m.transactions)
            .order_by(c.created.desc(), c.id)
            .offset(offset)
            .limit(200)
        )
        .mappings()
        .all()
    )
    return dict(transactions=rows, version=version, more=offset + len(rows) < count)


@router.get("/snapshot/history")
def snapshot_history(offset: int = Query(ge=0), s: Store = Depends()):
    return ledger_page(s, offset)


def schedule_version(s):
    b = m.bills.c
    count, latest = s.db.execute(
        select(func.count(), func.max(b.updated)).where(b.uid == s.uid)
    ).one()
    return f"{l.period()[0].date()}:{count}:{latest}:{pages.payment_revision(s)}"


def bill_page(s, offset):
    b = m.bills.c
    successor = m.bills.alias("successor").c
    p = m.payments.c
    next_exists = (
        select(successor.id)
        .where(
            successor.uid == b.uid,
            successor.id == b.id + "+",
            successor.status != "archived",
        )
        .exists()
    )
    pending = (
        select(p.id)
        .where(p.uid == b.uid, p.bill == b.id, p.status == "pending")
        .order_by(p.created.desc(), p.id)
        .limit(1)
        .scalar_subquery()
    )
    return (
        s.db.execute(
            select(
                b.id,
                b.name,
                b.amount,
                b.due,
                b.frequency,
                b.anchor,
                next_exists.label("has_successor"),
                pending.label("pending_id"),
            )
            .where(b.uid == s.uid, b.status == "active")
            .order_by(b.due, b.id)
            .offset(offset)
            .limit(10)
        )
        .mappings()
        .all()
    )


@router.get("/history/schedules")
def schedules(version: str, offset: int = Query(ge=0), s: Store = Depends()):
    require(version == schedule_version(s), "Schedules changed. Refresh the ledger.")
    return dict(bills=bill_page(s, offset))


@router.get("/snapshot")
def snapshot(
    s: Store = Depends(),
    compact: bool = False,
    paged: bool = False,
    lean: bool = False,
    schedules: bool = False,
):
    start, end = l.period()
    accounts = s.rows(m.accounts)
    bills = s.rows(m.bills, m.bills.c.status != "archived")
    count, version = pages.revision(s)
    activity = (
        pages.compact(s, accounts, bills, start, end, version)
        if (compact and count > 200)
        or (paged and any(b.status == "paid" for b in bills))
        else ledger_page(s, 0, (count, version))
    )
    if paged:
        ids = {b.id for b in bills}
        active = [b for b in bills if b.status == "active"]
        if schedules:
            amounts, _ = commitments(active, end.date(), ids)
            activity["schedule"] = dict(
                version=schedule_version(s),
                total=len(active),
                reserved=sum(amounts.values()),
            )
            bills = bill_page(s, 0)
        else:
            bills = [dict(b, has_successor=b.id + "+" in ids) for b in active]
        if "summary" in activity:
            activity["summary"]["paid"] = []
        activity["payment_version"] = pages.payment_revision(s)
        pending = m.payments.c
        if schedules:
            payments = []
        elif lean:
            # Match legacy newest-first review selection, without sending full payment rows.
            review_ids = {}
            for bill_id, payment_id in s.db.execute(
                select(pending.bill, pending.id)
                .where(
                    pending.uid == s.uid,
                    pending.status == "pending",
                    pending.bill.is_not(None),
                )
                .order_by(pending.created.desc(), pending.id)
            ):
                review_ids.setdefault(bill_id, payment_id)
            bills = [
                {
                    **{
                        key: b[key]
                        for key in (
                            "id",
                            "name",
                            "amount",
                            "due",
                            "frequency",
                            "anchor",
                            "has_successor",
                        )
                    },
                    "pending_id": review_ids.get(b["id"]),
                }
                for b in bills
            ]
            payments = []
        else:
            payments = s.rows(
                m.payments,
                pending.status == "pending",
                pending.bill.in_(
                    select(m.bills.c.id).where(
                        m.bills.c.uid == s.uid, m.bills.c.status == "active"
                    )
                ),
            )
    else:
        payments = s.rows(m.payments)
    policies = [public(p) for p in s.rows(m.policies, m.policies.c.status == "active")]
    visible = {p["id"] for p in policies}
    if not paged:
        bills = [b for b in bills if b.status in ("active", "paid")]
    return dict(
        uid=s.uid,
        start=start,
        end=end,
        accounts=accounts,
        **activity,
        budgets=budget_rows(s),
        bills=bills,
        goals=s.rows(m.goals),
        payments=payments,
        policies=policies,
        attachments=list(
            s.db.scalars(
                select(m.documents.c.policy).where(
                    m.documents.c.uid == s.uid, m.documents.c.policy.in_(visible)
                )
            )
        ),
    )


def resource(path, t):
    @router.get("/" + path, name="list_" + path)
    def listing(
        s: Store = Depends(),
        offset: int = Query(0, ge=0),
        limit: int = Query(50, ge=1, le=200),
    ):
        return [
            public(r)
            for r in s.db.execute(
                s.query(t)
                .order_by(t.c.created.desc(), t.c.id)
                .limit(limit)
                .offset(offset)
            ).mappings()
        ]

    @router.get("/" + path + "/{key}", name="get_" + path)
    def get(key: str, s: Store = Depends()):
        return public(s.one(t, key))

    if t != m.payments:

        @router.post("/" + path + "/{key}/archive", name="archive_" + path)
        def archive(key: str, s: Store = Depends()):
            row = s.active(t, key)
            if t == m.bills:
                ensure_editable(s, row)
                l.verify_no_review(s, key)
            if t == m.accounts:
                require(
                    not row.balance and len(s.rows(t, t.c.status == "active")) > 1,
                    "Keep one active account and clear the balance first",
                )
            return s.save(public(s.update(t, key, status="archived")))


@router.get("/bills/upcoming")
def upcoming(s: Store = Depends()):
    return sorted(s.rows(m.bills, m.bills.c.status == "active"), key=lambda r: r.due)


for path, t in [
    ("accounts", m.accounts),
    ("bills", m.bills),
    ("goals", m.goals),
    ("insurance", m.policies),
    ("payments", m.payments),
]:
    resource(path, t)


@router.post("/accounts")
def account(body: f.Account, s: Store = Depends()):
    return s.save(s.add(m.accounts, **body.model_dump(), balance=body.opening))


@router.put("/accounts/{key}")
def rename(key: str, body: f.Rename, s: Store = Depends()):
    s.active(m.accounts, key)
    return s.save(s.update(m.accounts, key, name=body.name))


@router.get("/transactions")
def history(
    start: AwareDatetime | None = None,
    end: AwareDatetime | None = None,
    kind: str | None = None,
    category: str | None = None,
    account: str | None = None,
    merchant: str | None = None,
    status: str | None = None,
    oldest: bool = False,
    offset: int = Query(0, ge=0),
    limit: int = Query(50, ge=1, le=200),
    s: Store = Depends(),
):
    c = m.transactions.c
    q = s.query(m.transactions)
    for k, v in [(c.kind, kind), (c.category, category), (c.status, status)]:
        if v:
            q = q.where(k == v)
    if start:
        q = q.where(c.date >= start)
    if end:
        q = q.where(c.date < end)
    if account:
        q = q.where(or_(c.account == account, c.destination == account))
    if merchant:
        q = q.where(c.merchant.icontains(merchant, autoescape=True))
    return (
        s.db.execute(
            q.order_by(c.date if oldest else c.date.desc(), c.id)
            .limit(limit)
            .offset(offset)
        )
        .mappings()
        .all()
    )


@router.get("/transactions/{key}")
def transaction(key: str, s: Store = Depends()):
    return s.one(m.transactions, key)


@router.post("/transactions")
def post(body: f.NewEntry, s: Store = Depends()):
    row = l.post(s, body)
    if body.id:
        owner = s.one(m.profiles, s.uid, True)
        if owner and body.id in owner.preferences.get("drafts", {}):
            drafts = dict(owner.preferences["drafts"])
            drafts.pop(body.id)
            s.update(
                m.profiles, s.uid, preferences=owner.preferences | {"drafts": drafts}
            )
    return s.save(row)


@router.put("/transactions/{key}")
def edit(key: str, body: f.EditEntry, s: Store = Depends()):
    return s.save(l.change(s, key, body.revision, body))


@router.post("/transactions/{key}/reverse")
def reverse(key: str, revision: int, s: Store = Depends()):
    return s.save(l.change(s, key, revision))


@router.get("/budgets")
def budgets(s: Store = Depends()):
    return budget_rows(s)


@router.get("/budgets/{key}")
def budget(key: str, s: Store = Depends()):
    row = s.one(m.budgets, key)
    return dict(
        row,
        allocations={
            c.name: c.amount for c in s.rows(m.categories, m.categories.c.budget == key)
        },
    )


@router.get("/budgets/{key}/summary")
def summary(key: str, s: Store = Depends()):
    b = s.one(m.budgets, key)
    c = m.transactions.c
    totals = {}
    for t in s.rows(
        m.transactions,
        c.date >= b.start,
        c.date < b.end,
        c.status == "posted",
        c.kind.in_(["expense", "refund"]),
    ):
        totals[t.category] = totals.get(t.category, 0) + t.amount * (
            1 if t.kind == "expense" else -1
        )
    return dict(
        spent=sum(totals.values()),
        categories=totals,
        remaining=b.amount - sum(totals.values()),
    )


def write_budget(s, body, key=None):
    require(sum(body.allocations.values()) <= body.amount, "Allocations exceed budget")
    start, end = l.period()
    if key:
        require(s.active(m.budgets, key).start == start)
        s.update(m.budgets, key, name=body.name, amount=body.amount)
        s.db.execute(
            m.categories.delete().where(
                m.categories.c.uid == s.uid, m.categories.c.budget == key
            )
        )
    else:
        key = s.add(
            m.budgets, name=body.name, amount=body.amount, start=start, end=end
        ).id
    for name, amount in body.allocations.items():
        s.add(m.categories, budget=key, name=name, amount=amount)
    return s.save(budget(key, s))


@router.post("/budgets")
def new_budget(body: f.Budget, s: Store = Depends()):
    return write_budget(s, body)


@router.put("/budgets/{key}")
def update_budget(key: str, body: f.Budget, s: Store = Depends()):
    return write_budget(s, body, key)


@router.post("/budgets/{key}/archive")
def archive_budget(key: str, s: Store = Depends()):
    s.active(m.budgets, key)
    return s.save(s.update(m.budgets, key, status="archived"))


def bill_values(body):
    require(1900 <= body.due.year <= 9900)
    return dict(**body.model_dump(), anchor=body.due.astimezone(l.zone).day)


@router.post("/bills")
def bill(body: f.Bill, s: Store = Depends()):
    return s.save(s.add(m.bills, **bill_values(body)))


@router.put("/bills/{key}")
def update_bill(key: str, body: f.Bill, s: Store = Depends()):
    ensure_editable(s, s.active(m.bills, key))
    l.verify_no_review(s, key)
    return s.save(s.update(m.bills, key, **bill_values(body)))


@router.post("/bills/{key}/pay")
def pay_bill(key: str, body: f.Settlement, s: Store = Depends()):
    b = s.one(m.bills, key)
    l.review(
        s,
        dict(
            **body.model_dump(),
            bill=key,
            amount=b.amount,
            description=b.name,
            recipient=b.name,
        ),
    )
    return s.save(l.resolve(s, body.id))


@router.post("/goals")
def goal(body: f.Goal, s: Store = Depends()):
    return s.save(s.add(m.goals, **body.model_dump()))


@router.put("/goals/{key}")
def update_goal(key: str, body: f.Goal, s: Store = Depends()):
    require(body.target >= s.active(m.goals, key).saved)
    return s.save(s.update(m.goals, key, **body.model_dump()))


@router.post("/goals/{key}/contribute")
def contribute(key: str, body: f.Contribution, s: Store = Depends()):
    return s.save(l.contribute(s, key, body.amount))


@router.get("/goals/{key}/progress")
def progress(key: str, s: Store = Depends()):
    g = s.one(m.goals, key)
    return dict(target=g.target, saved=g.saved, remaining=g.target - g.saved)


@router.post("/goals/{key}/complete")
def complete(key: str, s: Store = Depends()):
    g = s.active(m.goals, key)
    require(g.target == g.saved)
    return s.save(s.update(m.goals, key, status="complete"))


@router.post("/insurance")
def policy(body: f.NewPolicy, s: Store = Depends()):
    row = s.add(
        m.policies, **policy_values(f.Policy(**body.model_dump(exclude={"image"})))
    )
    if body.image is not None:
        try:
            raw = base64.b64decode(body.image, validate=True)
        except ValueError:
            require(False, "Invalid document")
        storage.put(
            s, row.id, raw, "image/png" if raw.startswith(b"\x89PNG") else "image/jpeg"
        )
    return s.save(public(row))


@router.put("/insurance/{key}")
def update_policy(key: str, body: f.Policy, s: Store = Depends()):
    s.active(m.policies, key)
    return s.save(public(s.update(m.policies, key, **policy_values(body))))


@router.post("/insurance/{key}/document")
def upload(key: str, file: UploadFile, s: Store = Depends()):
    return s.save(storage.put(s, key, file.file.read(limit + 1), file.content_type))


@router.get("/insurance/{key}/document")
def download(key: str, s: Store = Depends()):
    return storage.get(s, key)


@router.post("/payments")
def payment(body: f.Payment, s: Store = Depends()):
    return s.save(l.review(s, body.model_dump()))


@router.get("/payments/{key}/review")
def review(key: str, s: Store = Depends()):
    return s.one(m.payments, key)


@router.post("/payments/{key}/confirm")
def confirm(key: str, s: Store = Depends()):
    return s.save(l.resolve(s, key))


@router.post("/payments/{key}/cancel")
def cancel(key: str, s: Store = Depends()):
    return s.save(l.resolve(s, key, True))


@router.get("/schedule/calendar")
def calendar(s: Store = Depends()):
    rows = s.rows(m.bills, m.bills.c.status.in_(("active", "paused")))
    return dict(
        bills=[
            {k: b[k] for k in ("id", "name", "due", "amount", "frequency", "status")}
            for b in sorted(rows, key=lambda b: (b.due, b.id))
        ]
    )


@router.post("/schedule/{key}/{action}")
def reschedule(
    key: str, action: Literal["pause", "resume", "skip", "end"], s: Store = Depends()
):
    b = s.one(m.bills, key)
    ensure_editable(s, b)
    l.verify_no_review(s, key)
    require(
        b.status == ("paused" if action == "resume" else "active"),
        "Schedule changed. Refresh first.",
    )
    if action == "skip":
        require(b.frequency != "once", "Only recurring bills can skip a cycle")
        l.successor(s, b)
    status = {"skip": "skipped", "pause": "paused", "resume": "active", "end": "ended"}[
        action
    ]
    s.update(m.bills, key, status=status)
    return s.save(dict(status=status))


@router.post("/transactions/batch/add")
def batch(
    body: Annotated[list[f.NewEntry], Body(min_length=1, max_length=100)],
    s: Store = Depends(),
):
    require(len({b.id for b in body}) == len(body), "Duplicate references")
    for entry in body:
        require(
            entry.id
            and entry.status == "posted"
            and entry.kind in ("income", "expense")
        )
        l.post(s, entry)
    return s.save(dict(count=len(body)))


class Renewal(f.Input):
    renewal: AwareDatetime
    expiry: AwareDatetime
    premium: f.Amount


@router.post("/insurance/{key}/renew")
def renew(key: str, body: Renewal, s: Store = Depends()):
    p = s.active(m.policies, key)
    require(
        p.start <= body.renewal <= body.expiry and body.expiry > p.expiry,
        "Extend expiry and check renewal date",
    )
    s.update(m.policies, key, **body.model_dump())
    return s.save(dict(ok=True))


@router.post("/insurance/{key}/premium")
def premium(key: str, s: Store = Depends()):
    p = s.active(m.policies, key)
    bill_id = f"premium-{key}-{p.renewal.date().isoformat()}"
    if not s.one(m.bills, bill_id, True):
        s.add(
            m.bills,
            id=bill_id,
            name=p.provider[:80] + " premium",
            amount=p.premium,
            due=p.renewal,
            anchor=p.renewal.astimezone(l.zone).day,
            category="Insurance",
            frequency="once",
        )
    return s.save(dict(id=bill_id))


@router.get("/reconcile/{key}")
def reconcile(key: str, day: date, s: Store = Depends()):
    account = s.one(m.accounts, key)
    require(
        date(1900, 1, 1) <= day <= l.now().astimezone(l.zone).date(),
        "Select a past or current day.",
    )
    end = datetime.combine(day + timedelta(days=1), time.min, l.zone)
    c = m.transactions.c
    delta = case(
        (c.destination == key, c.amount),
        (c.kind.in_(("income", "refund")), c.amount),
        else_=-c.amount,
    )
    change = s.db.scalar(
        select(func.sum(delta)).where(
            c.uid == s.uid,
            c.status == "posted",
            c.date < end,
            or_(c.account == key, c.destination == key),
        )
    )
    total = account.opening + int(change or 0)
    require(abs(total) <= 9007199254740991)
    return dict(total=total)


@router.get("/export/ledger")
def export_ledger(s: Store = Depends()):
    """Explicit portable core ledger. Omit authentication, vault and protected identifiers."""
    tables = [
        m.accounts,
        m.transactions,
        m.payments,
        m.work_entries,
        m.budgets,
        m.categories,
        m.goals,
        m.bills,
    ]
    return {
        t.name: [{k: v for k, v in row.items() if k != "uid"} for row in s.rows(t)]
        for t in tables
    }
