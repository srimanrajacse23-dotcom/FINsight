import numpy as np
from experiments.r6.fusion import route, calibration, evidence, fuse, pairs, workload
from experiments.r5.context import Event
from experiments.r5.datasets import config
from experiments.shared.data import cfg


def test_pair():
    e = Event(1, 100, "x", "y", "cash", False, True)
    assert list(
        pairs([e, e._replace(day=1), e._replace(day=2)], [1] * 3, config()["duplicate"])
    ) == [(0, 1, 1.0)]
    assert not list(pairs([e, e], [1, 2], config()["duplicate"]))


def test_route():
    x = np.zeros((2, 20))
    x[0, [2, 4]] = 1
    p = np.array([0, 3])
    assert route(x, p, "context")[:, 2:5].tolist() == [
        [True, True, False],
        [False, False, True],
    ]
    s, a = fuse(np.ones((2, 7)) * 0.1, x, p)
    assert np.allclose(1 - s["context"], (1 - a).prod(1))
    assert np.all(s["all"] >= s["context"])


def test_capacity():
    assert workload(np.ones(1000), np.arange(1000) < 100, 10) == (10, 1.0)


def test_frozen():
    x = np.arange(70.0).reshape(10, 7)
    y = np.arange(10) > 6
    m = calibration(x, y, cfg(6))
    a = evidence(x, m)
    y[:] = False
    x[-1] = 0
    assert np.array_equal(a[:-1], evidence(x, m)[:-1])
