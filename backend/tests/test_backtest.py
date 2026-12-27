from datetime import date

from app.intelligence.analytics import Event
from app.intelligence.backtest import evaluate
from app.ledger import shift

FIRST = date(2026, 3, 1)


def history(n):
    return [
        Event(shift(FIRST, -i, d), "expense", amount)
        for i in range(n, 0, -1)
        for d, amount in [(3, 300), (21, 100 * i)]
    ]


def test_walk_forward():
    rows = history(18)
    result = evaluate(rows, FIRST)
    assert result.paired == 9
    assert {"Random forest bands", "Damped trend"}.issubset(result.folds[6].predictions)
    assert [m.mae for m in result.metrics[:2]] == [100, 200]
    assert result.metrics[0].rmse == result.metrics[0].bias == 100
    assert result.coverage == 0
    assert result.folds[6].training_months == 6
    assert result == evaluate(list(reversed(rows)), FIRST)
    changed = evaluate(rows + [Event(date(2026, 2, 16), "expense", 999999)], FIRST)
    assert result.folds[:-1] == changed.folds[:-1]
    assert result.folds[-1].predictions == changed.folds[-1].predictions
    assert result.folds[-1].actual != changed.folds[-1].actual
    assert result == evaluate(
        rows
        + [
            Event(FIRST, "expense", 1),
            Event(date(2026, 2, 1), "expense", 1, scheduled=True),
            Event(date(2026, 2, 1), "transfer", 1),
        ],
        FIRST,
    )


def test_gaps_and_refunds():
    assert not evaluate(history(3), FIRST).metrics
    assert not evaluate(history(5)[:4] + history(2), FIRST).metrics
    r = evaluate(history(4) + [Event(date(2026, 2, 24), "refund", 400)], FIRST)
    assert r.folds[0].actual == 0
    assert r.metrics[0].wape is None and len(r.metrics) == 2


def test_income_calibration():
    rows = [Event(shift(FIRST, -i, 21), "expense", 100) for i in range(1, 16)]
    for mode, pattern in [
        (0, "No income recorded"),
        (1, "Steady income"),
        (2, "Variable income"),
    ]:
        income = (
            [
                Event(
                    shift(FIRST, -i, 2), "income", 1000 if mode == 1 or i % 2 else 2000
                )
                for i in range(1, 16)
            ]
            if mode
            else []
        )
        result = evaluate(rows + income, FIRST)
        (group,) = result.calibration
        assert group.pattern == pattern and group.count == 6 and group.coverage == 10000
        assert group.width == group.below == group.above == 0
    gap = evaluate(rows[:2] + rows[3:], FIRST)
    assert gap.skipped == 5
    assert len(gap.folds) == 9


def test_trend_ranges():
    from app.intelligence.backtest import trend_bounds

    assert trend_bounds(100, [300, 200, 100]) == (400, 600)
    assert trend_bounds(100, [100, 200, 300]) == (100, 200)
    assert trend_bounds(100, [300, 100, 200]) == (200, 400)
    rows = history(18)
    rolling, trend = evaluate(rows, FIRST).ranges
    assert rolling.count == trend.count == 9
    assert rolling.coverage == 0 and trend.coverage == 10000
    assert rolling.miss == 100 and trend.miss == 0
    assert trend.width == rolling.width
    changed = evaluate(rows + [Event(date(2026, 2, 28), "expense", 9000)], FIRST)
    assert changed.ranges[1].miss > 0
    assert changed.folds[-1].trend_high == evaluate(rows, FIRST).folds[-1].trend_high
