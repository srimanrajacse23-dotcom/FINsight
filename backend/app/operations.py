"""Owner-reviewed operating workflows. Financial effects enter the existing books."""

from collections import Counter, defaultdict
from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import Field
from sqlalchemy import func, select

from . import business, studio
from .auth import new_id
from .intelligence.analytics import money
from .ledger import shift
from .models import plans, work_entries
from .planner import records
from .repository import Store, require
from .schemas import Input, Key, Name

router = APIRouter(prefix="/operations")
Profile = Literal["business", "freelancer"]
MAX = 999999999999


class Request(Input):
    id: Key
    version: Name
    kind: Key
    parent: Key | None = None
    values: dict[Key, Name] = Field(default_factory=dict, max_length=12)


# Each form is also an allowlist. Mutations re-evaluate eligibility under the owner lock.
def action(kind, title, *fields):
    return dict(
        kind=kind,
        title=title,
        fields=[dict(key=k, label=label, type=t) for k, label, t in fields],
    )


name = ("name", "Description", "text")
amount = ("amount", "Amount (INR)", "money")
due = ("due", "Due date", "date")
hours = ("hours", "Planned hours", "number")
dept = ("department", "Department", "text")
note = ("note", "Notes", "text")
month = ("period", "Month (choose any date)", "date")
frequency = ("cycle", "Frequency", "Once|Monthly|Quarterly|Yearly")
approve = action("approve", "Approve")
reject = action("reject", "Decline", note)
follow = action(
    "follow",
    "Log follow-up",
    ("status", "Outcome", "Contacted|Promise to pay|Disputed|Reminder"),
    note,
    ("day", "Next contact", "date"),
)


def parse(fields, values):
    require(set(values) == {f["key"] for f in fields}, "Review all fields")
    out = {}
    for f in fields:
        key, t = f["key"], f["type"]
        v = values[key]
        if t == "date":
            try:
                d = date.fromisoformat(v)
            except ValueError:
                require(False, "Invalid date")
            require(1900 <= d.year <= 2199)
            v = d.isoformat()
        elif t in ("money", "zero", "number", "percent"):
            require(v.isascii() and v.isdigit(), "Use whole units")
            v = int(v)
            require(
                (0 if t in ("zero", "percent") else 1)
                <= v
                <= dict(number=1000000, percent=10000).get(t, MAX),
                "Amount or quantity outside limits",
            )
        elif "|" in t:
            require(v in t.split("|"))
        out[key] = v
    return out


def due_batch(p, ops, today, schedule, book=None):
    period = str(today)[:7]
    declined = {r.details["parent"] for r in ops if r.kind == "reject"}
    prepared = {
        r.details["parent"]
        for r in ops
        if r.kind == "payroll"
        and r.id not in declined
        and r.details["period"][:7] == period
    }
    for r in ops:
        d = r.details
        if p == "business" and r.kind == "employee" and r.id not in prepared:
            yield (r, period, d["base"], d["name"])
        if p == "freelancer" and r.kind == "retainer":
            cycle = schedule(r)
            if cycle and cycle <= today:
                item = book["items"][d["parent"]]
                total = retainer(book, item["id"], d, cycle)[1]
                yield (r, str(cycle)[:7], total, item["name"])


def state(s, p):
    today = studio.today()
    rows = records(s, p)
    ops = records(s, "ops-" + p)
    history = defaultdict(list)
    for r in ops:
        history[r.details.get("parent")].append(r)
    cards = []

    def card(section, title, lines, actions=(), parent=None):
        cards.append(
            dict(
                section=section,
                title=title,
                lines=lines,
                actions=actions,
                parent=parent,
            )
        )

    def trail(key):
        return [
            f"{business.day(r)} · {r.details.get('status', r.kind.title())} · {r.details['note']}"
            + (f" · Next {r.details['day']}" if "day" in r.details else "")
            for r in reversed(history[key])
            if "note" in r.details
        ]

    def status(key):
        return next(
            (r.kind for r in history[key] if r.kind in ("approve", "reject", "stop")),
            "pending",
        )

    def schedule(r):
        d = r.details
        cycles = [x for x in history[r.id] if x.kind in ("issue", "bill")]
        interval = {"Once": 0, "Monthly": 1, "Quarterly": 3, "Yearly": 12}[d["cycle"]]
        if (cycles and not interval) or status(r.id) == "stop":
            return None
        start = date.fromisoformat(d["due"])
        return shift(start, len(cycles) * interval, start.day)

    def ageing(documents):
        buckets = Counter()
        detail = []
        for key, number, label, day, value in sorted(documents, key=lambda x: x[3]):
            if value <= 0:
                continue
            late = (today - date.fromisoformat(day)).days
            bucket = (
                "Upcoming"
                if late <= 0
                else "1–30"
                if late <= 30
                else "31–60"
                if late <= 60
                else "61–90"
                if late <= 90
                else "90+"
            )
            buckets[bucket] += value
            detail.append((key, number, label, day, value, late))
        card(
            "Collections",
            "Open invoices",
            ["No unpaid invoices."]
            if not detail
            else [
                f"{k}{' days late' if k != 'Upcoming' else ''} · {money(v)}"
                for k, v in buckets.items()
            ],
        )
        for key, number, label, day, value, late in detail:
            card(
                "Collections",
                f"{number} · {label}",
                [
                    f"{money(value)} due {day}"
                    + (f" · {late} days late" if late > 0 else ""),
                    *trail(key),
                ],
                [follow],
                key,
            )

    if p == "business":
        b = business.books(s)
        parties, docs = business.project(rows)
        card(
            "Payroll",
            "Employee directory",
            [
                "Prepare monthly pay or reimbursements. Approval creates an overhead payable. Record settlement in Business books."
            ],
            [
                action(
                    "employee",
                    "Add employee",
                    ("name", "Employee name", "text"),
                    dept,
                    ("base", "Monthly salary (INR)", "money"),
                )
            ],
        )
        costs = Counter()
        budgets = {}
        for r in ops:
            d = r.details
            if r.kind == "budget" and d["period"][:7] == str(today)[:7]:
                budgets[d["department"].casefold()] = d["amount"]
            if r.kind == "approve":
                bill = docs.get(d["linked"])
                if (
                    bill
                    and bill["kind"] == "payable"
                    and bill["issued"][:7] == str(today)[:7]
                ):
                    costs[d["department"].casefold()] += bill["amount"]
        for r in ops:
            d = r.details
            if r.kind == "employee":
                card(
                    "Payroll",
                    d["name"],
                    [d["department"], f"Base {money(d['base'])} per month"],
                    [
                        action(
                            "payroll",
                            "Prepare pay",
                            month,
                            ("bonus", "Bonus", "zero"),
                            ("deduction", "Deductions", "zero"),
                            ("advance", "Prior advance applied", "zero"),
                            due,
                        ),
                        action("claim", "Submit claim", name, amount, due),
                    ],
                    r.id,
                )
        card(
            "Approvals",
            "Review queue",
            ["Owner approval only. Pending items do not post to the journal."],
            [action("expense", "Request expense", name, dept, amount, due)],
        )
        for r in reversed(ops):
            if r.kind not in ("expense", "claim", "payroll"):
                continue
            d = r.details
            decision = status(r.id)
            lines = [f"{d['department']} · {money(d['amount'])} due {d['due']}"]
            if r.kind == "payroll":
                lines.append(
                    f"Base {money(d['base'])} + bonus {money(d['bonus'])} − deductions {money(d['deduction'])} − advance {money(d['advance'])}"
                )
            if decision == "approve":
                bill = docs[
                    next(
                        x.details["linked"]
                        for x in history[r.id]
                        if x.kind == "approve"
                    )
                ]
                lines.append(
                    f"{bill['number']} · {bill['kind']} · {money(bill['remaining'])} open"
                )
            card(
                "Approvals",
                d["name"],
                [
                    decision.title()
                    if decision == "pending"
                    else "Approved"
                    if decision == "approve"
                    else "Declined",
                    *lines,
                    *trail(r.id),
                ],
                [approve, reject] if decision == "pending" else [],
                r.id,
            )
        card(
            "Accounting",
            "Department controls",
            [
                "Current month · approved payroll, claims and requests only",
                *[
                    f"{k.title()} · {money(costs[k])} spent"
                    + (
                        f" · {money(budgets[k] - costs[k])} remaining"
                        if k in budgets
                        else " · No budget"
                    )
                    for k in sorted(set(budgets) | set(costs))
                ],
            ],
            [action("budget", "Department budget", dept, amount)],
        )
        periods = defaultdict(Counter)
        for j in b["journal"]:
            m = j["day"][:7]
            for part in (m, f"{m[:4]} Q{(int(m[5:]) - 1) // 3 + 1}"):
                for side, sign in (("credit", 1), ("debit", -1)):
                    if j[side] == "Revenue":
                        periods[part]["sales"] += sign * j["amount"]
                    if j[side] in ("Direct costs", "Overheads"):
                        periods[part]["cost"] -= sign * j["amount"]
        for part, v in sorted(periods.items(), reverse=True):
            card(
                "Accounting",
                part,
                [
                    f"Revenue {money(v['sales'])} · Expenses {money(v['cost'])}",
                    f"Net profit {money(v['sales'] - v['cost'])}",
                ],
            )
        card(
            "Accounting",
            "Journal · posted entries",
            [
                f"{j['day']} · {j['label']} · Dr {j['debit']} / Cr {j['credit']} · {money(j['amount'])}"
                for j in b["journal"]
            ]
            or ["No postings yet."],
        )
        card(
            "Quotes",
            "Quotes and recurring billing",
            [
                "Add customers in Business books. Prepare lines, then issue each invoice after review. Tax is included in gross invoiced revenue."
            ],
        )
        for k, v in parties.items():
            if v["kind"] == "customer":
                card(
                    "Quotes",
                    v["name"],
                    [v.get("contact") or "Customer"],
                    [
                        action(
                            "quote",
                            "New quote",
                            name,
                            due,
                            frequency,
                            ("discount", "Discount (INR)", "zero"),
                            ("tax", "Tax (%)", "percent"),
                        )
                    ],
                    k,
                )
        for r in reversed(ops):
            if r.kind != "quote":
                continue
            d = r.details
            items = [x.details for x in history[r.id] if x.kind == "line"]
            subtotal = sum(i["amount"] * i["units"] for i in items)
            base = subtotal - d["discount"]
            tax = (base * d["tax"] + 5000) // 10000
            next_day = schedule(r)
            buttons = []
            if next_day:
                if not any(x.kind == "issue" for x in history[r.id]):
                    buttons.append(
                        action(
                            "line",
                            "Add line",
                            name,
                            ("units", "Quantity", "number"),
                            ("amount", "Unit price", "money"),
                        )
                    )
                if 0 < base <= base + tax <= MAX:
                    buttons.append(action("issue", "Issue invoice"))
                buttons.append(action("stop", "Close quote"))
            card(
                "Quotes",
                d["name"] + " · " + parties[d["parent"]]["name"],
                [
                    f"{d['cycle']} · "
                    + (f"Next due {next_day}" if next_day else "Closed"),
                    *[
                        f"{i['name']} · {i['units']} × {money(i['amount'])}"
                        for i in items
                    ],
                    f"Subtotal {money(subtotal)} · Discount {money(d['discount'])}",
                    f"Tax {money(max(0, tax))} · Total {money(max(0, base + tax))}",
                    *[
                        docs[x.details["linked"]]["number"]
                        for x in history[r.id]
                        if x.kind == "issue"
                    ],
                ],
                buttons,
                r.id,
            )
        ageing(
            [
                (k, v["number"], v["name"], v["due"], v["remaining"])
                for k, v in docs.items()
                if v["kind"] == "invoice"
            ]
        )
        for v in docs.values():
            if v["kind"] == "payable" and v["remaining"]:
                card(
                    "Collections",
                    v["number"] + " · " + v["name"],
                    [
                        f"Payable {money(v['remaining'])} due {v['due']} · {max(0, (today - date.fromisoformat(v['due'])).days)} days late"
                    ],
                )
    else:
        b = studio.project(rows)
        card(
            "Pipeline",
            "Leads and proposals",
            [
                "Accepting a proposal creates a linked project. Record approval only after client confirmation."
            ],
            [
                action(
                    "lead",
                    "New lead",
                    ("name", "Prospect", "text"),
                    ("contact", "Contact", "text"),
                )
            ],
        )
        for r in ops:
            d = r.details
            if (
                r.kind == "lead"
                and status(r.id) == "pending"
                and not any(x.kind == "convert" for x in history[r.id])
            ):
                card(
                    "Pipeline",
                    d["name"],
                    [d["contact"], *trail(r.id)],
                    [
                        action("convert", "Convert to client"),
                        follow,
                        action("stop", "Archive"),
                    ],
                    r.id,
                )
        for k, v in b["people"].items():
            projects = [i for i in b["items"].values() if i.get("party") == k]
            bills = [i for i in b["docs"].values() if i.get("party") == k]
            delays = [
                max(
                    0,
                    (
                        date.fromisoformat(i["payments"][-1]["day"])
                        - date.fromisoformat(i["day"])
                    ).days,
                )
                for i in bills
                if i["paid"] == i["amount"]
            ]
            card(
                "Pipeline",
                v["name"],
                [
                    f"{len(projects)} projects · {money(sum(i['paid'] - i['expenses'] for i in projects))} collected after expenses",
                    f"Average days late · {sum(delays) // len(delays)}"
                    if delays
                    else "No settled invoices",
                    *trail(k),
                ],
                [action("proposal", "New proposal", name, amount, hours, due), follow],
                k,
            )
        for r in reversed(ops):
            if r.kind not in ("proposal", "change"):
                continue
            d = r.details
            st = status(r.id)
            source = b["people" if r.kind == "proposal" else "items"][d["parent"]]
            card(
                "Pipeline",
                source["name"] + " · " + d["name"],
                [
                    f"{r.kind.title()} · {money(d['amount'])} · {d['hours']} h · {d['due']}",
                    {
                        "pending": "Pending approval",
                        "approve": "Accepted",
                        "reject": "Declined",
                    }[st],
                    *trail(r.id),
                ],
                [action("approve", "Record acceptance"), reject]
                if st == "pending"
                else [],
                r.id,
            )
        card(
            "Delivery",
            "Workload",
            [
                "Create a project in Projects or accept a proposal. Review planned hours against tracked time."
            ],
        )
        for k, v in b["items"].items():
            left = v["hours"] * 60 - v["minutes"]
            card(
                "Delivery",
                v["name"],
                [
                    f"Due {v['due']} · {v['minutes']} min logged · {abs(left)} min "
                    + ("over plan" if left < 0 else "remaining"),
                    f"Uncommitted budget {money(v['amount'] - v['paid'] - v['reserved'])}",
                    *trail(k),
                ],
                [
                    action(
                        "change",
                        "Propose change",
                        name,
                        amount,
                        ("hours", "Extra hours", "number"),
                        ("due", "Revised deadline", "date"),
                    ),
                    action(
                        "progress",
                        "Update status",
                        (
                            "status",
                            "Stage",
                            "Planned|In progress|Waiting|Review|Delivered",
                        ),
                        note,
                    ),
                ],
                k,
            )
        card(
            "Retainers",
            "Monthly retainers",
            [
                "Choose a client-linked project. Each cycle bills the monthly fee plus overtime for its unbilled time. Review before issuing."
            ],
        )
        for k, v in b["items"].items():
            if not v.get("party"):
                continue
            active = next(
                (
                    r
                    for r in ops
                    if r.kind == "retainer"
                    and r.details["parent"] == k
                    and status(r.id) != "stop"
                ),
                None,
            )
            if not active:
                card(
                    "Retainers",
                    v["name"],
                    [b["people"][v["party"]]["name"]],
                    [
                        action(
                            "retainer",
                            "Set retainer",
                            ("amount", "Monthly fee", "money"),
                            ("hours", "Included hours", "number"),
                            ("rate", "Overage per hour", "money"),
                            ("due", "First service month", "date"),
                        )
                    ],
                    k,
                )
            else:
                d = active.details
                cycle = schedule(active)
                ids, total, minutes = retainer(b, k, d, cycle)
                card(
                    "Retainers",
                    v["name"],
                    [
                        f"{cycle:%Y-%m} · {minutes} min · {d['hours']} h included",
                        f"Fee {money(d['amount'])} · Extra {money(d['rate'])}/h",
                        f"Invoice total {money(total)}",
                        *([f"Billing opens {cycle}"] if cycle > today else []),
                        *[
                            f"{x.details['cycle']} · {money(x.details['amount'])}"
                            for x in history[active.id]
                            if x.kind == "bill"
                        ],
                    ],
                    [
                        *(
                            [action("bill", "Issue cycle", due)]
                            if cycle <= today
                            else []
                        ),
                        action("stop", "End retainer"),
                    ],
                    active.id,
                )
        ageing(
            [
                (k, v["number"], v["name"], v["day"], v["amount"] - v["paid"])
                for k, v in b["docs"].items()
            ]
        )
        reserve = next((r.details for r in reversed(ops) if r.kind == "reserve"), {})
        cash = sum(
            r.amount if r.kind == "receipt" else -r.amount
            for r in s.rows(work_entries, work_entries.c.profile == p)
        )
        held = reserve.get("tax", 0) + reserve.get("amount", 0)
        card(
            "Reserves",
            "Available to withdraw",
            [
                money(max(0, cash - held)),
                f"Recorded receipts less expenses {money(cash)}",
                f"Tax reserve {money(reserve.get('tax', 0))} · Quiet months {money(reserve.get('amount', 0))}",
                "Excludes unpaid invoices and opening balances. Reserves are targets only.",
            ],
            [
                action(
                    "reserve",
                    "Set reserves",
                    ("tax", "Tax reserve (INR)", "zero"),
                    ("amount", "Quiet month reserve", "zero"),
                )
            ],
        )
    batch = list(due_batch(p, ops, today, schedule, b))[:20]
    if batch:
        payroll = p == "business"
        card(
            "Payroll" if payroll else "Retainers",
            "Monthly payroll run" if payroll else "Recurring invoice run",
            [
                "Base salaries only. Each draft still needs approval."
                if payroll
                else "One due cycle per retainer. Check the project budgets before issuing.",
                "Up to 20 at a time · " + money(sum(x[2] for x in batch)),
                *[
                    f"{label} · {period} · {money(value)}"
                    for _, period, value, label in batch
                ],
            ],
            [
                action(
                    "batch",
                    "Prepare pay drafts" if payroll else "Issue due invoices",
                    due,
                )
            ],
        )
    count = s.db.scalar(
        select(func.count())
        .select_from(work_entries)
        .where(work_entries.c.uid == s.uid, work_entries.c.profile == p)
    )
    return (
        dict(
            cards=cards, version=f"{today}-{len(rows)}-{len(ops)}-{count}", today=today
        ),
        rows,
        ops,
        schedule,
    )


def retainer(b, parent, d, cycle):
    entries = [
        t
        for t in b["times"].values()
        if t["parent"] == parent
        and t["billable"]
        and not t["billed"]
        and t["day"][:7] == str(cycle)[:7]
    ]
    minutes = sum(t["minutes"] for t in entries)
    return (
        [t["id"] for t in entries],
        d["amount"] + (max(0, minutes - 60 * d["hours"]) * d["rate"] + 30) // 60,
        minutes,
    )


@router.get("/{profile}")
def view(profile: Profile, s: Store = Depends()):
    return state(s, profile)[0]


@router.post("/{profile}")
def submit(profile: Profile, body: Request, s: Store = Depends()):
    ns = "ops-" + profile
    old = s.one(plans, body.id, True)
    request = body.model_dump()
    if old:
        require(
            old.profile == ns and old.details.get("request") == request,
            "Identifier already used",
        )
        return {"id": old.id}
    page, rows, ops, schedule = state(s, profile)
    require(
        len(ops) < 5000 and page["version"] == body.version,
        "Records changed or register full. Refresh before retrying.",
    )
    parent = body.parent
    k = body.kind
    spec = next(
        (
            a
            for c in page["cards"]
            if c["parent"] == parent
            for a in c["actions"]
            if a["kind"] == k
        ),
        None,
    )
    require(spec, "This action is unavailable")
    d = parse(spec["fields"], body.values)
    prior = next((r for r in ops if r.id == parent), None)
    src = prior.details if prior else {}

    def link(kind, **values):
        require(len(rows) < 5000, "Register full")
        key = new_id()
        s.add(
            plans,
            id=key,
            profile=profile,
            kind=kind,
            sequence=len(rows) + 1,
            details=values,
        )
        d["linked"] = key

    if k == "batch":
        from types import SimpleNamespace

        from .desk import LinkedStore

        require(d["due"] >= str(page["today"]), "Choose today or a later due date")
        book = studio.project(rows) if profile == "freelancer" else None
        batch = list(due_batch(profile, ops, page["today"], schedule, book))[:20]
        require(
            batch and len(ops) + len(batch) < 5000, "Run unavailable or register full"
        )
        linked = LinkedStore(SimpleNamespace(id=s.uid), s.db)
        ids = []
        for r, period, _, _ in batch:
            values = {"due": d["due"]}
            if profile == "business":
                values.update(
                    period=period + "-01", bonus="0", deduction="0", advance="0"
                )
            child = Request(
                id=new_id(),
                version=state(linked, profile)[0]["version"],
                kind="payroll" if profile == "business" else "bill",
                parent=r.id,
                values=values,
            )
            submit(profile, child, linked)
            ids.append(child.id)
        d["children"] = ids
        ops = records(s, ns)
    elif k == "employee":
        require(
            not any(
                r.kind == "employee"
                and r.details["name"].casefold() == d["name"].casefold()
                for r in ops
            ),
            "Use a distinct employee name or code",
        )
    elif k in ("payroll", "claim"):
        d["department"] = src["department"]
        if k == "payroll":
            period = d["period"][:7]
            declined = {r.details["parent"] for r in ops if r.kind == "reject"}
            require(
                not any(
                    r.kind == "payroll"
                    and r.id not in declined
                    and r.details["parent"] == parent
                    and r.details["period"][:7] == period
                    for r in ops
                ),
                "Pay already prepared for this employee and month",
            )
            d.update(
                name=f"Pay {period} · {src['name']}",
                base=src["base"],
                amount=src["base"] + d["bonus"] - d["deduction"] - d["advance"],
            )
            require(0 < d["amount"] <= MAX, "Check deductions and advances")
        else:
            d["name"] = f"{src['name']} · {d['name']}"
    elif k == "budget":
        d["period"] = str(page["today"])
    elif k == "approve":
        if profile == "business":
            link(
                "payable",
                name=src["name"],
                amount=src["amount"],
                category="Overheads",
                due=src["due"],
            )
            d["department"] = src["department"]
        elif prior.kind == "proposal":
            link(
                "project",
                party=src["parent"],
                name=src["name"],
                hours=src["hours"],
                amount=src["amount"],
                due=src["due"],
            )
        else:
            item = studio.project(rows)["items"][src["parent"]]
            require(
                item["amount"] + src["amount"] <= MAX
                and item["hours"] + src["hours"] <= 1000000,
                "Project limit reached",
            )
            link(
                "x_scope",
                parent=src["parent"],
                amount=src["amount"],
                hours=src["hours"],
                due=src["due"],
                name=src["name"],
            )
    elif k == "line":
        require(d["units"] * d["amount"] <= MAX, "Line total too high")
    elif k == "issue":
        items = [
            r.details for r in ops if r.kind == "line" and r.details["parent"] == parent
        ]
        base = sum(i["units"] * i["amount"] for i in items) - src["discount"]
        tax = (base * src["tax"] + 5000) // 10000
        link(
            "invoice",
            party=src["parent"],
            amount=base + tax,
            name=src["name"],
            due=schedule(prior).isoformat(),
            breakdown=[
                *[f"{i['name']} · {i['units']} × {money(i['amount'])}" for i in items],
                f"Discount {money(src['discount'])} · Tax {money(tax)}",
            ],
        )
    elif k == "convert":
        link("x_client", name=src["name"], contact=src["contact"])
    elif k == "retainer":
        require(
            not any(
                r.kind == "bill"
                and r.details["project"] == parent
                and r.details["cycle"] >= d["due"][:7]
                for r in ops
            ),
            "Choose a month after the last billed cycle",
        )
        d.update(cycle="Monthly", due=d["due"][:7] + "-01")
    elif k == "bill":
        cycle = schedule(prior)
        b = studio.project(rows)
        item = b["items"][src["parent"]]
        ids, total, minutes = retainer(b, item["id"], src, cycle)
        require(
            cycle <= page["today"]
            and not any(
                r.kind == "bill"
                and r.details["project"] == item["id"]
                and r.details["cycle"] == str(cycle)[:7]
                for r in ops
            ),
            "Future or already billed cycle",
        )
        require(
            total <= min(MAX, item["amount"] - item["paid"] - item["reserved"]),
            "Insufficient project budget",
        )
        link(
            "x_fixed",
            parent=item["id"],
            party=item["party"],
            amount=total,
            day=d["due"],
            entries=ids,
            name=f"Retainer {cycle:%Y-%m} · {minutes} min",
        )
        d.update(amount=total, cycle=str(cycle)[:7], project=item["id"])
    if "linked" in d and profile == "business":
        require(not business.books(s)["errors"], "Check ledger reconciliation")
    s.add(
        plans,
        id=body.id,
        profile=ns,
        kind=k,
        details=dict(**d, parent=parent, request=request),
        sequence=len(ops) + 1,
    )
    return s.save({"id": body.id})
