"""Owner-scoped accrual journal projected from the existing planner and cash book."""

from collections import Counter
from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends
from sqlalchemy import select

from .auth import now
from .ledger import shift, zone
from .models import plans, users, work_entries
from .repository import Store, require
from .schemas import Amount, Input, Key, Name

router = APIRouter(prefix="/business")


class Event(Input):
    id: Key
    kind: Literal[
        "customer",
        "vendor",
        "edit",
        "draft",
        "revise",
        "issue",
        "cancel",
        "credit",
        "link",
    ]
    parent: Key | None = None
    party: Key | None = None
    name: Name | None = None
    contact: Name | None = None
    amount: Amount | None = None
    due: date | None = None


def day(row):
    return row.created.astimezone(zone).date().isoformat()


def project(rows):
    parties, docs = {}, {}
    for r in rows:
        d = r.details
        k = r.kind
        if k in ("customer", "vendor"):
            parties[r.id] = dict(id=r.id, kind=k, **d)
        elif k == "edit":
            parties[d["parent"]].update(name=d["name"], contact=d.get("contact"))
        elif k in ("draft", "invoice", "payable"):
            docs[r.id] = dict(
                id=r.id,
                kind=k,
                number=f"{'BILL' if k == 'payable' else 'INV'}-{r.sequence:05}",
                issued=None if k == "draft" else day(r),
                paid=0,
                credited=0,
                remaining=d["amount"],
                history=[],
                **d,
            )
        else:
            item = docs[d["parent"]]
            item["history"].append(dict(day=day(r), kind=k, id=r.id, **d))
            if k == "revise":
                item.update(
                    name=d["name"],
                    party=d["party"],
                    amount=d["amount"],
                    remaining=d["amount"],
                    due=d["due"],
                )
            elif k == "issue":
                item.update(kind="invoice", issued=day(r))
            elif k == "link":
                item["party"] = d["party"]
            elif k == "cancel":
                item.update(kind="cancelled", remaining=0)
            elif k == "credit":
                item["credited"] += d["amount"]
                item["remaining"] -= d["amount"]
            else:
                item["paid"] += d["amount"]
                item["remaining"] -= d["amount"]
    return parties, docs


def outstanding(rows, key, kind):
    item = project(rows)[1].get(key)
    require(
        item and item["kind"] == kind and item["remaining"] > 0, "Document is not open"
    )
    return item["remaining"]


@router.post("/events")
def event(body: Event, s: Store = Depends()):
    from .planner import records

    rows = records(s, "business")
    d = body.model_dump(mode="json", exclude={"kind", "id"}, exclude_none=True)
    old = s.one(plans, body.id, True)
    k = body.kind
    if old:
        require((old.profile, old.kind, old.details) == ("business", k, d))
        return {"id": body.id}
    require(len(rows) < 5000)
    parties, docs = project(rows)
    if k in ("customer", "vendor", "edit"):
        require(
            body.name
            and set(d)
            <= ({"name", "contact", "parent"} if k == "edit" else {"name", "contact"})
        )
        if k == "edit":
            require(body.parent in parties)
    elif k in ("draft", "revise"):
        fields = {"party", "name", "amount", "due"}
        if k == "revise":
            fields.add("parent")
            require(
                docs.get(body.parent, {}).get("kind") == "draft",
                "Only drafts may be revised",
            )
        require(
            set(d) == fields and parties.get(body.party, {}).get("kind") == "customer"
        )
    else:
        item = docs.get(body.parent)
        require(item, "Unknown document")
        if k == "link":
            require(
                set(d) == {"party", "parent"}
                and not item.get("party")
                and item["kind"] in ("invoice", "payable")
                and parties.get(body.party, {}).get("kind")
                == ("vendor" if item["kind"] == "payable" else "customer")
            )
        elif k == "credit":
            require(
                set(d) == {"parent", "amount", "name"}
                and body.amount <= outstanding(rows, body.parent, "invoice"),
                "Check credit amount and reason",
            )
        else:
            require(
                set(d) == {"parent"}
                and (
                    item["kind"] == "draft"
                    or (
                        k == "cancel"
                        and item["kind"] in ("invoice", "payable")
                        and not item["paid"]
                        and not item["credited"]
                    )
                ),
                "Cannot change this document",
            )
    s.add(
        plans, id=body.id, profile="business", kind=k, details=d, sequence=len(rows) + 1
    )
    return s.save({"id": body.id})


@router.get("/books")
def books(s: Store = Depends()):
    from .planner import records

    rows = records(s, "business")
    parties, docs = project(rows)
    journal = []
    matched = set()
    cash = {r.id: r for r in s.rows(work_entries, work_entries.c.profile == "business")}
    accounts = [
        "Cash",
        "Bank",
        "Receivables",
        "Payables",
        "Revenue",
        "Direct costs",
        "Overheads",
    ]
    debit, credit = Counter(), Counter()
    today = now().astimezone(zone).date()
    months = {
        shift(today.replace(day=1), -i, 1).isoformat()[:7]: Counter() for i in range(4)
    }

    def post(when, label, dr, cr, amount):
        journal.append(dict(day=when, label=label, debit=dr, credit=cr, amount=amount))
        debit[dr] += amount
        credit[cr] += amount
        m = months.get(when[:7])
        if m is not None:
            for a, sign in ((dr, 1), (cr, -1)):
                if a == "Revenue":
                    m["revenue"] -= sign * amount
                if a in ("Direct costs", "Overheads"):
                    m["expenses"] += sign * amount

    errors = []
    for item in docs.values():
        if not item["issued"]:
            continue
        bill = item["number"].startswith("BILL")
        dr, cr = (
            (item.get("category", "Overheads"), "Payables")
            if bill
            else ("Receivables", "Revenue")
        )
        label = item["number"] + " · " + item["name"]
        post(item["issued"], label, dr, cr, item["amount"])
        for h in item["history"]:
            if h["kind"] in ("cancel", "credit"):
                post(
                    h["day"],
                    h["kind"] + " · " + label,
                    cr,
                    dr,
                    h.get("amount", item["amount"]),
                )
            if h["kind"] in ("collect", "pay"):
                key = "plan-" + h["id"][:80]
                entry = cash.get(key)
                if (
                    not entry
                    or entry.amount != h["amount"]
                    or entry.kind != ("payment" if bill else "receipt")
                    or key in matched
                ):
                    errors.append(item["number"])
                    continue
                matched.add(key)
                account = "Cash" if h.get("method") == "Cash" else "Bank"
                a, b = ("Payables", account) if bill else (account, "Receivables")
                post(h["day"], label, a, b, h["amount"])
    for key, r in cash.items():
        if key not in matched:
            a, b = ("Bank", "Revenue") if r.kind == "receipt" else ("Overheads", "Bank")
            post(r.posted.astimezone(zone).date().isoformat(), r.label, a, b, r.amount)
    balances = {a: debit[a] - credit[a] for a in accounts}
    require(sum(debit.values()) <= 9007199254740991, "Journal limit exceeded")
    revenue = -balances["Revenue"]
    gross = revenue - balances["Direct costs"]
    net = gross - balances["Overheads"]
    funds = balances["Cash"] + balances["Bank"]
    assets = funds + balances["Receivables"]
    liabilities = -balances["Payables"]
    if assets != liabilities + net or any(
        sum(i["remaining"] for i in docs.values() if i["kind"] == k) != value
        for k, value in [("invoice", balances["Receivables"]), ("payable", liabilities)]
    ):
        errors.append("Control totals")
    return dict(
        owner=s.db.scalar(select(users.c.name).where(users.c.id == s.uid)),
        today=today,
        parties=list(parties.values()),
        documents=list(reversed(docs.values())),
        journal=sorted(journal, key=lambda x: x["day"], reverse=True),
        trial=[
            dict(account=a, debit=debit[a], credit=credit[a], balance=balances[a])
            for a in accounts
        ],
        errors=errors,
        matched=len(matched),
        months=months,
        revenue=revenue,
        gross=gross,
        net=net,
        funds=funds,
        assets=assets,
        liabilities=liabilities,
    )
