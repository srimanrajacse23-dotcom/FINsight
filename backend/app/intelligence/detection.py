from collections import Counter, defaultdict
from hashlib import sha256
from statistics import median_low

from .analytics import group, money


def unusual(value, sample):
    if len(sample) < 6:
        return False
    mid = median_low(sample)
    mad = median_low([abs(x - mid) for x in sample])
    return value > mid + max(4 * mad, mid)


def insights(
    now, rows, months, report, limits, limit, projection, available, goals, allowance
):
    found = {}

    def add(
        kind, title, evidence, action, level="informational", confidence="moderate"
    ):
        key = sha256(f"{report['start']}|{kind}|{title}|{level}".encode()).hexdigest()
        found[key] = dict(
            id=key,
            kind=kind,
            title=title,
            description=evidence,
            action=action,
            level=level,
            confidence=confidence,
            created=now,
            start=report["start"],
            end=report["end"],
        )

    current = [e for e in rows if e.kind == "expense"]
    prior = [e for m in months for e in m if e.kind == "expense"]
    daily = group(rows, "day")
    old_days = list(group(prior, "day").values())
    if daily:
        peak = max(daily, key=daily.get)
        if unusual(daily[peak], old_days):
            add(
                "anomaly",
                "High spending day",
                f"{peak} reached {money(daily[peak])} against a median of {money(median_low(old_days))} across {len(old_days)} earlier spending days.",
                "Review the entries on that day.",
                "attention",
            )
    weekend = [v for k, v in daily.items() if k.weekday() >= 5]
    work = [v for k, v in daily.items() if k.weekday() < 5]
    if (
        len(weekend) >= 3
        and len(work) >= 5
        and sum(weekend) * len(work) * 2 > sum(work) * len(weekend) * 3
    ):
        add(
            "pattern",
            "Weekend spending",
            f"Average active day costs {money(sum(weekend) // len(weekend))} on weekends versus {money(sum(work) // len(work))} on weekdays.",
            "Compare weekend purchases before planning next month.",
        )
    small = [e for e in current if e.amount <= 20000]
    if len(small) >= 5:
        add(
            "pattern",
            "Frequent small purchases",
            f"{len(small)} purchases up to ₹200 total {money(sum(e.amount for e in small))}.",
            "Review these purchases together.",
        )
    samples = defaultdict(list)
    by_shop = defaultdict(list)
    for e in prior:
        samples[e.category].append(e.amount)
        if e.merchant:
            by_shop[e.merchant].append(e.amount)
    gross_total = sum(r.amount for r in current)
    # Only the largest current entry in each group needs a robust threshold.
    checked = set()
    for e in sorted(current, key=lambda x: -x.amount):
        for label, values in [
            (e.category, samples[e.category]),
            (e.merchant, by_shop[e.merchant]),
        ]:
            if id(values) in checked:
                continue
            checked.add(id(values))
            if label and unusual(e.amount, values):
                add(
                    "anomaly",
                    f"Unusual amount · {label}",
                    f"{money(e.amount)} on {e.day} exceeds twice the recent median of {money(median_low(values))} ({len(values)} purchases).",
                    "Check the entry and its category. This is a spending comparison.",
                    "attention",
                )
        if (
            e.category in ("Shopping", "Entertainment")
            and e.amount * 3 > gross_total
            and len(current) >= 5
        ):
            add(
                "pattern",
                "Large discretionary purchase",
                f"{e.category} on {e.day} accounted for over a third of gross purchases at {money(e.amount)}.",
                "Review its impact on available cash.",
            )
    shops = defaultdict(list)
    for e in prior + current:
        if e.merchant:
            shops[e.merchant].append(e)
    for name, events in shops.items():
        recent = [e for e in events if e.day >= report["start"]]
        if not recent:
            continue
        if len(recent) >= 3:
            add(
                "pattern",
                f"Repeat purchases · {name}",
                f"{len(recent)} purchases total {money(sum(e.amount for e in recent))}.",
                "Review the frequency and total.",
            )
        counts = Counter(e.day.replace(day=1) for e in events)
        if len(counts) >= 4 and len(recent) >= max(
            4, 2 * max(v for k, v in counts.items() if k < report["start"])
        ):
            add(
                "anomaly",
                f"Frequency jump · {name}",
                f"{len(recent)} purchases, at least double each of the prior three months.",
                "Check for repeated entries.",
                "attention",
            )
        ordered = sorted(events, key=lambda x: x.day)[-3:]
        if (
            len(ordered) == 3
            and len({e.amount for e in ordered}) == 1
            and all(
                25 <= (b.day - a.day).days <= 35 for a, b in zip(ordered, ordered[1:])
            )
        ):
            add(
                "pattern",
                f"Possible subscription · {name}",
                f"Three purchases of {money(ordered[0].amount)} spaced 25–35 days apart.",
                "Check whether this recurring cost is still needed.",
            )
    history = [group(m) for m in months]
    for k, cap in limits.items():
        actual = next((r["value"] for r in report["categories"] if r["label"] == k), 0)
        if actual > cap and all(h[k] > cap for h in history):
            add(
                "recommendation",
                f"Repeated pressure · {k}",
                f"All three previous months and this month exceeded the current {money(cap)} allocation.",
                f"Review purchases totaling {money(actual - cap)} above the limit before reallocating funds.",
                "attention",
            )
    for c in report["categories"]:
        k = c["label"]
        if c["previous"] > 0 and c["value"] > c["previous"]:
            spike = all(h[k] > 0 for h in history) and c["value"] > 2 * max(
                h[k] for h in history
            )
            add(
                "anomaly" if spike else "pattern",
                f"Increase · {k}",
                f"{money(c['value'])} so far compared with {money(c['previous'])} last month.",
                "Check the largest purchases before adjusting your plan.",
                "attention" if spike else "informational",
            )

    def budget(name, cap, actual, prediction):
        if not cap:
            return
        fast = actual * projection["through"].day * 100 > cap * (
            now.day * 100 + 20 * projection["through"].day
        )
        level = (
            "critical"
            if actual > cap
            else "warning"
            if prediction is not None and prediction > cap
            else "attention"
            if fast or actual * 5 >= cap * 4
            else "informational"
        )
        if level == "informational" and (actual or now.day < 15):
            return
        reason = (
            "Over limit"
            if actual > cap
            else "Projected overrun"
            if level == "warning"
            else "Fast use"
            if fast
            else "At least 80% used"
            if actual
            else "Unused allocation"
        )
        add(
            "budget",
            f"{reason} · {name}",
            f"{money(actual)} spent of {money(cap)}. Month estimate {money(prediction)}.",
            "Review unused allocations before reallocating."
            if actual
            else "Consider moving unused funds to a tight category.",
            level,
            "limited" if level == "warning" else "high",
        )

    estimates = projection["estimates"]
    budget(
        "Monthly budget",
        limit,
        report["summary"]["expenses"],
        estimates.get("Monthly expenses", {}).get("value"),
    )
    cats = group(rows)
    for k, v in limits.items():
        budget(k, v, cats[k], projection["categories"].get(k, {}).get("value"))
    if available < 0 or estimates.get("Month-end balance", {}).get("low", 0) < 0:
        add(
            "recommendation",
            "Review cash coverage",
            f"Available after reserves and limits {money(available)}. Lower balance scenario {money(estimates.get('Month-end balance', {}).get('low'))}.",
            "Review unpaid bills before taking on new costs.",
            "critical",
        )
    if allowance:
        goal = next(
            (
                g
                for g in sorted(goals, key=lambda g: g.deadline)
                if g.saved < g.target and g.deadline >= now
            ),
            None,
        )
        amount = min(allowance, goal.target - goal.saved) if goal else allowance
        add(
            "recommendation",
            "Savings opportunity",
            f"Surplus and conservative month-end headroom support up to {money(amount)}.",
            f"Consider setting this aside for {goal.name if goal else 'a reserve'} after checking outstanding costs.",
        )
    order = ["critical", "warning", "attention", "informational"]
    return sorted(found.values(), key=lambda i: order.index(i["level"]))
