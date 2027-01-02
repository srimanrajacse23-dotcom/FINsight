"""R5 tests use in-memory counterexamples or isolated temporary files."""

from collections import Counter
import json
import yaml
import numpy as np
import pytest
from generator.engine import allocate
from experiments.r4.data_loader import META, TYPES
from experiments.r4.evaluation import compare
from experiments.r5.datasets import config, settings
from experiments.r5.context import Event, match, cycle, history, robust
from experiments.r5.adaptive import (
    budget,
    calibrate,
    limits,
    combine,
    MODELS,
    FULL,
    mix,
)
from experiments.r5.runner import train, predict, summarize, matrix

C = config()


def event(day=1, amount=100, rec=False):
    return Event(day, amount, "food", "party", "cash", rec, True)


def features(rows):
    return list(
        history(rows, 0, {(-1, None): (3, 1), (0, "food"): (4, 1)}, C, 1, Counter())
    )


def test_independent():
    a, b = [settings(C, s)[0] for s in C["seeds"][:2]]
    assert allocate(a) == allocate(settings(C, C["seeds"][0])[0])
    assert allocate(a) != allocate(b)
    assert a.behaviour == b.behaviour


@pytest.mark.parametrize(
    "key,value",
    [
        ("seeds", [1, 1]),
        ("per_profile", 0),
        ("rates", [55]),
        ("methods", ["future"]),
        ("budgets", [1000]),
        ("datasets", "exports"),
        ("results", "exports/r4_results"),
        ("weights", [2]),
        ("threads", 0),
    ],
)
def test_safety(tmp_path, key, value):
    f = tmp_path / "study.yaml"
    f.write_text(yaml.safe_dump({**C, key: value}))
    with pytest.raises(ValueError):
        config(f)


def test_no_same_day_in_baseline():
    rows = [event(i) for i in range(1, 6)]
    z = features(rows + [event(5), event(6, 10000)])
    assert z[4][1] == z[5][1] == "profile"
    assert z[-1][1] == "user" and z[-1][0][0] > 10
    assert features([event()._replace(category="novel")])[0][1] == "global"
    assert robust([1, 1, 1, 1, 10000], 0.1) == (1, 0.1)


def test_future_and_order():
    rows = [event(i) for i in range(1, 15)]
    assert features(rows) == features(rows + [event(15, 100000)])[:-1]
    with pytest.raises(ValueError):
        features(rows[::-1])
    a, b = event(16, 200), event(16, 55)
    assert features(rows + [a, b])[-1] == features(rows + [b, a])[-2]


def test_day_burst():
    rows = [event(i) for i in range(1, 40)]
    z = features(rows + [event(40, 500) for _ in range(9)])
    assert z[-1][0][2] >= 8 and z[-1][0][3] > 0


def test_matching():
    a, b = event(), event()
    d = C["duplicate"]
    assert match(a, [a, b], d) == match(b, [b, a], d) == 1
    assert match(a, [a, event(2)], d) == 0
    assert match(a, [a, event(1, 101)], d) == 0
    assert match(a, [a, b._replace(party="other")], d) < 1
    assert match(event(rec=True), [event(rec=True)], d) < 1
    assert match(a, [a], d) == 0


def test_recurring():
    hist = [event(i, 100, True) for i in [1, 31, 61, 91]]

    def result(day, amount=100):
        return cycle(event(day, amount, True), hist, C["temporal"], 0.08)

    assert result(121) == (0.0, 0, 0)
    assert result(151)[1] == 1 and result(100)[2] == 1 and result(121, 900)[0] > 10
    assert cycle(event(5, rec=True), hist[:2], C["temporal"], 0.08)[0] == 0


def test_ablation():
    for i in FULL[:-1]:
        assert any(v == [j for j in FULL if j != i] for v in MODELS.values())
    w = mix(np.zeros(10), np.zeros(10), 0.5, [0, 3])
    assert w.sum() == 1 and w[1] == 0
    assert np.array_equal(
        combine(np.array([[1, np.nan]]), [0], {0: [0.4, 0.6]}), [[0.4, 0]]
    )


@pytest.mark.parametrize("b", C["budgets"])
def test_budget(b):
    for v in [np.arange(1000.0), np.ones(1000)]:
        assert (v >= budget(v, b)).sum() <= b


def test_profile():
    p = np.repeat([0, 1], 8)
    y = np.tile([False] * 4 + [True] * 4, 2)
    u = np.arange(16)
    cuts = calibrate(np.arange(16.0), y, p, u, C)
    assert cuts["profile"] == {0: 4, 1: 12}
    assert np.array_equal(
        limits(cuts, p, u, "profile"), limits(cuts, p, u, "hierarchical")
    )


def test_labels_and_frozen_predictions():
    rng = np.random.default_rng(123)
    v = rng.random((200, 10))
    p = np.arange(200) % 4
    kind = np.zeros(200, dtype=int)
    kind[::5] = TYPES.index("duplicate")
    frozen = train(v[:, 0], v, p, p, kind, C)
    snapshot = json.dumps(frozen[1])
    a, contrib = predict(v[:, 0], v, p, p, frozen, C)
    kind[:] = 0
    v[-1] = 1000
    b, _ = predict(v[:, 0], v, p, p, frozen, C)
    assert json.dumps(frozen[1]) == snapshot
    assert np.allclose(contrib.sum(1), a["complete"][2])
    for name in a:
        assert np.array_equal(a[name][2][:-1], b[name][2][:-1])
        assert np.array_equal(a[name][3], b[name][3])
    transfer, _ = predict(v[:, 0], v, p, p + 500, frozen, C, True)
    assert set(transfer) == {"r4", "complete"}
    assert np.array_equal(transfer["complete"][3], b["complete"][3])


def test_group_and_paired():
    y = np.zeros(80, dtype=META)
    y["profile"] = np.arange(80) % 4
    y["user"] = np.arange(80) % 20
    y["kind"][::3] = 1
    y["group"] = np.arange(80).astype(str)
    a = np.arange(80)
    m, *_ = summarize(y, a, np.full(80, 20))
    assert m["group_hits"] == m["tp"] and m["fp"] + m["tp"] == 60

    def boot():
        return compare(
            y,
            {"a": a >= 20, "b": a >= 20},
            {"a": m, "b": m},
            dict(seed=4, replicates=200, confidence=0.95),
            3,
        )

    assert boot() == boot()
    assert boot()["comparisons"][0]["paired_interval"] == [0.0, 0.0]


def test_alignment(tmp_path):
    with pytest.raises(ValueError):
        matrix(tmp_path / "bad.csv", ["id"], ["score"], [])


def test_overdue_does_not_need_later_event():
    from experiments.r5.diagnostics import notices

    days = [1, 31, 61, 91]
    assert list(notices(days, C["temporal"], 91, 155)) == [126]
    assert list(notices(days + [145], C["temporal"], 91, 155)) == [126]
    assert list(notices(days + [121], C["temporal"], 91, 155)) == []


def test_protected_snapshot(monkeypatch, tmp_path):
    from experiments.r5 import datasets
    from experiments.r4 import data_loader

    monkeypatch.setattr(datasets, "ROOT", tmp_path)
    monkeypatch.setattr(data_loader, "inputs", lambda: {"R2": "a", "R3": "b"})
    p = tmp_path / "exports/r4_results/x.csv"
    p.parent.mkdir(parents=True)
    p.write_text("abc")
    original = datasets.protected()
    assert original["R3"] == "b"
    p.write_text("xyz")
    assert original != datasets.protected()


def test_threshold_cut_and_model_do_not_use_truth_columns():
    from experiments.r5.context import Event
    from experiments.r5.study import Fit
    from inspect import signature

    blocked = {
        "label",
        "kind",
        "transaction_id",
        "group_id",
        "injection_seed",
        "is_anomaly",
        "related_transaction_id",
    }
    assert not blocked.intersection(Event._fields)
    assert not blocked.intersection(signature(Fit.signals).parameters)
    assert not blocked.intersection(signature(predict).parameters)
