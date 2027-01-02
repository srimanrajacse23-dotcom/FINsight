import numpy as np
import pytest
from experiments.shared.data import cfg
from experiments.r7.forecast import forecast, metrics
from experiments.r7.finance import scenarios, health

C = cfg(7)


def test_history():
    a = np.tile(np.arange(24), (3, 1))
    p = np.arange(3)
    x = forecast(a[:, :15], p, 6, C)
    assert x["naive"][0] == 14 and x["seasonal"][0] == 8
    a[:, 15:] = 5000
    for k, v in forecast(a[:, :15], p, 6, C).items():
        assert np.array_equal(v, x[k])
    with pytest.raises(ValueError):
        forecast(a[:, :4], p, 1, C)


def test_metrics():
    y = np.array([0, 100])
    r = metrics(y, y + 5, y + 10, np.array([4, 5]), C)
    assert (
        r["mae"] == 5
        and r["skill"] == 0.5
        and r["mape"] is None
        and r["coverage"] == 0.5
    )


def test_health():
    a = np.array([[i] * 6 for i in [1000, 800, 200, 60, 100, 40]])
    s = health(a, C)[0]
    assert s == health(a * 10, C)[0]
    for k, sign, b in scenarios(a, C):
        assert np.all(b[2] == b[0] - b[1])
        if k in ("raise", "emergency", "debt"):
            assert (health(b, C)[0] - s) * sign > 0
    with pytest.raises(ValueError):
        health(a * 0, C)


def test_user_month_count():
    y = np.ones((25, 4))
    assert metrics(y, y, y, y, C)["n"] == 100
