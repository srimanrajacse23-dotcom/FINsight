"""September benchmark. Reference ledger is aggregated independently of the Coach."""

from collections import defaultdict, Counter
from datetime import date
from decimal import Decimal, ROUND_HALF_UP
from time import perf_counter
import json
from experiments.r7.finance import ledger, window, health
from experiments.shared.data import (
    rows,
    verify,
    cfg,
    arm,
    dest,
    write,
    finish,
    interval,
)
from .coach import answers, unit, render, simulate, advise


def facts(seed, c):
    for n in (6, 7):
        verify(n, seed)
    month = c["as_of"]
    if month != 20 or not 1 <= c["budget_window"] <= month:
        raise ValueError("benchmark origin")
    users, profiles = ledger(seed, month + 1)
    alerts = defaultdict(list)
    for r in rows(dest(6, seed) / "explanation_records.csv"):
        if (
            r["alert"] == "1"
            and date.fromordinal(int(r["day"])).isoformat()[:7] == "2026-09"
        ):
            alerts[int(r["user"])].append(
                {
                    k: r[k]
                    for k in ("primary", "paise", "category", "threshold", "score")
                }
            )
    forecast = defaultdict(dict)
    bands = defaultdict(dict)
    for r in rows(dest(7, seed) / "forecast_predictions.csv"):
        if r["target"] == "21" and r["lead"] == "1" and r["model"] == "profile":
            forecast[int(r["user"])][r["field"]] = int(r["forecast"])
    for r in rows(dest(7, seed) / "prediction_intervals.csv"):
        if r["target"] == "21" and r["lead"] == "1" and r["model"] == "profile":
            bands[int(r["user"])][r["field"]] = [int(r["low"]), int(r["high"])]
    scores = {
        int(r["user"]): float(r["score"])
        for r in rows(dest(7, seed) / "financial_health_scores.csv")
        if r["month"] == "20"
    }
    for i, d in users.items():
        categories = {
            k[4:]: int(v[-1]) for k, v in d.items() if k.startswith("cat_") and v[-1]
        }
        w = c["budget_window"]
        f = dict(
            profile=profiles[i],
            month="2026-09",
            source="R3 ledger, R6.1 day-close, R7 profile lead 1",
            forecast_month="2026-10",
            income=int(d["income"][-1]),
            categories=categories,
            top=max(categories, key=categories.get),
            saving=int(d["saving"][-1]),
            recurring=int(d["recurring"][-1]),
            budget=int(sum(d["expense"][-1 - w : -1])) // w,
            forecast=forecast[i],
            bounds=bands[i],
            health=scores[i],
            alerts=sorted(alerts[i], key=lambda r: -float(r["score"])),
        )
        yield i, f, window(d, cfg(7))


def reference(seed, c):
    totals = defaultdict(Counter)
    categories = defaultdict(Counter)
    for r in rows(arm(seed) / "transactions.csv"):
        d = r["transaction_date"][:7]
        if not "2026-06" <= d <= "2026-09":
            continue
        i = int(r["user_id"][4:])
        x = int(r["amount_paise"])
        t = totals[i]
        if d < "2026-09":
            if r["transaction_type"] == "expense":
                t["past"] += x
        elif r["transaction_type"] == "income":
            t["income"] += x
        else:
            t["expense"] += x
            categories[i][r["category"]] += x
            if r["category"] == "savings":
                t["saving"] += x
            elif r["is_recurring"] == "true":
                t["recurring"] += x
    return totals, categories


def expected(t, cat, f, a):
    def bp(n, d):
        return (
            int((Decimal(n) * 10000 / d).to_integral_value(rounding=ROUND_HALF_UP))
            if d
            else None
        )

    budget = t["past"] // 3
    return dict(
        income=t["income"],
        expense=t["expense"],
        net=t["income"] - t["expense"],
        top_amount=max(cat.values()),
        remaining=budget - t["expense"],
        utilisation=bp(t["expense"], budget),
        saving=t["saving"],
        saving_rate=bp(t["saving"], t["income"]),
        recurring=t["recurring"],
        estimated_recurring=f["forecast"]["recurring"],
        estimated_expense=f["forecast"]["expense"],
        estimated_net=f["forecast"]["income"] - f["forecast"]["expense"],
        health=health(a, cfg(7))[0],
        alerts=len(f["alerts"]),
        reason=max(f["alerts"], key=lambda r: float(r["score"]))["primary"]
        if f["alerts"]
        else "none",
    )


def audit(topic, r, f):
    conditions = dict(
        pressure=r["estimated_net"] < 0,
        budget=r["remaining"] < 0,
        review=r["alerts"] > 0,
        obligations=r["estimated_recurring"] > 0,
        buffer=min(r["estimated_net"], r["net"]) > 0 and r["remaining"] >= 0,
        ledger=True,
    )
    amounts = dict(
        pressure=-r["estimated_net"],
        budget=-r["remaining"],
        review=int(f["alerts"][0]["paise"]) if f["alerts"] else 0,
        obligations=r["estimated_recurring"],
        buffer=min(r["estimated_net"], r["net"]),
        ledger=r["expense"],
    )
    return conditions[topic], amounts[topic]


def run(seed, c):
    start = perf_counter()
    d = dest(8, seed)
    d.mkdir(parents=True, exist_ok=False)
    totals, cats = reference(seed, c)
    qa = []
    advice = []
    sim = []
    contexts = []
    review = []
    for i, f, a in facts(seed, c):
        contexts.append(dict(user=i, context=json.dumps(f)))
        key = dict(user=i, profile=f["profile"])
        got = answers(f)
        ref = expected(totals[i], cats[i], f, a)
        for k, v in got.items():
            target = ref[k]
            err = (
                abs(v - target)
                if isinstance(v, (int, float)) and target is not None
                else None
            )
            period = f["forecast_month"] if k.startswith("estimated") else f["month"]
            qa.append(
                dict(
                    **key,
                    period=period,
                    question=k,
                    unit=unit(k),
                    answer=render(v, unit(k)),
                    reference=target,
                    absolute=err,
                    relative=err / abs(target) if err is not None and target else None,
                    correct=int(v == target),
                    temporal=int(
                        period
                        == ("2026-10" if k.startswith("estimated") else "2026-09")
                    ),
                    unsupported=int(v != target),
                )
            )
        proposals = advise(f, c)
        for j, r in enumerate(proposals):
            ok, amount = audit(r["topic"], ref, f)
            advice.append(
                dict(
                    **key,
                    rank=j + 1,
                    **r,
                    relevant=int(ok),
                    supported=int(ok and r["impact"] == amount),
                )
            )
        needed = ref["remaining"] < 0 or ref["estimated_net"] < 0
        review.append(
            dict(
                **key,
                pressure=int(needed),
                personal_hit=int(
                    needed and proposals[0]["topic"] in ("budget", "pressure")
                ),
                generic_hit=int(needed and ref["remaining"] < 0),
                unique=int(len({v["topic"] for v in proposals}) == len(proposals)),
                health=f["health"],
            )
        )
        sim.extend(dict(**key, **r) for r in simulate(f, a, c, cfg(7)))
    for k, v in [
        ("contexts", contexts),
        ("coach_benchmark", qa),
        ("numerical_accuracy", [r for r in qa if r["absolute"] is not None]),
        ("recommendation_records", advice),
        ("recommendation_evaluation", review),
        ("what_if_results", sim),
        ("prioritisation_results", [r for r in advice if r["rank"] == 1]),
        (
            "unsupported_claims",
            [{k: r[k] for k in ("user", "question", "unsupported")} for r in qa],
        ),
    ]:
        write(d / (k + ".csv"), v)
    finish(
        8,
        seed,
        seconds=perf_counter() - start,
        pressure_difference_95=interval(
            [r["personal_hit"] - r["generic_hit"] for r in review if r["pressure"]],
            cfg(6),
        ),
    )
    verify(8, seed)
    print(seed, len(qa))


if __name__ == "__main__":
    for s in cfg(6)["seeds"]:
        run(s, cfg(8))
