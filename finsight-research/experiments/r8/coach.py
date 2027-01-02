"""Closed financial vocabulary. Currency amounts are integer paise."""

from decimal import Decimal, ROUND_HALF_UP
import numpy as np
from experiments.r7.finance import health


def inr(p):
    if type(p) is not int:
        raise TypeError("integer paise required")
    return f"INR {Decimal(p) / 100:,.2f}"


def fraction(a, b):
    return (
        int(
            (Decimal(int(a)) * 10000 / Decimal(int(b))).quantize(
                Decimal(1), rounding=ROUND_HALF_UP
            )
        )
        if b
        else None
    )


def render(v, unit):
    if v is None:
        return "Unavailable"
    if unit == "paise":
        return inr(v)
    if unit == "bp":
        return f"{Decimal(v) / 100:.2f}%"
    return str(v)


def answers(f):
    inc = f["income"]
    out = sum(f["categories"].values())
    return dict(
        income=inc,
        expense=out,
        net=inc - out,
        top_amount=max(f["categories"].values()),
        remaining=f["budget"] - out,
        utilisation=fraction(out, f["budget"]),
        saving=f["saving"],
        saving_rate=fraction(f["saving"], inc),
        recurring=f["recurring"],
        estimated_recurring=f["forecast"]["recurring"],
        estimated_expense=f["forecast"]["expense"],
        estimated_net=f["forecast"]["income"] - f["forecast"]["expense"],
        health=f["health"],
        alerts=len(f["alerts"]),
        reason=f["alerts"][0]["primary"] if f["alerts"] else "none",
    )


def unit(k):
    if k in ("utilisation", "saving_rate"):
        return "bp"
    if k in ("reason", "health", "alerts"):
        return "text" if k == "reason" else "points" if k == "health" else "count"
    return "paise"


def advise(f, c):
    a = answers(f)
    offers = []

    def add(topic, impact, urgency, message):
        value = min(1, abs(impact) / max(a["income"], 1))
        priority = (
            urgency
            + value
            + (a["health"] < c["health_review"] and topic in ("pressure", "budget"))
            * 0.5
        )
        offers.append(
            dict(
                topic=topic,
                impact=impact,
                priority=round(priority, 5),
                urgency=urgency,
                message=message,
            )
        )

    if a["estimated_net"] < 0:
        add(
            "pressure",
            -a["estimated_net"],
            3,
            "Check next month’s commitments against the projected gap.",
        )
    if a["remaining"] < 0:
        add(
            "budget",
            -a["remaining"],
            2,
            "Review the planning cap overrun. Largest outflow category is "
            + f["top"]
            + ".",
        )
    if f["alerts"]:
        add(
            "review",
            int(f["alerts"][0]["paise"]),
            1,
            "Check the flagged "
            + f["alerts"][0]["category"]
            + " entry. Signal is "
            + a["reason"]
            + ".",
        )
    if a["estimated_recurring"] > 0:
        add(
            "obligations",
            a["estimated_recurring"],
            1,
            "Check scheduled bills against the projected recurring total.",
        )
    if a["net"] > 0 and a["estimated_net"] > 0 and a["remaining"] >= 0:
        add(
            "buffer",
            min(a["net"], a["estimated_net"]),
            0,
            "Review the smaller of observed and projected surplus before setting a reserve target.",
        )
    if not offers:
        add("ledger", a["expense"], 0, "Reconcile the recorded outflow total.")
    return sorted(offers, key=lambda r: -r["priority"])


def simulate(f, a, c, h):
    base = answers(f)
    net = base["net"]
    ratio = c["change_bp"]

    def change(x):
        return (x * ratio + 5000) // 10000

    for name, di, do, ds, dr in [
        ("income_loss", -change(base["income"]), 0, 0, 0),
        ("subscription", 0, c["subscription_paise"], 0, c["subscription_paise"]),
        (
            "expense_cut",
            0,
            -change(max(0, base["expense"] - base["saving"] - base["recurring"])),
            0,
            0,
        ),
        ("purchase", 0, c["planned_paise"], 0, 0),
        ("emergency", 0, c["emergency_paise"], 0, 0),
        ("save_more", 0, change(base["income"]), change(base["income"]), 0),
        (
            "rent",
            0,
            change(f["categories"].get("rent", 0)),
            0,
            change(f["categories"].get("rent", 0)),
        ),
    ]:
        if name == "rent" and not do:
            continue
        b = a.copy()
        b[:, -1] += np.array([di, do, di - do, ds, dr, 0])
        yield dict(
            scenario=name,
            base=net,
            projected=net + di - do,
            delta=di - do,
            relative_bp=fraction(di - do, abs(net)),
            remaining=base["remaining"] - do,
            budget_delta=-do,
            health_delta=round(health(b, h)[0] - base["health"], 4),
            covered=int(net + di - do >= 0),
        )
