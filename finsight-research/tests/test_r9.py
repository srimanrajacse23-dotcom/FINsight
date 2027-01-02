import re
from pathlib import Path
import numpy as np
from experiments.r9.finance import parts, score, widths, policy
from experiments.r9.detection import rescue
from experiments.r9.language import assess
from experiments.r9.statistics import ci


def test_rescue_preserves_hits():
    s = np.array([0, 0.5, 0.4])
    assert (rescue(s, 0.5, np.array([1, 0, 0]), 1) >= 0).tolist() == [True, True, False]


def test_future_invariance():
    a = np.random.default_rng(42).integers(10000, 200000, (25, 24))
    p = np.repeat("personal", 25)
    before = widths(a, p, 17, 3, False)
    a[:, 17:] = 10**8
    after = widths(a, p, 17, 3, False)
    for k, v in before.items():
        np.testing.assert_array_equal(v, after[k])


def test_pressure():
    a = np.zeros((6, 6))
    a[0] = 100
    a[1] = 60
    a[3] = 10
    assert parts(a, True)[6] == 1
    assert np.isnan(parts(a, False)[6])
    base = score(parts(a, True), np.ones(7))
    a[1, -1] += 100
    assert score(parts(a, True), np.ones(7)) < base


def test_cues():
    b = dict(earn=100, out=90, save=10, projected=10)
    assert policy("integrated", dict(b, projected=-10), b, "personal") == ("future", 20)
    assert assess("September 2026 deficit -300", -300)["complete"]
    assert not assess("September 2026 deficit 300", -300)["numeric"]


def test_cluster():
    r = dict(seed=1, profile="personal", user=1, x=3)
    assert list(ci([r, r], "x")) == [3, 3]


def test_publication():
    root = Path(__file__).resolve().parents[1] / "paper"
    tex = (root / "finsight_ieee_manuscript.tex").read_text()
    keys = set(re.findall(r"@\w+\{(\w+),", (root / "references.bib").read_text()))
    assert keys == set(re.findall(r"\\cite\{(\w+)\}", tex))
    assert set(re.findall(r"\\label\{([^}]+)", tex)) == set(
        re.findall(r"\\ref\{([^}]+)", tex)
    )
    figures = re.findall(r"\\includegraphics\[.*?\]\{([^}]+)", tex)
    assert len(figures) == 3
    for f in figures:
        assert (root / f).read_bytes().startswith(b"%PDF")


def test_amount_fit_ignores_future():
    from experiments.r9.amount import scores

    x = np.arange(200).reshape(10, 20)
    part = np.array([0] * 6 + [1] * 2 + [2] * 2)
    user = np.arange(10) % 2
    s = scores(x, user, part)
    x[-1] = 10**6
    for k, v in scores(x, user, part).items():
        np.testing.assert_array_equal(s[k][:-1], v[:-1])
