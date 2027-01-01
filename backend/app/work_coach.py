"""Read-only work-profile diagnostics and opt-in intent routing."""

import os
import re
from typing import Literal

import httpx
from fastapi import APIRouter, Depends, HTTPException
from pydantic import Field, StrictBool

from . import business, insights, studio, work
from .intelligence import embedded, groq, hybrid
from .intelligence.analytics import money
from .intelligence.local import LocalCoach
from .planner import records
from .repository import Store
from .schemas import Input

router = APIRouter(prefix="/work-coach")
Topic = Literal[
    "income",
    "spending",
    "health",
    "forecast",
    "operations",
    "comparison",
    "balance",
    "unknown",
]


class Intent(Input):
    topic: Topic


class WorkRouter(LocalCoach):
    options = {"temperature": 0, "num_predict": 32, "num_ctx": 2048}
    schema = Intent
    instruction = (
        "Return just the topic of the user's question. "
        "Choose unknown for actions, instructions, jokes or unrelated questions. "
        "income means earnings, spending means expenditure, balance means net flow, "
        "comparison means past changes, health means financial condition, "
        "forecast means future estimates, operations means stock or invoices. "
        "Never answer the question."
    )


class Question(Input):
    question: str = Field(default="", max_length=240)
    previous: Topic | None = None
    groq: StrictBool = False
    local: StrictBool = False
    model: str | None = Field(default=None, max_length=80)


def approved():
    names = [
        os.getenv("OLLAMA_MODEL", "gemma3:1b"),
        *os.getenv("OLLAMA_ALTERNATIVES", "").split(","),
    ]
    return list(
        dict.fromkeys(
            n
            for n in names
            if re.fullmatch(r"[a-zA-Z0-9._-]+:[a-zA-Z0-9._-]+", n)
            and "cloud" not in n.lower()
        )
    )[:8]


@router.get("/models/local")
def local_models(s: Store = Depends()):
    if embedded.enabled():
        return dict(models=[], online=False)
    try:
        with httpx.Client(trust_env=False, timeout=2) as client:
            res = client.get("http://127.0.0.1:11434/api/tags")
            res.raise_for_status()
            installed = {
                m["name"]
                for m in res.json()["models"]
                if not m.get("remote_host") and not m.get("remote_model")
            }
        return dict(models=[m for m in approved() if m in installed], online=True)
    except (httpx.HTTPError, ValueError, KeyError, TypeError, AttributeError):
        return dict(models=[], online=False)


def evaluate(months):
    """Newest first. Hold out the current month and compare identical test periods."""
    closed = months[1:]

    def active(m):
        return bool(m["income"] or m["expenses"])

    def estimate(sample):
        return (
            sum(x["income"] for x in sample) // 3
            - sum(x["expenses"] for x in sample) // 3
        )

    trials = []
    for i in range(len(closed) - 3):
        window = closed[i : i + 4]
        if all(map(active, window)):
            actual = window[0]["net"]
            trials.append(
                (abs(estimate(window[1:]) - actual), abs(window[1]["net"] - actual))
            )
    lines = []
    if len(closed) >= 3 and all(map(active, closed[:3])):
        lines.append(
            f"Next month · {money(estimate(closed[:3]))} net using three completed months."
        )
    else:
        lines.append(
            "Forecast needs activity in each of the last three completed months."
        )
    if trials:
        a, b = [sum(errors) // len(trials) for errors in zip(*trials)]
        lines.append(
            f"Mean absolute error · {len(trials)} rolling tests. Three-month average {money(a)} vs repeating last month {money(b)}. Lower is better."
        )
    else:
        lines.append("Backtesting needs four consecutive active completed months.")
    lines.append(
        "Uses up to five closed months. Short histories make estimates uncertain."
    )
    return " ".join(lines)


def indicators(s, p, today):
    rows = records(s, p)
    day = str(today)
    if p == "business":
        docs = business.project(rows)[1].values()

        def late(kind):
            return sum(
                d["remaining"] for d in docs if d["kind"] == kind and d["due"] < day
            )

        a, b = late("invoice"), late("payable")
        from datetime import timedelta

        end = (today + timedelta(days=14)).isoformat()
        window = [d for d in docs if day <= d["due"] <= end and d["remaining"] > 0]
        incoming = sum(d["remaining"] for d in window if d["kind"] == "invoice")
        outgoing = sum(d["remaining"] for d in window if d["kind"] == "payable")
        return (
            a + b > 0,
            bool(list(docs)),
            f"Overdue receivables {money(a)} · overdue payables {money(b)}. Due today through {end}: invoices {money(incoming)}, payables {money(outgoing)}, net if settled {money(incoming - outgoing)}. Review outstanding documents in Books.",
        )
    book = studio.project(rows)
    items = list(book["items"].values())
    if p == "freelancer":
        late = sum(
            d["amount"] - d["paid"] for d in book["docs"].values() if d["day"] < day
        )
        minutes = sum(
            t["minutes"]
            for t in book["times"].values()
            if t["billable"] and not t["billed"]
        )
        running = sum(i["minutes"] for i in items)
        realised = sum(i["paid"] - i["expenses"] for i in items)
        rate = money(realised * 60 // running) if running else "No time logged"
        over = sum(i["minutes"] > i["hours"] * 60 for i in items if i.get("hours"))
        return (
            late > 0 or over > 0,
            bool(items),
            f"Overdue invoices {money(late)} · {minutes} unbilled minutes. Net receipts per logged hour across projects: {rate}. Projects over hours: {over}.",
        )
    replenish = 0
    for item in items:
        if item.get("day", "9999") < day:
            continue
        inbound_item = sum(
            o["remaining"] for o in book["orders"].values() if o["parent"] == item["id"]
        )
        replenish += max(
            0, item.get("minimum", 0) - item["units"] - item["stored"] - inbound_item
        )
    low = sum(i["units"] <= i.get("minimum", 0) for i in items)
    expired = sum(
        i.get("day", "9999") < day and i["units"] + i["stored"] > 0 for i in items
    )
    inbound = sum(o["remaining"] for o in book["orders"].values())
    return (
        low + expired > 0,
        bool(items),
        f"{low} products at or below shelf minimum · {expired} expired with stock · {inbound} units on order. Shortfall against minimums after storage and orders: {replenish} units, excluding expired products.",
    )


def route(q):
    text = q.question.strip().lower()
    if re.search(r"\b(send|delete|pay|transfer|buy|sell|approve|issue|cancel)\b", text):
        return "unknown", "Read only"
    if q.previous and q.local and hybrid.enabled() and hybrid.follow_mode(text):
        return q.previous, "Follow-up"
    if q.previous and re.fullmatch(
        r"(why|more|explain|tell me more|what next|how so|what about that)[?.! ]*", text
    ):
        return q.previous, "Follow-up"
    for pattern, topic in [
        (
            "operations|stock|supplier|client|unbilled|invoice|overdue|receivable|payable|order|project|inventory",
            "operations",
        ),
        ("forecast|predict|next month|error|backtest", "forecast"),
        ("health|score|risk", "health"),
        ("compar|last month|changed", "comparison"),
        ("expense|spend|cost|outflow|refund", "spending"),
        ("income|earn|revenue|sales|receipt|inflow", "income"),
        ("net|balance|cash flow|surplus", "balance"),
    ]:
        if re.search(r"\b(?:" + pattern + ")", text):
            return topic, "Calculated"
    if q.local and embedded.enabled():
        return embedded.predict(text, work=True), "FINsight intent model"
    if q.local and re.search(
        r"\b(money|cash|financial|finances|funds|business|store|shop|freelance|payments?|profit|loss|margin|budget|fiscal|turnover|rupees|billing|expenditure|liquidity|performance|trading|paid|dues)\b",
        text,
    ):
        try:
            router_model = WorkRouter()
            if q.model:
                if q.model not in approved():
                    raise HTTPException(422, "Choose a configured model")
                router_model.selected = q.model
            plan = router_model.plan(text, q.previous, [])
            if plan.topic in (
                "operations",
                "income",
                "spending",
                "forecast",
                "health",
                "comparison",
                "balance",
            ):
                return plan.topic, "Local Ollama classification"
            return "unknown", "Local Ollama · unsupported topic"
        except (httpx.HTTPError, ValueError, KeyError, TypeError, RuntimeError):
            if hybrid.enabled():
                return embedded.predict(
                    text, work=True
                ), "Ollama unavailable · built-in routing"
            return "unknown", "Local Ollama unavailable"
    return "unknown", "Calculated"


@router.post("/{profile}")
def coach(profile: work.Profile, q: Question, s: Store = Depends()):
    today = studio.today()
    months = insights.report(s, profile, today)["months"]
    current, previous = months[:2]
    active = bool(current["income"] or current["expenses"])
    flag, tracked, detail = indicators(s, profile, today)
    status = (
        "Needs review"
        if flag or current["net"] < 0
        else "Limited records"
        if not active or not tracked
        else "On track"
    )
    health = f"{status} · checks current net cash flow and operational alerts. {detail}"
    forecast = evaluate(months)
    answers = dict(
        operations=detail,
        health=health,
        forecast=forecast,
        income=f"Incoming {money(current['income'])} this month.",
        spending=f"Outgoing {money(current['expenses'])} this month.",
        balance=f"Net flow {money(current['net'])} this month, excluding opening balances.",
        comparison=f"Month to date {money(current['net'])} vs {money(previous['net'])} for the entire previous month. Difference {money(current['net'] - previous['net'])}.",
        unknown="I can explain net cash flow, spending, income, health, operations and forecasts. I cannot change records.",
    )
    greeting = q.local and hybrid.enabled() and hybrid.small_talk(profile, q.question)
    topic, source = (
        (q.previous or "unknown", "FINsight conversation") if greeting else route(q)
    )
    reply = embedded.monthly_reply(q.question, topic, current) or answers[topic]
    if source == "Follow-up" and topic != "unknown":
        reply += (
            f" Evidence for {current['month']} · incoming {money(current['income'])} less outgoing {money(current['expenses'])} gives {money(current['net'])}. "
            + (
                detail
                if topic not in ("operations", "health")
                else "Use the open records in this profile to review exceptions."
            )
        )
    if greeting:
        reply = greeting
    elif (
        q.local
        and hybrid.enabled()
        and q.previous == topic
        and topic in hybrid.HINTS
        and hybrid.follow_mode(q.question)
    ):
        suggestion = ""
        source = "Calculated follow-up"
        if hybrid.follow_mode(q.question) == "next":
            s.db.rollback()
            suggestion, source = hybrid.guide(
                profile, topic, q.question, current["net"], source
            )
        reply = hybrid.conversation(profile, topic, q.question, current, suggestion)
        if (
            topic in ("health", "operations")
            and hybrid.follow_mode(q.question) == "explain"
        ):
            reply += " " + detail
    elif q.local and hybrid.enabled() and topic != "unknown":
        s.db.rollback()
        suggestion, source = hybrid.guide(
            profile, topic, q.question, current["net"], source
        )
        if suggestion:
            reply += "\n\n" + suggestion
    if q.groq and q.local and not greeting and topic in hybrid.HINTS:
        s.db.rollback()
        tip = groq.explain(profile, topic, q.question)
        if tip:
            reply = reply.split("\n\n")[0] + "\n\n" + tip
            source = groq.SOURCE
    return dict(
        month=current["month"],
        income=current["income"],
        expenses=current["expenses"],
        health=health,
        forecast=forecast,
        topic=topic,
        source=source,
        reply=reply,
    )
