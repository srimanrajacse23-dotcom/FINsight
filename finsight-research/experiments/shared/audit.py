"""Secondary, deterministic checks of cross-stage links, rules and units."""

import json
from statistics import mean
from decimal import Decimal
from datetime import date
from collections import Counter
from .data import cfg, rows, write, dest, verify, interval, ROOT
from generator.validation import check
from experiments.r8.coach import advise


def audit():
    c = cfg(8)
    reports = []
    sensitivity = []
    for seed in cfg(6)["seeds"]:
        paths = [dest(n, seed) for n in (6, 7, 8)]
        for n in (6, 7, 8):
            verify(n, seed)
        six, seven, eight = paths
        alerts = Counter()
        for r in rows(six / "explanation_records.csv"):
            check(
                (float(r["score"]) >= float(r["threshold"])) == bool(int(r["alert"])),
                "decision",
            )
            if int(r["day"]) <= date(2026, 9, 30).toordinal() and r["alert"] == "1":
                alerts[r["user"]] += 1
        history = {
            (r["user"], r["month"]): float(r["score"])
            for r in rows(seven / "financial_health_scores.csv")
        }
        f = {r["user"]: json.loads(r["context"]) for r in rows(eight / "contexts.csv")}
        recommendations = list(rows(eight / "recommendation_records.csv"))
        for r in rows(eight / "coach_benchmark.csv"):
            if r["unit"] == "paise":
                check(
                    r["answer"].startswith("INR ")
                    and Decimal(r["answer"][4:].replace(",", "")) * 100
                    == int(r["reference"]),
                    "currency",
                )
            if r["unit"] == "bp" and r["reference"]:
                check(
                    r["answer"].endswith("%")
                    and Decimal(r["answer"][:-1]) * 100 == int(r["reference"]),
                    "percentage",
                )
        for r in rows(eight / "what_if_results.csv"):
            check(
                int(r["base"]) + int(r["delta"]) == int(r["projected"]),
                "scenario accounting",
            )
        for uid, x in f.items():
            check(
                x["health"] == history[uid, "20"] and len(x["alerts"]) == alerts[uid],
                "context link",
            )
            rec = [r for r in recommendations if r["user"] == uid]
            topics = {r["topic"] for r in rec}
            category = x["top"]
            gap = x["forecast"]["income"] - x["forecast"]["expense"]
            excess = sum(x["categories"].values()) - x["budget"]
            check(
                (gap < 0) == ("pressure" in topics)
                and (excess > 0) == ("budget" in topics),
                "trigger",
            )
            check(
                "buffer" not in topics
                or ("pressure" not in topics and "budget" not in topics),
                "conflict",
            )
            check(len(topics) == len(rec), "duplicate")
            for r in rec:
                if r["topic"] == "budget":
                    check(category in r["message"], "category")
                if r["topic"] == "review":
                    check(x["alerts"][0]["primary"] in r["message"], "signal")
            for ratio in (90, 100, 110):
                cap = x["budget"] * ratio // 100
                chosen = advise(dict(x, budget=cap), c)
                sensitivity.append(
                    dict(
                        seed=seed,
                        user=uid,
                        profile=x["profile"],
                        cap_percent=ratio,
                        first=chosen[0]["topic"],
                        count=len(chosen),
                    )
                )
            reports.append(
                dict(
                    seed=seed,
                    user=uid,
                    profile=x["profile"],
                    score=x["health"],
                    actions=len(rec),
                    flagged=bool(x["alerts"]),
                    budget=excess > 0,
                    pressure=gap < 0,
                    obligation="obligations" in topics,
                )
            )
    out = ROOT / c["output"]
    write(out / "action_sensitivity.csv", sensitivity)
    write(out / "integration.csv", reports)
    for p in cfg(6)["profiles"]:
        group = [r for r in reports if r["profile"] == p]
        scores = [r["score"] for r in group]
        print(
            p,
            mean(scores),
            interval(scores, cfg(6)),
            sum(r["flagged"] for r in group),
            sum(r["pressure"] for r in group),
        )
    print(Counter((r["cap_percent"], r["first"]) for r in sensitivity))


if __name__ == "__main__":
    audit()
