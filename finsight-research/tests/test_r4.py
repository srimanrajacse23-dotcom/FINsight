"""Unit and integration checks on tiny, isolated R4 inputs."""

import numpy as np
import pytest
import yaml
from sklearn.metrics import matthews_corrcoef, fbeta_score, average_precision_score
from experiments.r4 import runner
from experiments.r4.data_loader import ROOT, OUTPUT, COLUMNS, parse, feature_key, META
from experiments.r4.models import (
    Transform,
    Statistical,
    Novelty,
    Tail,
    components,
    select,
)
from experiments.r4.selection import best, threshold
from experiments.r4.evaluation import metrics, breakdown, compare
from experiments.r4.reporting import verify_scores


@pytest.fixture
def config():
    cfg = runner.settings(ROOT / "config/r4.yaml")
    cfg["lof"].update(samples=64, neighbors=[4])
    cfg["svm"].update(samples=64, gamma=["scale"])
    cfg["forest"].update(n_estimators=8, max_samples=64)
    cfg["limits"]["batch"] = 15
    return cfg


def fixture():
    t = [
        "T-SYN-00000001-2025-01-1",
        "SYN-00000001",
        "personal",
        "2025-01-01",
        "100",
        "expense",
        "rent",
        "M-party",
        "digital",
        "true",
        "true",
        "training",
    ]
    k = feature_key(t[0])
    y = [t[0], "0", "none", "none", "none", "none", *t[1:3], "none", "none", k]
    f = [
        k,
        "100",
        "rent",
        "expense",
        "digital",
        "true",
        "2",
        "1",
        "0",
        *(["0"] * 6),
        "-1",
        *(["0"] * 5),
    ]
    return t, y, f


def test_schemas():
    rows = fixture()
    assert list(map(len, rows)) == list(map(len, OUTPUT.values()))
    part, v, m = parse(*rows)
    assert len(v) == len(COLUMNS) == 20 and part == "training" and m[3] == 0


@pytest.mark.parametrize(
    "stream,column,bad",
    [
        (0, 0, "wrong"),
        (1, 0, "bad"),
        (1, 1, "1"),
        (2, 0, "key"),
        (0, -1, "testing"),
        (2, 1, ""),
        (2, -1, "NaN"),
        (2, 6, "4"),
        (2, 10, "-2"),
    ],
)
def test_bad_join(stream, column, bad):
    rows = fixture()
    rows[stream][column] = bad
    with pytest.raises(ValueError):
        parse(*rows)


@pytest.mark.parametrize(
    "key",
    "transaction_id user_id feature_key merchant_id is_anomaly anomaly_type anomaly_severity injection_method related_transaction_id injection_seed group_id profile partition".split(),
)
def test_leaks(key):
    with pytest.raises(ValueError):
        select(["amount_paise", key])


def matrix(n=180):
    x = np.random.default_rng(5).integers(1, 20, (n, 20))
    x[:, 1:5] = 1
    return x


def test_preprocessing():
    x = matrix()
    a = Transform(COLUMNS, True).fit(x)
    m = a.scaler.mean_.copy()
    unknown = x.copy()
    unknown[0, :] = 1000000
    assert a.transform(unknown).shape == a.transform(x).shape
    np.testing.assert_array_equal(a.scaler.mean_, m)
    assert 1000000 not in a.encoder.categories_[0]
    np.testing.assert_array_equal(a.transform(unknown)[1:], a.transform(x)[1:])


@pytest.mark.parametrize("method", ["zscore", "iqr", "mad"])
def test_statistics(method):
    x = matrix()
    model = Statistical(method, 1.5).fit(x)
    val = x[:3].copy()
    val[:, 0] = [1, 10, 9999]
    s = model.score(val)
    assert s[2] > s[0] > s[1]
    if method == "iqr":
        q, r = np.percentile(x[:, 0], [25, 75])
        assert s[-1] == pytest.approx((9999 - r) / (r - q) - 1.5)


@pytest.mark.parametrize(
    "key,param", [("isolation", None), ("lof", 4), ("svm", "scale")]
)
def test_novelty(config, key, param):
    x = matrix()
    val = x[140:].copy()
    val[:, 0] += 1
    m = Novelty(key, config, param, x[:140])
    assert m.batch == 15
    if key == "lof":
        assert m.model.novelty
    actual = m.score(val)
    expected = -m.model.score_samples(m.pre.transform(val).astype(m.dtype))
    np.testing.assert_allclose(actual, expected, atol=1e-7)
    assert len(actual) == len(val)


def test_thresholds_with_ties():
    y = np.array([0, 1, 1, 0, 0, 1, 0])
    s = np.array([9, 8, 8, 4, 3, 2, 1])
    result = threshold(s, y)
    for b in (1, 2):
        out = result[f"f{b}"]
        assert out["value"] == pytest.approx(
            max(fbeta_score(y, s >= k, beta=b) for k in set(s))
        )
    assert best([result, result], "f2") is result


def test_metrics():
    y = np.array([1, 0, 1, 1, 0, 0, 0, 1], bool)
    s = np.array([9, 7, 8, 6, 1, 0, 2, 3])
    m = metrics(y, s, 6)
    assert [m[k] for k in ("tn", "fp", "fn", "tp")] == [3, 1, 1, 3]
    assert m["f1"] == m["precision"] == m["recall"] == m["balanced_accuracy"] == 0.75
    assert m["mcc"] == pytest.approx(matthews_corrcoef(y, s >= 6))
    assert m["average_precision"] == pytest.approx(average_precision_score(y, s))
    assert m["roc_auc"] > metrics(y, -s, -6)["roc_auc"]
    assert metrics(y, s, 99)["precision"] == 0


def test_profiles_groups_and_intervals():
    y = np.zeros(16, dtype=META)
    y["profile"] = np.repeat(np.arange(4), 4)
    y["user"] = np.repeat(np.arange(8), 2)
    y["kind"] = [1, 1, 0, 0] * 4
    y["group"] = np.repeat([b"a", b"b", b"c", b"d"], 4)
    s = np.array([1, 0, 0, 0] * 4)
    p, t, g = breakdown(y, s, 0.5)
    assert len(p) == 4 and all(row["recall"] == 0.5 for row in p)
    assert t[0]["group_recall"] == 1 and all(r["fraction"] == 0.5 for r in g)
    observed = {k: metrics(y["kind"] > 0, s, 0.5) for k in ("a", "b")}
    args = (
        y,
        dict(a=s.astype(bool), b=s.astype(bool)),
        observed,
        dict(replicates=100, seed=12, confidence=0.95),
        3,
    )
    a = compare(*args)
    assert a == compare(*args) and a["comparisons"][0]["paired_interval"] == [0, 0]


def test_hybrid():
    x = matrix(4)
    a = components(x, np.arange(4), np.arange(4))
    t = Tail(np.sort(a, axis=0)).transform(a)
    assert np.isfinite(t).all() and np.all(np.diff(t[:, 0]) > 0)


@pytest.mark.parametrize(
    "key,value",
    [
        ("algorithms", ["fake"]),
        ("features", ["user_id"]),
        ("output", "exports"),
        ("objective", "accuracy"),
        ("rates", [20]),
    ],
)
def test_config(config, tmp_path, key, value):
    config[key] = value
    path = tmp_path / "bad.yaml"
    path.write_text(yaml.safe_dump(config))
    with pytest.raises(ValueError):
        runner.settings(path)


def test_frozen_and_label_isolation(monkeypatch, tmp_path, config):
    """Poison holdout values and every training outcome. Selection must not change."""
    config["algorithms"] = ["zscore", "lof", "svm", "isolation", "hybrid", "mad", "iqr"]
    train = matrix()
    y = np.zeros(len(train), dtype=META)
    y["kind"][::4] = 1
    current = tmp_path / "one"
    poison = False

    def load(name, part, truth=False):
        if part == "testing":
            assert (current / "frozen.json").exists()
            assert not truth
        if truth:
            if part == "training":
                assert (current / "hybrid.npy").exists()
                return np.zeros_like(y) if poison else y
            return y
        return train * 3 if poison and part == "testing" else train

    monkeypatch.setattr(runner, "load", load)
    runner.fit_scenario("tiny", config, current)
    first = current
    current = tmp_path / "two"
    runner.fit_scenario("tiny", config, current)
    verify_scores(first, current, config["algorithms"])
    poison = True
    current = tmp_path / "three"
    runner.fit_scenario("tiny", config, current)
    assert (first / "frozen.json").read_bytes() == (
        current / "frozen.json"
    ).read_bytes()
    with pytest.raises(ValueError, match="score replay"):
        verify_scores(first, current, ["mad"])


def test_report_round_trip(tmp_path, config, monkeypatch):
    from experiments.r4 import reporting, figures

    x = matrix()
    y = np.zeros(len(x), dtype=META)
    i = np.arange(len(x))
    y["user"] = i
    y["id"] = i.astype(str)
    y["profile"] = i % 4
    y["kind"][::3] = 1
    y["group"] = y["id"]
    config["algorithms"] = ["mad", "zscore"]

    def load(name, part, truth=False):
        return y if truth else x

    monkeypatch.setattr(runner, "load", load)
    monkeypatch.setattr(reporting, "load", load)
    monkeypatch.setattr(reporting, "STUDY", tmp_path)
    runner.fit_scenario("tiny", config, tmp_path / "tiny")
    runner.save(tmp_path / "tiny" / "manifest.json", {})
    runner.save(tmp_path / "versions.json", {})
    out = tmp_path / "result"
    reporting.report(tmp_path, "tiny", config, out, None)
    folder = out / "mad"
    assert np.array_equal(figures.verify(folder, y), np.load(tmp_path / "tiny/mad.npy"))
    (folder / "predictions.csv").write_text("broken")
    with pytest.raises(ValueError):
        figures.verify(folder, y)
