import re
from datetime import date, datetime, timedelta
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, Field

from ..auth import now
from ..ledger import shift, zone
from ..models import insight_history
from ..repository import Store
from ..schemas import Amount, Input
from . import groq
from .analytics import group, money, summary
from .backtest import Evaluation, evaluate
from .coach import simulate
from .context import build, events
from .local import Topic, respond

router = APIRouter()


class Metric(BaseModel):
    income: int
    expenses: int
    net: int
    savings_rate: int | None
    count: int


class Item(BaseModel):
    id: str
    title: str
    kind: str
    description: str
    confidence: str
    level: str
    action: str
    start: date
    end: date
    created: datetime
    saved: bool


class Comparison(BaseModel):
    change: int
    basis_points: int | None
    direction: Literal["up", "down", "flat"]


class Category(Comparison):
    label: str
    value: int
    previous: int
    limit: int | None
    left: int | None
    used: int | None
    share: int | None


class Merchant(Comparison):
    label: str
    value: int
    previous: int
    count: int
    average: int | None


class Estimate(BaseModel):
    low: int
    value: int
    high: int


class Forecast(BaseModel):
    history: list[dict]
    through: date
    confidence: Literal["limited", "insufficient"]
    explanation: str
    estimates: dict[str, Estimate]
    categories: dict[str, Estimate]


class Factor(BaseModel):
    label: str
    value: int = Field(ge=0, le=100)
    why: str
    tip: str


class Health(BaseModel):
    score: int | None = Field(ge=0, le=100)
    method: str
    factors: list[Factor]


class Report(BaseModel):
    model_config = ConfigDict(extra="forbid")
    start: date
    end: date
    prior: date
    summary: Metric
    previous: Metric
    comparisons: dict[str, Comparison]
    averages: dict[str, int]
    highest: str | None
    lowest: str | None
    largest: list[dict]
    classification: dict[str, int]
    categories: list[Category]
    merchants: list[Merchant]
    forecast: Forecast | None = None
    health: Health | None = None
    balance: int | None = None
    limit: int | None = None
    reserved: int | None = None
    earmarked: int | None = None
    available: int | None = None
    remaining: int | None = None
    allowance: int | None = None
    commitments: list[dict] = []
    upcoming: list[dict] = []
    calendar: list[dict]
    months: list[dict]
    insights: list[Item] = []


class Question(Input):
    groq: bool = Field(default=False, strict=True)
    local_ai: bool = Field(default=False, strict=True)
    previous: Topic | None = None
    question: str = Field(min_length=1, max_length=200)


class Scenario(Input):
    kind: Literal[
        "purchase",
        "recurring",
        "commitment",
        "savings",
        "income_gain",
        "income_loss",
        "unexpected",
    ]
    amount: Amount


class Result(BaseModel):
    verdict: str
    reason: str
    values: dict[str, int | None]


class Evidence(BaseModel):
    start: date
    end: date
    category: str | None = None


class Reply(BaseModel):
    evidence: Evidence | None = None
    topic: Topic | None = None
    explanation: str | None = None
    follow_up: str | None = None
    answer: str
    source: str = "Calculated from posted records"


@router.get("/analytics/overview", response_model=Report)
def overview(
    period: Literal["week", "month", "quarter", "year", "custom"] = "month",
    start: date | None = None,
    end: date | None = None,
    s: Store = Depends(),
):
    try:
        return build(s, period, start, end)
    except ValueError:
        raise HTTPException(422, "Check the report dates")


@router.get("/intelligence/insights", response_model=list[Item])
def feed(s: Store = Depends()):
    return build(s)["insights"]


@router.get("/intelligence/saved", response_model=list[Item])
def saved(s: Store = Depends()):
    return [
        dict(r.payload, saved=True)
        for r in s.rows(insight_history, insight_history.c.status == "saved")
    ]


@router.post("/intelligence/insights/{key}/{action}")
def mark(
    key: str, action: Literal["save", "dismiss"], s: Store = Depends()
) -> dict[str, bool]:
    old = s.one(insight_history, key, True)
    item = next((i for i in build(s)["insights"] if i["id"] == key), None)
    if not item and not old:
        raise HTTPException(404, "Insight unavailable")
    state = "saved" if action == "save" else "dismissed"
    if old:
        s.update(insight_history, key, status=state)
    else:
        s.add(
            insight_history,
            id=key,
            payload=Item(**item).model_dump(mode="json"),
            status=state,
        )
    return s.save({"ok": True})


@router.post("/coach/query", response_model=Reply)
def query(body: Question, s: Store = Depends()):
    # Specific ledger questions do not need model inference or disclosure.
    question = body.question.casefold().strip()
    last = "last month" in question or "previous month" in question
    if re.search(r"\b(spent|spend|spending|income|expenses)\b", question) or (
        last and body.previous in ("income", "spending")
    ):
        today = now().astimezone(zone).date()
        first = today.replace(day=1)
        start, end = (
            (shift(first, -1, 1), first) if last else (first, today + timedelta(days=1))
        )
        rows = events(s, start, end)
        cats = group(rows)
        labels = [
            label
            for label in cats
            if len(label) >= 3
            and re.search(r"\b" + re.escape(label.casefold()) + r"\b", question)
        ]
        topic = (
            "income"
            if "income" in question
            or (
                last
                and body.previous == "income"
                and not re.search(r"spen[dt]|expenses", question)
            )
            else "spending"
        )
        simple = re.fullmatch(
            r"(how much (did i |have i )?|what (was|is) my |my )?(spend|spent|spending|income|expenses)( (this|last|previous) month)?[?]?",
            question,
        )
        follow = (
            last
            and body.previous in ("income", "spending")
            and re.fullmatch(r"(what about |and )?(last|previous) month[?]?", question)
        )
        category_question = re.fullmatch(
            r"(how much (did i |have i )?|my )?(spent|spend|spending|expenses) (on |for |in )?(.+?)(?: this month| last month| previous month)?[?]?",
            question,
        )
        if (
            not simple
            and category_question
            and len(labels) != 1
            and not any(
                k in question for k in ("forecast", "trend", "pattern", "why", "change")
            )
        ):
            return dict(
                answer="Choose a single recorded spending category for this period.",
                source="Calculated from posted records",
            )
        if (len(labels) == 1 and category_question) or simple or follow:
            if simple or follow:
                labels = []
            else:
                topic = "spending"
            name = labels[0] if labels else topic.capitalize()
            amount = (
                cats[labels[0]]
                if labels
                else summary(rows)["income" if topic == "income" else "expenses"]
            )
            return dict(
                answer=f"{name} · {money(amount)} from {start} through {end - timedelta(days=1)}."
                if rows
                else f"No records from {start} through {end - timedelta(days=1)}.",
                topic=topic,
                evidence=Evidence(
                    start=start,
                    end=end - timedelta(days=1),
                    category=labels[0] if labels else None,
                ),
                source="Posted income only. Transfers excluded."
                if topic == "income"
                else "Posted expenses less refunds. Transfers excluded.",
                follow_up="What about last month?" if not last and not labels else None,
            )
    today = now().astimezone(zone).date()
    data = build(s)
    data["days_left"] = (shift(today.replace(day=1), 1, 1) - today).days
    s.db.rollback()  # release read locks before local inference
    reply = respond(data, body.question, body.local_ai, body.previous)
    if body.groq and body.local_ai:
        tip = groq.explain("personal", reply.get("topic"), body.question)
        if tip:
            reply["explanation"] = (
                (reply.get("explanation") or "").split("\n\n")[0] + "\n\n" + tip
            )
            reply["source"] = groq.SOURCE
    return reply


@router.get("/analytics/backtest", response_model=Evaluation)
def backtest(s: Store = Depends()):
    first = now().astimezone(zone).date().replace(day=1)
    rows = events(s, shift(first, -36, 1), first)
    s.db.rollback()
    return evaluate(rows, first)


@router.post("/what-if/simulate", response_model=Result)
def scenario(body: Scenario, s: Store = Depends()):
    return simulate(build(s), body.kind, body.amount)
