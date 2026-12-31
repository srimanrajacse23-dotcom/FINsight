"""Read models for the owner’s active workspace. No external model or ledger writes."""

import hashlib
from collections import Counter
from datetime import date, timedelta
from fractions import Fraction
from typing import get_args

from fastapi import APIRouter, Depends, HTTPException
from pydantic import Field, StrictBool
from sqlalchemy import BigInteger, String, case, cast, func, literal, select, union_all

from . import business, personal_plan, planner, studio, work
from . import models as m
from .auth import now
from .intelligence.analytics import money
from .intelligence.context import build
from .ledger import shift, zone
from .planner import Profile
from .repository import Store, require
from .schemas import Input
from .vault import listing

router = APIRouter(prefix="/insights")


class Comparison(Input):
    includeAll: StrictBool


class Search(Input):
    term: str = Field(default="", max_length=100, pattern=r"^[^\x00]*$")
    page: int = Field(default=0, strict=True, ge=0, le=1000000)
    audit: StrictBool = False


class Read(Input):
    id: str = Field(pattern=r"^[a-f0-9]{32}$")


def day(instant):
    return instant.astimezone(zone).date().isoformat()


def report(s, profile, today, personal=None):
    """Six cash periods. Exclude the partial current month from the next-month baseline."""
    if profile == "personal":
        source = (personal or build(s))["months"]
        months = [
            dict(
                month=shift(today, -i, 1).isoformat()[:7],
                income=v["income"],
                expenses=v["expenses"],
                net=v["net"],
            )
            for i, v in enumerate(reversed(source[-6:]))
        ]
    else:
        source = work.overview(profile, s=s)["months"]
        months = [
            dict(
                month=v["month"],
                income=v["incoming"],
                expenses=v["outgoing"],
                net=v["net"],
            )
            for v in source
        ]
        # Retail operating costs are separate from the sale/refund register.
        if profile == "merchant":
            costs = Counter()
            c = m.plans.c
            for posted, amount in s.db.execute(
                select(c.created, c.details["amount"].astext).where(
                    c.uid == s.uid, c.profile == profile, c.kind == "x_cost"
                )
            ):
                costs[day(posted)[:7]] += int(amount)
            for item in months:
                cost = costs[item["month"]]
                item["expenses"] += cost
                item["net"] -= cost
    require(
        all(
            abs(x[k]) <= 9007199254740991
            for x in months
            for k in ("income", "expenses", "net")
        ),
        "Monthly amount limit reached",
    )
    prior = months[1:4]

    def forecast(key):
        if all(v["income"] or v["expenses"] for v in prior):
            return sum(v[key] for v in prior) // len(prior)
        return None

    return dict(
        profile=profile,
        months=months,
        totals=dict(
            **months[0],
            forecastIncome=forecast("income"),
            forecastExpenses=forecast("expenses"),
        ),
    )


def event(key, when, kind, title, detail, amount=None):
    return dict(
        id=f"{kind}:{key}",
        day=when,
        kind=kind,
        title=title,
        detail=detail,
        amount=amount,
    )


def answer(question, response, *evidence):
    return dict(question=question, answer=response, evidence=list(evidence))


def personal_view(s, data, calendar, alerts):
    for b in s.rows(m.bills, m.bills.c.status == "active"):
        calendar.append(
            event(
                b.id,
                day(b.due),
                "bill",
                b.name,
                f"{b.category} · {b.frequency}",
                b.amount,
            )
        )
    for g in s.rows(m.goals, m.goals.c.status != "archived"):
        if g.saved < g.target:
            calendar.append(
                event(
                    g.id,
                    day(g.deadline),
                    "goal",
                    g.name,
                    "Goal remaining",
                    g.target - g.saved,
                )
            )
    for p in s.rows(m.policies, m.policies.c.status == "active"):
        calendar.append(
            event(
                p.id,
                day(p.renewal),
                "insurance",
                p.provider,
                "Policy renewal",
                p.premium,
            )
        )
    for item in data["insights"]:
        alerts.append(
            event(
                item["id"],
                day(item["created"]),
                "insight",
                item["title"],
                item["description"] + " " + item["action"],
            )
        )
    available = data["available"]
    return [
        answer(
            "How much can I safely spend?",
            f"{money(available)} after reservations and any budget limit."
            if available >= 0
            else f"Pause optional spending. The estimated shortfall is {money(-available)}.",
            f"Balance {money(data['balance'])} · goals {money(data['earmarked'])}",
            f"Bills through month end {money(data['reserved'])}",
            f"Budget remaining {money(data['remaining'])}"
            if data["limit"]
            else "No active budget",
        ),
        answer(
            "What should I save this month?",
            f"Consider setting aside another {money(data['allowance'])}."
            if data["allowance"]
            else "No additional saving suggested yet.",
            f"Net this month {money(data['summary']['net'])}",
            "Uses half the smallest positive buffer across cash flow, available funds and forecast. Requires spending in all three prior months.",
        ),
    ]


def business_view(s, today, calendar):
    books = business.books(s)
    overdue = []
    for doc in books["documents"]:
        if doc["kind"] not in ("invoice", "payable") or not doc["remaining"]:
            continue
        name = doc["number"] + " · " + doc["name"]
        calendar.append(
            event(
                doc["id"],
                doc["due"],
                doc["kind"],
                name,
                "Open " + doc["kind"],
                doc["remaining"],
            )
        )
        if doc["kind"] == "invoice" and doc["due"] < today.isoformat():
            overdue.append(calendar[-1])
    overdue.sort(key=lambda record: record["day"])
    return [
        answer(
            "Which invoices are overdue?",
            f"{len(overdue)} overdue · {money(sum(i['amount'] for i in overdue))} outstanding. Follow up on the oldest first."
            if overdue
            else "No overdue invoices.",
            *[f"{v['title']} · {v['day']} · {money(v['amount'])}" for v in overdue[:5]],
            "Oldest five shown. See the calendar for all open invoices."
            if len(overdue) > 5
            else "Based on issued invoices after receipts and credits.",
        ),
        answer(
            "What is my actual profit?",
            "Reconcile the books before relying on profit."
            if books["errors"]
            else f"All-time accrual profit is {money(books['net'])}.",
            f"Revenue {money(books['revenue'])} · direct costs {money(books['revenue'] - books['gross'])}",
            f"Overheads {money(books['gross'] - books['net'])}",
        ),
    ]


def freelance_view(book, calendar):
    clients = Counter()
    projects = []
    for p in book["items"].values():
        if p["paid"] < p["amount"]:
            calendar.append(
                event(p["id"], p["due"], "project", p["name"], "Project deadline")
            )
        if p["paid"] and p.get("party"):
            clients[p["party"]] += p["paid"]
        if p["paid"] or p["expenses"]:
            projects.append(
                (p["paid"] - p["expenses"], p["name"], p["paid"], p["expenses"])
            )
    for t in book["tasks"].values():
        if not t["done"]:
            calendar.append(
                event(
                    t["id"],
                    t["day"],
                    t["kind"],
                    t["name"],
                    book["items"][t["parent"]]["name"],
                    t.get("amount"),
                )
            )
    for d in book["docs"].values():
        if d["paid"] < d["amount"]:
            calendar.append(
                event(
                    d["id"],
                    d["day"],
                    "invoice",
                    d["number"] + " · " + d["name"],
                    "Open invoice",
                    d["amount"] - d["paid"],
                )
            )
    ranked = [
        f"{book['people'][key]['name']} · {money(paid)}"
        for key, paid in clients.most_common(5)
    ]
    concentration = []
    if clients and sum(clients.values()) > 0:
        key, top = clients.most_common(1)[0]
        concentration.append(
            answer(
                "How concentrated are my receipts?",
                f"{book['people'][key]['name']} accounts for {top * 100 // sum(clients.values())}% of assigned receipts.",
                "All client-linked project receipts. Unassigned receipts are excluded.",
            )
        )
    ranked_projects = [
        f"{name} · {money(net)} ({money(paid)} less {money(cost)})"
        for net, name, paid, cost in sorted(projects, reverse=True)[:5]
    ]
    return [
        answer(
            "Which client generates the most income?",
            ranked[0] if ranked else "No client-linked receipts yet.",
            "All-time receipts grouped by assigned client.",
            *ranked[1:],
        ),
        answer(
            "Which project is most profitable?",
            ranked_projects[0]
            if ranked_projects
            else "Record receipts or expenses against a project.",
            "All-time project receipts less recorded expenses, excluding unpaid invoices.",
            *ranked_projects[1:],
        ),
        *concentration,
    ]


def retail_view(book, today, calendar, alerts):
    # Match RetailMetrics.reorder, including storage, returns and open orders.
    start = (today - timedelta(days=29)).isoformat()
    demand, ordered = Counter(), Counter()
    for row in book["history"]:
        if row["kind"] == "sale" and row["posted"] >= start:
            demand[row["parent"]] += row["units"]
    for doc in book["docs"].values():
        if doc["returned"]:
            continue
        if doc["created"] >= start:
            for line in doc["lines"]:
                demand[line["product"]] += line["units"]
        if doc["paid"] < doc["amount"]:
            calendar.append(
                event(
                    doc["id"],
                    doc["created"],
                    "balance",
                    doc["number"],
                    "Open sale since this date",
                    doc["amount"] - doc["paid"],
                )
            )
    for order in book["orders"].values():
        if not order["received"]:
            ordered[order["parent"]] += order["remaining"]
    margins, needs, idle, depletion = [], [], [], []
    for key, p in book["items"].items():
        held = p["units"] + p["stored"]
        if p.get("day") and held:
            calendar.append(
                event(
                    key, p["day"], "expiry", p["name"], f"Stock expiry · {held} units"
                )
            )
        if held and not demand[key]:
            idle.append((held * p["cost"], p["name"]))
        if demand[key] > 0:
            depletion.append((30 * held // demand[key], p["name"]))
        qty = demand[key] + p.get("minimum", 0) - held - ordered[key]
        if qty > 0:
            needs.append((qty, p["name"]))
            alerts.append(
                event(
                    key,
                    today.isoformat(),
                    "restock",
                    p["name"],
                    f"Review {qty} units · {held} held · {ordered[key]} ordered",
                )
            )
        price = p.get("amount")
        if price:
            margins.append(
                (Fraction(price - p["cost"], price), p["name"], price, p["cost"])
            )
    stock = [f"{name} · {qty} units" for qty, name in sorted(needs, reverse=True)[:5]]
    margin = []
    for rate, name, price, cost in sorted(margins, reverse=True)[:5]:
        bp = round(rate * 10000)
        margin.append(
            f"{name} · {'−' if bp < 0 else ''}{abs(bp) // 100}.{abs(bp) % 100:02d}% ({money(price)} less {money(cost)})"
        )
    return [
        answer(
            "Which products need restocking?",
            ", ".join(stock) or "No suggested restock.",
            "Up to five products ranked by 30-day net demand plus minimum stock, less shelf, storage and open orders.",
        ),
        answer(
            "Which products have the highest margins?",
            margin[0] if margin else "Set a catalogue price to compare margins.",
            "Unit margin at list price before discounts and tax, using recorded unit cost.",
            *margin[1:],
        ),
        *(
            [
                answer(
                    "Which products have no recent sales?",
                    f"{len(idle)} stocked products · {money(sum(x[0] for x in idle))} in recorded cost.",
                    "No observed sales over 30 days, including newly stocked products.",
                    *[f"{n} · {money(v)}" for v, n in sorted(idle, reverse=True)[:5]],
                )
            ]
            if idle
            else []
        ),
        *(
            [
                answer(
                    "What could run out first?",
                    f"{min(depletion)[1]} · {min(depletion)[0]} full days at the recent pace.",
                    "All held units divided by average daily sales over 30 days, excluding pending deliveries.",
                    *[f"{n} · {d} days" for d, n in sorted(depletion)[1:5]],
                )
            ]
            if depletion
            else []
        ),
    ]


def diagnostics(profile, months, today, alerts):
    prior = months[1:4]
    if len(prior) < 3 or not all(x["income"] or x["expenses"] for x in prior):
        return []
    income = [x["income"] for x in prior]
    costs = [x["expenses"] for x in prior]
    typical = sorted(costs)[1]
    current = months[0]
    answers = []
    if typical and current["expenses"] * 4 > typical * 5:
        alerts.append(
            event(
                current["month"],
                str(today),
                "insight",
                "Unusually high outflows",
                "Already more than 25% above the median of three completed months.",
                current["expenses"] - typical,
            )
        )
    evidence = [
        f"{x['month']} · in {money(x['income'])}, out {money(x['expenses'])}"
        for x in prior
    ]
    if profile == "freelancer" and max(income) > 0:
        score = min(income) * 100 // max(income)
        answers.append(
            answer(
                "How stable were my earnings?",
                f"Income stability {score}/100. The lowest month brought in {money(min(income))}.",
                "Lowest divided by highest receipts across three completed months. Low scores indicate greater variation.",
                *evidence,
            )
        )
    shock = min(income) - max(costs)
    answers.append(
        answer(
            {
                "business": "Could a slow month cover operating outflows?",
                "freelancer": "How much buffer would a slow month need?",
                "merchant": "Could lower collections cover a high-cost month?",
                "personal": "How much would cover a difficult month?",
            }[profile],
            f"Shortfall of {money(-shock)} in this scenario."
            if shock < 0
            else f"Surplus of {money(shock)} in this scenario.",
            "Combines the smallest inflow with the largest outflow from three completed months. Excludes opening balances. This combination may never have occurred.",
            *evidence,
        )
    )
    return answers


def preferences_key(profile, s):
    return s.uid if profile == "personal" else profile


@router.get("/{profile}")
def overview(profile: Profile, s: Store = Depends()):
    instant = now()
    today = instant.astimezone(zone).date()
    calendar, alerts = [], []
    data = build(s, as_of=instant) if profile == "personal" else None
    result = report(s, profile, today, data)
    if profile == "personal":
        coach = personal_view(s, data, calendar, alerts)
    elif profile == "business":
        coach = business_view(s, today, calendar)
    else:
        book = studio.project(planner.records(s, profile))
        coach = (
            freelance_view(book, calendar)
            if profile == "freelancer"
            else retail_view(book, today, calendar, alerts)
        )
    prefs = work.preferences(s, preferences_key(profile, s))
    if prefs.get("warranties"):
        for doc in listing(profile, s)["items"]:
            expiry = prefs["warranties"].get(doc["id"])
            if expiry:
                calendar.append(
                    event(
                        doc["id"], expiry, "warranty", doc["title"], "Warranty expiry"
                    )
                )
    for r in prefs.get("desk", {}).get("rows", []):
        if r["status"] not in {"Saved", "Accepted", "Sent"}:
            continue
        values = r["values"]
        schedule = {
            "Warranty": (2, "Warranty expiry"),
            "Financial milestone": (3, "Savings target"),
            "Subscriptions": (2, "Subscription renewal"),
            "Pipeline": (3, "Proposal decision"),
            "Contracts": (2, "Contract end"),
        }
        if r["kind"] == "Financial milestone" and r["metrics"]["Remaining"] == 0:
            continue
        if r["kind"] in schedule:
            index, detail = schedule[r["kind"]]
            calendar.append(
                event(r["id"], values[index], "worksheet", values[0], detail)
            )
    coach.extend(diagnostics(profile, result["months"], today, alerts))
    if profile == "merchant":
        customers = prefs.get("customers", {})
        if customers:
            repeat = sum(c["visits"] > 1 for c in customers.values())
            inactive = sum(
                (today - date.fromisoformat(c["last"])).days >= 30
                for c in customers.values()
            )
            coach.append(
                answer(
                    "How many customers returned?",
                    f"{repeat} of {len(customers)} have repeat purchases. {inactive} have been inactive for at least 30 days.",
                    "Includes only named rewards purchases tracked since customer analytics began.",
                )
            )
    calendar.sort(key=lambda item: (item["day"], item["id"]))
    soon = (today + timedelta(days=7)).isoformat()
    for item in calendar:
        if item["day"] <= soon:
            label = (
                "Open"
                if item["kind"] == "balance"
                else "Overdue"
                if item["day"] < today.isoformat()
                else "Due soon"
            )
            alerts.append(dict(item, detail=label + " · " + item["detail"]))
    if result["totals"]["net"] < 0:
        alerts.append(
            event(
                today.strftime("%Y-%m"),
                today.isoformat(),
                "cash",
                "Negative monthly cash flow",
                "Review outflows against receipts.",
                result["totals"]["net"],
            )
        )
    seen = set(work.preferences(s, preferences_key(profile, s)).get("readAlerts", []))
    for item in alerts:
        # Change the identity when due status, stock recommendation or obligation changes.
        identity = (
            s.uid,
            profile,
            item["id"],
            item["title"],
            item["detail"],
            item["amount"],
            item["day"] if item["kind"] not in ("restock", "cash", "insight") else "",
        )
        item["id"] = hashlib.sha256(repr(identity).encode()).hexdigest()[:32]
        item["read"] = item["id"] in seen
    return dict(**result, today=today, calendar=calendar, alerts=alerts, coach=coach)


@router.post("/{profile}/read")
def read(profile: Profile, body: Read, s: Store = Depends()):
    alerts = overview(profile, s)["alerts"]
    if not any(a["id"] == body.id for a in alerts):
        raise HTTPException(404, "Alert no longer available")
    return work.change(
        s,
        preferences_key(profile, s),
        readAlerts=[a["id"] for a in alerts if a["read"] or a["id"] == body.id],
    )


@router.post("/compare")
def compare(body: Comparison, s: Store = Depends()):
    require(body.includeAll, "Confirm comparison across your profiles")
    today = now().astimezone(zone).date()
    return dict(profiles=[report(s, p, today) for p in get_args(Profile)])


def sources(s, profile, audit):
    """Whitelist only searchable fields. Never select images, policy references or contacts."""

    def projection(table, when, kind, title, detail, amount, *filters):
        c = table.c
        return select(
            func.concat(f"{table.name}:", c.id).label("id"),
            (c.updated if audit else when).label("instant"),
            cast(kind, String).label("kind"),
            title.label("title"),
            detail.label("detail"),
            cast(amount, BigInteger).label("amount"),
        ).where(c.uid == s.uid, *filters)

    yield projection(
        m.vault,
        m.vault.c.created,
        "document",
        literal("Document"),
        literal("Vault upload"),
        None,
        m.vault.c.profile == profile,
    )
    p = m.plans.c
    kind = func.regexp_replace(p.kind, "^x_", "")
    number = func.lpad(cast(p.sequence, String), 5, "0")
    document = case(
        (
            kind.in_(["invoice", "draft", "fixed", "hourly", "stage"]),
            func.concat("INV-", number),
        ),
        (kind == "payable", func.concat("BILL-", number)),
        (kind == "bill", func.concat("POS-", number)),
    )
    yield projection(
        m.plans,
        p.created,
        kind,
        func.coalesce(p.details["name"].astext, document, func.initcap(kind)),
        func.concat_ws(
            " · ",
            kind,
            document,
            p.details["sku"].astext,
            p.details["category"].astext,
            p.details["method"].astext,
            p.details["reference"].astext,
        ),
        p.details["amount"].astext,
        p.profile == profile,
    )
    if profile != "personal":
        c = m.work_entries.c
        yield projection(
            m.work_entries,
            c.posted,
            c.kind,
            c.label,
            func.concat("Cash register · ", c.kind),
            c.amount,
            c.profile == profile,
        )
        return

    # Original plan terms complement the individual materialised bill instalments.
    terms = p.details["input"]
    yield projection(
        m.plans,
        p.created,
        p.kind,
        terms["name"].astext,
        func.concat("Original ", p.kind),
        func.coalesce(terms["principal"].astext, terms["amount"].astext),
        p.profile == personal_plan.PROFILE,
        p.kind.in_(("debt", "subscription")),
    )
    t = m.transactions.c
    yield projection(
        m.transactions,
        t.date,
        t.kind,
        func.coalesce(
            func.nullif(t.description, ""),
            func.nullif(t.merchant, ""),
            func.initcap(t.kind),
        ),
        func.concat_ws(
            " · ",
            t.kind,
            t.status,
            func.nullif(t.merchant, ""),
            func.nullif(t.category, ""),
            func.concat("Revision ", t.revision) if audit else None,
        ),
        t.amount,
    )
    for table, kind, when, name, amount in (
        (m.bills, "bill", m.bills.c.due, m.bills.c.name, m.bills.c.amount),
        (
            m.accounts,
            "account",
            m.accounts.c.created,
            m.accounts.c.name,
            m.accounts.c.balance,
        ),
        (m.budgets, "budget", m.budgets.c.start, m.budgets.c.name, m.budgets.c.amount),
        (m.goals, "goal", m.goals.c.deadline, m.goals.c.name, m.goals.c.target),
        (
            m.policies,
            "insurance",
            m.policies.c.renewal,
            m.policies.c.provider,
            m.policies.c.premium,
        ),
    ):
        c = table.c
        yield projection(
            table,
            when,
            kind,
            name,
            func.concat_ws(" · ", kind, c.status, c.get("category"), c.get("kind")),
            amount,
        )
    w, pay = m.wallet.c, m.payments.c
    if audit:
        yield projection(
            m.wallet,
            w.created,
            "correction",
            w.details["title"].astext,
            func.concat_ws(
                " · ",
                w.details["action"].astext,
                func.concat("Previous revision ", w.details["revision"].astext),
                w.details["category"].astext,
                w.details["entry"].astext,
            ),
            w.details["amount"].astext,
            w.kind == "correction",
        )
        yield projection(
            m.wallet,
            w.created,
            "payment",
            pay.recipient,
            func.concat_ws(" · ", "Payment", w.details["status"].astext, pay.id),
            w.details["amount"].astext,
            w.kind == "audit",
            pay.uid == w.uid,
            pay.id == w.details["id"].astext,
        )
    else:
        yield projection(
            m.payments,
            pay.created,
            "payment",
            pay.recipient,
            func.concat_ws(" · ", "Payment", pay.status, pay.description, pay.id),
            pay.amount,
        )


@router.post("/{profile}/search")
def search(profile: Profile, body: Search, s: Store = Depends()):
    # The vault holds at most 25 documents. Keep decrypted labels out of SQL.
    try:
        labels = {
            f"{m.vault.name}:{v['id']}": v["title"]
            for v in listing(profile, s)["items"]
        }
    except HTTPException as exc:
        if exc.status_code != 503:
            raise
        labels = {}
    union = union_all(*sources(s, profile, body.audit)).subquery()
    c = union.c
    query = select(union)
    import re

    term = body.term.strip()
    natural = re.fullmatch(
        r"(?:show|find)(?: me)?(?: my)? (expenses|sales|receipts|payments|income|refunds|transactions)(?: (?:at|for|from|on) (.+?))?(?: (this month|last month|today))?[?]?",
        term,
        re.I,
    )
    if natural and not body.audit:
        noun, term, period = natural.groups()
        noun = noun.lower().removesuffix("s")
        query = query.where(
            c.id.startswith(
                "transactions:" if profile == "personal" else "work_entries:"
            )
        )
        if noun != "transaction":
            query = query.where(c.kind == noun)
        if period:
            from datetime import datetime, time

            today = now().astimezone(zone).date()
            first = today.replace(day=1)
            period = period.lower()
            a, b = {
                "today": (today, today + timedelta(days=1)),
                "last month": (shift(first, -1, 1), first),
                "this month": (first, today + timedelta(days=1)),
            }[period]
            query = query.where(
                c.instant >= datetime.combine(a, time.min, zone),
                c.instant < datetime.combine(b, time.min, zone),
            )
    if term:
        query = query.where(
            func.concat_ws(" ", c.title, c.detail, c.kind).icontains(
                term, autoescape=True
            )
            | c.id.in_(
                [
                    key
                    for key, title in labels.items()
                    if term.casefold() in title.casefold()
                ]
            )
        )
    size = 20
    rows = (
        s.db.execute(
            query.order_by(c.instant.desc(), c.id)
            .offset(body.page * size)
            .limit(size + 1)
        )
        .mappings()
        .all()
    )
    return dict(
        items=[
            event(
                r.id,
                day(r.instant),
                r.kind,
                labels.get(r.id, r.title),
                r.detail,
                r.amount,
            )
            for r in rows[:size]
        ],
        more=len(rows) > size,
    )


@router.get("/{profile}/review")
def period_review(profile: Profile, start: date, end: date, s: Store = Depends()):
    from .review import review

    return review(s, profile, start, end, now().astimezone(zone).date())
