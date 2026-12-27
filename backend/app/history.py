"""Owner-locked dashboard reconciliation and on-demand transaction pages."""

from fastapi import APIRouter, Depends
from pydantic import AwareDatetime, Field
from sqlalchemy import and_, case, func, or_, select

from . import models as m
from .ledger import shift
from .repository import Store, require
from .schemas import Input, Name

router = APIRouter()
tx = m.transactions
c = tx.c


def revision(s):
    count, updated = s.db.execute(
        select(func.count(), func.max(c.updated)).where(c.uid == s.uid)
    ).one()
    return count, f"{count}-{updated}"


def verify_refunds(s):
    # Originals may fall outside both the preview and the reporting months.
    original = tx.alias("original")
    o = original.c
    invalid = (
        select(c.expense)
        .select_from(tx.outerjoin(original, and_(o.uid == c.uid, o.id == c.expense)))
        .where(c.uid == s.uid, c.status == "posted", c.kind == "refund")
        .group_by(c.expense, o.uid, o.id)
        .having(
            or_(
                o.id.is_(None),
                o.status != "posted",
                o.kind != "expense",
                func.bool_or(c.account != o.account),
                func.min(c.date) < o.date,
                func.sum(c.amount) > o.amount,
            )
        )
        .limit(1)
    )
    require(s.db.execute(invalid).first() is None, "Invalid refund history")


def compact(s, accounts, bills, start, end, version):
    verify_refunds(s)
    schedule = {b.id: b.amount for b in bills}
    balances = {a.id: a.opening for a in accounts}
    months = [{} for _ in range(4)]
    boundaries = [shift(start, i, 1) for i in range(-3, 2)]
    paid = []
    income = expense_count = 0
    posted = s.query(tx).where(c.status == "posted")
    recent = (
        s.db.execute(posted.order_by(c.date.desc(), c.id).limit(10)).mappings().all()
    )

    # SUM(bigint) is PostgreSQL numeric. Keep integer paise throughout.
    movements = posted.with_only_columns(
        c.account, c.destination, c.kind, func.sum(c.amount)
    ).group_by(c.account, c.destination, c.kind)
    for account, destination, kind, total in s.db.execute(movements):
        amount = int(total)
        balances[account] += amount if kind in ("income", "refund") else -amount
        if kind == "transfer":
            balances[destination] += amount

    settlements = (
        posted.with_only_columns(c.bill, c.amount, c.kind)
        .where(c.bill.is_not(None))
        .order_by(c.date.desc(), c.id)
    )
    for bill, amount, kind in s.db.execute(settlements):
        require(
            kind == "expense" and schedule.get(bill) == amount,
            "Invalid bill settlement",
        )
        paid.append(bill)

    month = case(*[(c.date < boundaries[i + 1], i) for i in range(3)], else_=3)
    totals = (
        posted.with_only_columns(
            month, c.kind, c.category, func.sum(c.amount), func.count()
        )
        .where(c.date >= boundaries[0], c.date < end)
        .group_by(month, c.kind, c.category)
    )
    for index, kind, category, total, count in s.db.execute(totals):
        if kind == "income" and index == 3:
            income += int(total)
        if kind in ("expense", "refund"):
            amount = int(total) if kind == "expense" else -int(total)
            months[index][category] = months[index].get(category, 0) + amount
            if kind == "expense" and index == 3:
                expense_count += count
    require(
        all(a.balance == balances[a.id] for a in accounts),
        "Account reconciliation failed",
    )
    unusual = None
    if expense_count >= 4:
        costs = posted.where(c.kind == "expense", c.date >= start, c.date < end)
        median = s.db.execute(
            costs.order_by(c.amount).offset((expense_count - 1) // 2).limit(1)
        ).one()
        largest = s.db.execute(
            costs.order_by(c.amount.desc(), c.date.desc(), c.id).limit(1)
        ).one()
        if largest.amount > 3 * median.amount:
            unusual = largest.description
    return dict(
        transactions=recent,
        version=version,
        more=False,
        summary=dict(
            balances=balances,
            months=months,
            income=income,
            paid=paid,
            unusual=unusual,
            categories=list(
                s.db.scalars(
                    select(c.category)
                    .where(c.uid == s.uid)
                    .distinct()
                    .order_by(c.category)
                )
            ),
        ),
    )


class Search(Input):
    term: str = Field(default="", max_length=200, pattern=r"^[^\x00]*$")
    kind: Name | None = None
    category: Name | None = None
    account: Name | None = None
    start: AwareDatetime | None = None
    end: AwareDatetime | None = None
    oldest: bool = False
    offset: int = Field(default=0, ge=0)
    version: Name


@router.post("/history/search")
def search(body: Search, s: Store = Depends()):
    _, version = revision(s)
    require(version == body.version, "Activity changed. Refresh the ledger.")
    query = s.query(tx)
    if body.kind:
        query = query.where(c.kind == body.kind)
    if body.category:
        query = query.where(c.category == body.category)
    if body.account:
        query = query.where(
            or_(c.account == body.account, c.destination == body.account)
        )
    if body.start:
        query = query.where(c.date >= body.start)
    if body.end:
        query = query.where(c.date < body.end)
    if term := body.term.strip():
        fields = [c.description, c.merchant, c.category, c.id, c.kind, c.status]
        names = select(m.accounts.c.id).where(
            m.accounts.c.uid == s.uid,
            m.accounts.c.name.icontains(term, autoescape=True),
        )
        query = query.where(
            or_(
                c.account.in_(names),
                *(f.icontains(term, autoescape=True) for f in fields),
            )
        )
    # The owner lock protects both the count and the page read. Walk from
    # whichever end skips fewer matches, then restore the requested ordering.
    total = s.db.scalar(
        query.with_only_columns(func.count(), maintain_column_froms=True)
    )
    size = min(20, total - body.offset)
    if size <= 0:
        return dict(transactions=[], more=False, total=total)
    remaining = total - body.offset - size
    reverse = remaining < body.offset
    ascending = body.oldest != reverse
    order = (c.date, c.id.desc()) if ascending else (c.date.desc(), c.id)
    skip = remaining if reverse else body.offset
    rows = (
        s.db.execute(query.order_by(*order).offset(skip).limit(size)).mappings().all()
    )
    return dict(
        transactions=rows[::-1] if reverse else rows, more=remaining > 0, total=total
    )


def payment_revision(s):
    p = m.payments.c
    count, updated = s.db.execute(
        select(func.count(), func.max(p.updated)).where(p.uid == s.uid)
    ).one()
    return f"{count}-{updated}"


@router.get("/history/payments")
def payment_history(
    version: str, offset: int = 0, bills_only: bool = False, s: Store = Depends()
):
    require(offset >= 0, "Invalid offset")
    require(version == payment_revision(s), "Payments changed. Refresh the ledger.")
    p, b = m.payments.c, m.bills.c
    query = (
        s.query(m.payments)
        .outerjoin(m.bills, and_(b.uid == p.uid, b.id == p.bill))
        .add_columns(b.due.label("due"), b.frequency.label("frequency"))
    )
    if bills_only:
        query = query.where(p.bill.is_not(None))
    total = s.db.scalar(
        query.with_only_columns(func.count(), maintain_column_froms=True)
    )
    # Reviews stay reachable even when a newer payment has been completed.
    rows = (
        s.db.execute(
            query.order_by((p.status == "pending").desc(), p.created.desc(), p.id)
            .offset(offset)
            .limit(20)
        )
        .mappings()
        .all()
    )
    return dict(payments=rows, total=total)
