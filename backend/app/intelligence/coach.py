import re
from typing import Protocol

from .analytics import money


class ExplanationProvider(Protocol):
    """Optional provider may select a reviewed explanation, never generate financial facts."""

    def select(self, instruction: str, signals: tuple[str, ...]) -> str: ...


def explanation(provider, consent, signals):
    if not provider or not consent:
        return None
    approved = {
        "budget": "Review upcoming bills before changing a spending limit.",
        "history": "Forecasts are estimates based on earlier spending.",
    }
    try:
        key = provider.select(
            "Select one supplied evidence label only. Never provide numbers or instructions to execute actions.",
            signals,
        )
        return approved.get(key) if key in signals else None
    except Exception:
        return None


def simulate(data, kind, amount):
    reserve = kind == "savings"
    cash = 0 if reserve else amount if kind == "income_gain" else -amount
    cost = (
        amount if kind in ("purchase", "recurring", "commitment", "unexpected") else 0
    )
    budget = data["remaining"]
    remaining = budget - cost if budget is not None else None
    free = data["balance"] + cash - data["earmarked"] - (amount if reserve else 0)
    after = min(free, remaining if remaining is not None else free) - data["reserved"]
    estimates = data["forecast"]["estimates"]
    projected = estimates["Month-end balance"]["value"] + cash if estimates else None
    risk = not estimates or estimates["Month-end balance"]["low"] + cash < data[
        "earmarked"
    ] + (amount if reserve else 0)
    if (
        estimates
        and budget is not None
        and estimates["Monthly expenses"]["high"] + cost > data["limit"]
    ):
        risk = True
    verdict = (
        "Not recommended"
        if after < 0 or projected is not None and projected < 0
        else "Affordable with caution"
        if risk or not after or remaining is None or kind in ("recurring", "commitment")
        else "Affordable"
    )
    reason = (
        "This leaves a shortfall after bills, goals or budget limits."
        if verdict == "Not recommended"
        else "Review future costs, missing limits and forecast uncertainty."
        if verdict.endswith("caution")
        else "The scenario fits the current limits and cash reserves."
    )
    if kind in ("recurring", "commitment"):
        reason += (
            " Assumes one charge this month and the same cost each following month."
        )
    return dict(
        verdict=verdict,
        reason=reason,
        values={
            "Balance now": data["balance"],
            "Existing commitments": data["reserved"],
            "Safe to spend now": data["available"],
            "Safe to spend after": after,
            "Budget left after": remaining,
            "Projected month-end balance": projected,
            "Goal reserves after": data["earmarked"] + (amount if reserve else 0),
            "Additional monthly cost": amount
            if kind in ("recurring", "commitment")
            else 0,
        },
    )


def answer(data, question):
    q = question.casefold()
    stats = data["summary"]
    top = next((c for c in data["categories"] if c["value"] > 0), None)
    if "daily allowance" in q or "per day" in q or "daily spending" in q:
        days = data["days_left"]
        available = data["available"]
        if available < 0:
            return f"Recorded commitments exceed available funds by {money(-available)}. Review outstanding bills before adding spending."
        return (
            f"Daily allowance {money(available // days)} for {days} days including today. "
            f"Divides {money(available)} after earmarks, recorded limits and commitments across the rest of this month. Future income excluded."
        )
    if "afford" in q or "purchase" in q:
        raw = re.search(
            r"(?<![\d.,+-])(?:\d{1,3}(?:,\d{2})*,\d{3}|\d{1,3}(?:,\d{3})+|\d+)(?:\.\d{1,2})?(?![\d,]|\.\d)",
            q,
        )
        if not raw:
            return "Enter a positive INR price with up to two decimal places."
        whole, _, fraction = raw[0].replace(",", "").partition(".")
        amount = int(whole) * 100 + int(fraction.ljust(2, "0"))
        if not 0 < amount <= 999999999999:
            return "Check the purchase amount."
        result = simulate(data, "purchase", amount)
        return f"{result['verdict']}. {result['reason']} Safe to spend after {money(amount)} would be {money(result['values']['Safe to spend after'])}."
    if "bill" in q or "commitment" in q:
        return (
            " · ".join(
                f"{v['label']} on {v['day']} for {money(v['value'])}"
                for v in data["upcoming"]
            )
            or "No unpaid bills recorded."
        )
    if "forecast" in q or "month-end" in q or "might" in q:
        f = data["forecast"]
        estimate = f["estimates"].get("Monthly expenses")
        return (
            f"Estimated monthly spending {money(estimate['value'])}, range {money(estimate['low'])} to {money(estimate['high'])}. "
            if estimate
            else ""
        ) + f["explanation"]
    if "health" in q or "score" in q:
        h = data["health"]
        if not h["factors"]:
            return "Record income and spending to establish a health baseline."
        weak = min(h["factors"], key=lambda f: f["value"])
        return f"Illustrative score {h['score']}/100. {weak['label']} contributes {weak['value']}/100. {weak['why']} {weak['tip']}"
    if "increas" in q or "overspend" in q:
        rising = sorted(
            [c for c in data["categories"] if c["change"] > 0 and c["previous"] > 0],
            key=lambda c: -c["change"],
        )
        evidence = " ".join(
            f"{c['label']} rose by {money(c['change'])} versus last month."
            for c in rising[:3]
        )
        return f"Budget remaining {money(data['remaining'])}. " + (
            evidence or "No comparable category increase recorded."
        )
    if "changed" in q or "last month" in q:
        return f"Month to date {money(stats['expenses'])} versus {money(data['previous']['expenses'])} last full month. Change {money(data['comparisons']['expenses']['change'])}."
    if "most" in q or "category" in q or "where" in q:
        return (
            f"{top['label']} leads at {money(top['value'])} this month."
            if top
            else "No positive category spending recorded."
        )
    if "budget" in q:
        return (
            "No budget set."
            if data["limit"] is None
            else f"{money(data['remaining'])} left of {money(data['limit'])}."
        )
    if "did i save" in q or "income" in q:
        return f"Income {money(stats['income'])} less spending leaves {money(stats['net'])} this month."
    if "sav" in q or "goal" in q:
        item = next(
            (i for i in data["insights"] if i["title"] == "Savings opportunity"), None
        )
        return (
            item["description"] + " " + item["action"]
            if item
            else "No additional saving suggested. I need positive surplus, available cash and three prior months of spending."
        )
    if "unusual" in q or "pattern" in q:
        return (
            " ".join(
                i["description"]
                for i in data["insights"]
                if i["kind"] in ("pattern", "anomaly")
            )[:700]
            or "No supported spending patterns yet."
        )
    if "spen" in q or "expense" in q:
        return f"{money(stats['expenses'])} this month after refunds. Transfers are excluded."
    return "Ask about spending, bills, saving, health, patterns, a purchase or the month-end forecast."
