"""Read-only review of posted movement in one workspace, in integer paise."""

from collections import Counter, defaultdict
from datetime import date, datetime, time, timedelta

from fastapi import HTTPException

from . import business, planner, studio
from . import models as m
from .intelligence.analytics import money
from .intelligence.context import build
from .ledger import zone


def facts(s, p, today, inputs):
    result = []
    add = result.append
    if p == "personal":
        data = build(s)
        add(f"Safe to spend after commitments and goals · {money(data['available'])}")
        months = data["months"][:-1]
        cost = sum(x["expenses"] for x in months[-3:])
        if cost > 0:
            add(
                f"Runway at last three months’ spending · {max(0, data['balance'] - data['earmarked']) * 90 // cost} days"
            )
        from .personal_plan import records

        linked = {
            key
            for row in records(s)
            if row.kind == "debt"
            for key in row.details["shares"]
        }
        if linked:
            due = [
                b.due.astimezone(zone).date()
                for b in s.rows(m.bills, m.bills.c.status == "active")
                if b.id in linked
            ]
            if due:
                add(
                    f"Last scheduled debt instalment · {max(due)} · {max(0, (max(due) - today).days)} days left assuming timely payments"
                )
        streak = 0
        for row in reversed(months):
            if row["net"] <= 0:
                break
            streak += 1
        add(f"Positive cash flow · {streak} consecutive completed months")
        if len(months) >= 6:
            a, b = months[-6:-3], months[-3:]

            def delta(k):
                return sum(x[k] for x in b) - sum(x[k] for x in a)

            if all(x["income"] for x in a + b) and delta("expenses") > max(
                0, delta("income")
            ):
                add(
                    "Lifestyle watch · spending rose faster than income in the last three full months versus the prior three."
                )
        return result
    rows = planner.records(s, p)
    if p == "business":
        parties, docs = business.project(rows)
        durations = {}
        for kind, label in [("invoice", "Customers"), ("payable", "Suppliers")]:
            totals = Counter()
            days = []
            for d in docs.values():
                if d["kind"] != kind:
                    continue
                totals[parties.get(d.get("party"), {}).get("name", "Unassigned")] += (
                    d["amount"] - d["credited"]
                )
                if not d["remaining"] and d["paid"] and d["history"]:
                    days.append(
                        (
                            date.fromisoformat(d["history"][-1]["day"])
                            - date.fromisoformat(d["issued"])
                        ).days
                    )
            if totals:
                add(
                    label
                    + " by billed value · "
                    + ", ".join(f"{k} {money(v)}" for k, v in totals.most_common(5))
                )
            if days:
                durations[kind] = sum(days) // len(days)
        if len(durations) == 2:
            inputs["gap"] = durations["invoice"] - durations["payable"]
            add(
                f"Settlement gap · {durations['invoice'] - durations['payable']} days (mean collection less payment time, excludes inventory)"
            )
        b = business.books(s)
        if b["gross"] > 0 and not b["errors"]:
            add(
                "Break-even revenue at current gross margin · "
                + money(
                    (b["revenue"] * (b["gross"] - b["net"]) + b["gross"] - 1)
                    // b["gross"]
                )
            )
        payroll = Counter()
        costs = Counter()
        ops = planner.records(s, "ops-business")
        wages = {r.id: r.details for r in ops if r.kind == "payroll"}
        for r in ops:
            if (
                r.kind == "approve"
                and (bill := docs.get(r.details["linked"]))
                and bill["kind"] == "payable"
            ):
                costs[r.details["department"]] += bill["amount"]
                if wage := wages.get(r.details["parent"]):
                    payroll[wage["period"][:7]] += wage["amount"]
        for month in sorted(payroll, reverse=True)[:3]:
            add(f"{month} · approved payroll {money(payroll[month])}")
        inputs["costs"] = dict(costs)
        for k, v in costs.most_common():
            add(f"{k} · approved costs {money(v)}")
        return result
    book = studio.project(rows)
    items = list(book["items"].values())
    if p == "merchant":
        suppliers = Counter()
        for o in book["orders"].values():
            suppliers[
                book["people"]
                .get(o.get("party") or book["items"][o["parent"]].get("party"), {})
                .get("name", "Unassigned")
            ] += o["units"] - o.get("cancelled", 0)
        for k, v in suppliers.most_common(5):
            add(f"{k} · {v} units ordered")
        if items:
            ranked = sorted(items, key=lambda i: i["sold"])
            for title, i in [("Best seller", ranked[-1]), ("Slowest", ranked[0])]:
                add(f"{title} · {i['name']} · {i['sold']} units")
            for i in items:
                if i["units"] + i["stored"] and not i["sold"]:
                    add("No recorded sales · " + i["name"])
                if (
                    i.get("day")
                    and i["day"] <= str(today + timedelta(days=30))
                    and i["units"] + i["stored"]
                ):
                    add(f"Check expiry · {i['name']} · {i['day']}")
        return result
    ops = planner.records(s, "ops-freelancer")
    proposals = {r.id for r in ops if r.kind == "proposal"}
    if proposals:
        won = sum(
            r.kind == "approve" and r.details.get("parent") in proposals for r in ops
        )
        add(f"Proposals accepted · {won} of {len(proposals)}")
    pipeline_by_month = Counter()
    clients = Counter()
    pipeline = minutes = 0
    for i in items:
        if i.get("party"):
            clients[i["party"]] += i["paid"]
        pipeline += i["amount"] - i["paid"]
        if i["paid"] < i["amount"]:
            pipeline_by_month[i["due"][:7]] += i["amount"] - i["paid"]
            minutes += max(0, i["hours"] * 60 - i["minutes"])
        net = i["paid"] - i["expenses"]
        rate = money(net * 60 // i["minutes"]) if i["minutes"] else "no time logged"
        add(f"{i['name']} · net {money(net)} · per hour {rate}")
    if sum(clients.values()):
        add(
            f"Largest client · {100 * max(clients.values()) // sum(clients.values())}% of assigned receipts"
        )
    if items:
        add(
            f"Outstanding contracts · {money(pipeline)} · {minutes // 60} h {minutes % 60} min planned work left"
        )
    for month, total in sorted(pipeline_by_month.items())[:6]:
        add(
            f"Contract value outstanding by deadline · {month} · {money(total)} (collection timing may vary)"
        )
    delays = [
        (
            date.fromisoformat(x["payments"][-1]["day"]) - date.fromisoformat(x["day"])
        ).days
        for x in book["docs"].values()
        if x["paid"] == x["amount"] and x.get("payments") and x.get("day")
    ]
    if delays:
        add(
            f"Payment planning · allow {max(0, sum(delays) // len(delays))} days beyond due date based on {len(delays)} paid invoices"
        )
    return result


def review(s, p, start, end, today):
    if not date(2000, 1, 1) <= start <= end <= today or (end - start).days > 365:
        raise HTTPException(422, "Choose up to 366 days through today")
    previous = start - timedelta(days=(end - start).days + 1)
    if start.day == 1 and (end + timedelta(days=1)).day == 1:
        from .ledger import shift

        previous = shift(
            start, -((end.year - start.year) * 12 + end.month - start.month + 1), 1
        )
    lo = datetime.combine(previous, time.min, zone)
    hi = datetime.combine(end + timedelta(days=1), time.min, zone)
    days = defaultdict(lambda: [0, 0, 0])
    groups = Counter()
    recurrence = defaultdict(list)
    hours = Counter()
    prior = [0, 0]

    def post(at, kind, value, group, label):
        local = at.astimezone(zone)
        d = local.date()
        side = int(kind not in ("income", "receipt", "sale"))
        if p == "personal" and kind == "refund":
            value = -value
        if d < start:
            prior[side] += value
        else:
            days[str(d)][side] += value
            days[str(d)][2] += 1
            if side:
                groups[group] += value
            if kind == "sale" and local.time() != time.min:
                hours[f"{local:%a %H}:00"] += value
        if kind == "expense" and label:
            recurrence[label].append((d, value))

    if p == "personal":
        from .intelligence.context import events

        for r in events(s, previous, hi.date()):
            post(
                datetime.combine(r.day, time.min, zone),
                r.kind,
                r.amount,
                r.category,
                r.merchant,
            )
    else:
        c = m.work_entries.c
        for r in s.rows(m.work_entries, c.profile == p, c.posted >= lo, c.posted < hi):
            post(r.posted, r.kind, r.amount, r.label, r.label)
        if p == "merchant":
            c = m.plans.c
            for r in s.rows(
                m.plans,
                c.profile == p,
                c.kind == "x_cost",
                c.created >= lo,
                c.created < hi,
            ):
                post(r.created, "cost", r.details["amount"], "Operating costs", "")
    repeats = []
    for name, values in recurrence.items():
        values.sort()
        if (
            len(values) >= 2
            and all(25 <= (b[0] - a[0]).days <= 35 for a, b in zip(values, values[1:]))
            and values[-1][0] >= start
        ):
            change = values[-1][1] - values[-2][1]
            repeats.append(
                name
                + " · possible monthly charge"
                + (" up " + money(change) if change > 0 else "")
            )
    from .repository import require

    totals = [sum(d[i] for d in days.values()) for i in range(2)]
    require(
        all(
            abs(n) <= 9007199254740991
            for n in [
                *groups.values(),
                *prior,
                *totals,
                totals[0] - totals[1],
                prior[0] - prior[1],
                totals[0] - totals[1] - prior[0] + prior[1],
            ]
        ),
        "Choose a smaller range",
    )
    inputs = {}
    return dict(
        start=start,
        end=end,
        previous=previous,
        prior=prior,
        days=days,
        groups=dict(groups.most_common()),
        hours=hours,
        facts=facts(s, p, today, inputs),
        inputs=inputs,
        repeats=repeats,
    )
