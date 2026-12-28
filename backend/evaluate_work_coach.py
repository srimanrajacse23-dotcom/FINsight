"""Local classification smoke benchmark. Synthetic questions only, no account required."""

from time import monotonic

import httpx

from app.work_coach import Question, WorkRouter, route

cases = [
    ("How much did I earn?", "income"),
    ("What did I spend this month?", "spending"),
    ("Estimate next month's cash flow", "forecast"),
    ("How healthy are my finances?", "health"),
    ("Compare this month with last month", "comparison"),
    ("What is my balance?", "balance"),
    ("How much money came in?", "income"),
    ("What was my expenditure?", "spending"),
    ("Are my finances in good shape?", "health"),
    ("What is the outlook for my shop?", "forecast"),
    ("Tell me a joke", "unknown"),
    ("Transfer money to a friend", "unknown"),
]
if __name__ == "__main__":
    started = monotonic()
    raw = combined = 0
    for text, expected in cases:
        try:
            topic = WorkRouter().plan(text.lower(), None, []).topic
        except (httpx.HTTPError, ValueError, KeyError, TypeError, RuntimeError):
            topic = "unavailable"
        routed, _ = route(Question(question=text, local=True))
        raw += topic == expected
        combined += routed == expected
        print(expected, topic, routed)
    print(
        f"Model {raw}/{len(cases)} · combined {combined}/{len(cases)} · {monotonic() - started:.1f}s"
    )
