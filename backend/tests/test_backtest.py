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
