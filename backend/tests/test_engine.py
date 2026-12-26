from collections import Counter
from datetime import date, datetime

from app.intelligence.analytics import Event, delta, report, window
from app.intelligence.coach import explanation
from app.intelligence.detection import insights, unusual
from app.intelligence.forecast import forecast, health


def test_boundaries():
    d = date(2024, 2, 29)
    assert window(d, "month") == (date(2024, 2, 1), date(2024, 3, 1), date(2024, 1, 1))
    assert window(d, "custom", d, d)[2] == date(2024, 2, 28)
    assert delta(1, 0)["basis_points"] is None
    assert window(date(2026, 1, 1), "quarter")[2] == date(2025, 10, 1)
    assert window(date(2026, 1, 1), "year")[2] == date(2025, 1, 1)
    assert window(date(2026, 1, 1), "week")[0].weekday() == 0


def test_sparse_and_irregular():
    d = date(2026, 4, 10)
    assert not forecast(d, [], [[], [], []], 0, Counter())["estimates"]
    months = [
        [
            Event(date(2026, m, 15), "expense", m * 100),
            Event(date(2026, m, 22), "expense", 500, scheduled=True),
        ]
        for m in (3, 2, 1)
    ]
    months[0].append(Event(date(2026, 3, 20), "income", 100000))
    f = forecast(d, [], months, 1000, Counter({"Other": 50}))
    assert f["estimates"]["Remaining spending"] == dict(low=150, value=250, high=350)
    assert f["estimates"]["Month-end balance"]["value"] == 750
    assert (
        forecast(date(2026, 4, 30), [], months, 1000, Counter())["estimates"][
            "Remaining spending"
        ]["value"]
        == 0
    )
    assert (
        health(dict(income=0, expenses=0, count=0), [], None, 0, 0, 0)["score"] is None
    )


def test_large_and_patterns():
    d = date(2026, 4, 10)
    rows = [Event(d, "expense", 10, "", "Market")] * 10000 + [
        Event(d, "expense", 100000, "", "Market")
    ]
    r = report(rows, *window(d, "month"), {})
    assert r["categories"][0]["value"] == 200000
    assert r["summary"]["savings_rate"] is None
    months = [
        [Event(date(2026, m, 10), "expense", 10, "", "Market")] * 8 for m in (3, 2, 1)
    ]
    assert unusual(1000, [10] * 6) and not unusual(1000, [10] * 4)
    feed = insights(
        datetime(2026, 4, 10),
        rows,
        months,
        r,
        {},
        None,
        forecast(d, rows, months, 0, Counter()),
        0,
        [],
        0,
    )
    assert {"pattern", "anomaly"} <= set(i["kind"] for i in feed)
    assert len({i["id"] for i in feed}) == len(feed)


def test_provider_is_fail_closed():
    class Fake:
        calls = 0

        def select(self, *args):
            self.calls += 1
            return "invented answer"

    model = Fake()
    assert explanation(model, False, ("budget",)) is None and not model.calls
    assert explanation(model, True, ("budget",)) is None


def test_allocation_overrun_and_affordability():
    from app.intelligence.coach import simulate

    stats = dict(income=5000000, expenses=2425000, count=6, net=2575000)
    history = [stats] * 3
    assert health(stats, history, 2700000, 19315000, 100000, 0, 200000)["score"] == 98
    assert health(stats, history, 2700000, 19315000, 100000, 0)["score"] == 100
    data = dict(
        balance=19315000,
        reserved=100000,
        earmarked=0,
        available=175000,
        remaining=275000,
        limit=2700000,
        forecast={
            "estimates": {
                "Month-end balance": {"low": 18985000, "value": 18995000},
                "Monthly expenses": {"high": 2755000},
            }
        },
    )
    assert (
        simulate(data, "purchase", 1000000)["values"]["Safe to spend after"] == -825000
    )
    assert simulate(data, "purchase", 100)["verdict"] == "Affordable with caution"
    assert (
        simulate(data, "savings", 100)["values"]["Projected month-end balance"]
        == 18995000
    )


def test_affordable_goal_and_recurring_pattern():
    from types import SimpleNamespace

    now = datetime(2026, 4, 12)
    d = now.date()
    current = [Event(d, "expense", 2500, "Other", "Cafe")]
    months = [
        [Event(date(2026, m, 12), "expense", 2500, "Other", "Cafe")] for m in (3, 2, 1)
    ]
    projection = forecast(d, current, months, 50000, Counter())
    goal = SimpleNamespace(
        saved=9900, target=10000, name="Book", deadline=datetime(2026, 5, 12)
    )
    r = report(current, *window(d, "month"), {})
    findings = insights(
        now, current, months, r, {}, None, projection, 50000, [goal], 2000
    )
    assert any("subscription" in i["title"] for i in findings)
    assert any("₹1.00" in i["description"] and "Book" in i["action"] for i in findings)
    assert not any(
        "Savings opportunity" in i["title"]
        for i in insights(now, current, months, r, {}, None, projection, 0, [goal], 0)
    )
