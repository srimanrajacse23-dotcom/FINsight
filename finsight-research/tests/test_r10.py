import json
import re
from datetime import date
import numpy as np
import pytest
from experiments.r10.audit import D, f1
from experiments.r10.data import C
from experiments.r10.detect import fold
from experiments.r10.finance import cases, pressure
from experiments.r10.coach import scenario, prompt
from experiments.r10.evaluate import check, wilson
from experiments.r10.stats import calc, summarize
from experiments.r10.claims import register, abstract
from experiments.r9.finance import parts, score
from experiments.r6.fusion import calibration, evidence
from experiments.r5.adaptive import cut
from experiments.shared.data import cfg, rows


def test_calendar_and_isolation():
    days = [date(2026, i, 1).toordinal() for i in range(1, 13)]
    mask = np.array(list(map(fold, days)))
    assert mask.tolist() == [0] * 4 + [1] * 2 + [2] * 2 + [3] * 4
    x = np.arange(12.0)[:, None]
    y = np.arange(12) % 2

    def learn():
        model = calibration(x[mask == 1], y[mask == 1], cfg(6))
        scores = evidence(x[mask == 2], model)[:, 0]
        return scores, cut(scores, y[mask == 2])

    before = learn()
    y[mask == 3] = 1
    x[mask == 3] = 1e6
    after = learn()
    np.testing.assert_array_equal(before[0], after[0])
    assert before[1] == after[1]


def test_hashes_and_dimensions():
    rs = list(rows(D / "hashes.csv"))
    assert len(rs) == 30 and len(C["seeds"]) == 10 and C["per_profile"] == 15
    digests = [v for r in rs for k, v in r.items() if "." in k]
    assert len(digests) == 240 and all(re.fullmatch("[a-f0-9]{64}", v) for v in digests)
    t = list(rows(D / "timing.csv"))
    assert sum(int(r["n"]) for r in t) == 2534938
    for r in t:
        assert int(r["n"]) == sum(
            int(r[k]) for k in ["train", "cal", "threshold", "test"]
        )
        assert abs(float(r["bp"]) - int(r["rate"])) <= C["tolerance_bp"]


def test_paired_estimates():
    a = list(rows(D / "metrics.csv"))
    for r in rows(D / "intervals.csv"):
        cell = [v for v in a if v["model"] == r["model"] and v["rate"] == r["rate"]]
        assert len(cell) == 10
        assert np.mean([f1([v]) for v in cell]) == pytest.approx(float(r["f1"]))
        assert float(r["pop_lo"]) <= float(r["f1"]) <= float(r["pop_hi"])
    np.testing.assert_allclose(
        calc(np.array([[1, 0, 0], [0, 0, 0], [2, 1, 1]])), [1, 0, 2 / 3]
    )


def test_health_missing_and_monotone():
    a = np.zeros((6, 6))
    with pytest.raises(ValueError):
        parts(a, False)
    a[0] = 100
    for expense in [0, 50, 100, 200]:
        a[1] = expense
        v = parts(a, False)
        assert np.isnan(v[-1])
        a[1, 0] += 30
        assert score(parts(a, False), np.ones(7)) <= score(v, np.ones(7))


def test_priority():
    assert any(len(x) > 1 for x in cases("merchant"))
    x = np.zeros((1, 6, 24))
    x[:, 0] = 100
    a = list(pressure(x, ["personal"]))
    assert any(r["action"] == "income" and r["priority"] for r in a)
    assert any(r["action"] == "cost" and r["priority"] for r in a)


def test_scenarios():
    assert (
        len({(scenario(i)["profile"], scenario(i)["topic"]) for i in range(308)}) == 44
    )
    r = scenario(0)
    assert r == scenario(0) and r["value"] == r["a"] + r["b"]
    assert "Verified" not in prompt(r, "A")
    good = dict(r, reply=f"{r['month']} {r['value']} INR positive income", task="B")
    assert check(good)["complete"]
    for bad in ["USD", "INR 400", "INR negative"]:
        assert not check(dict(good, reply=good["reply"].replace("INR", bad)))[
            "complete"
        ]
    assert wilson(0, 308)[1] < 0.013


def test_language_regrade():
    for r in rows(D / "language.csv"):
        raw = [
            x
            for x in rows(D / (r["model"][-2:] + "_responses.csv"))
            if x["task"] == r["task"]
        ]
        graded = [
            check(
                dict(
                    scenario(int(v["id"])),
                    task=v["task"],
                    reply=json.loads(v["response"]),
                )
            )
            for v in raw
        ]
        for k in ["exact", "unit_ok", "complete", "period", "sign"]:
            assert np.mean([v[k] for v in graded]) == pytest.approx(float(r[k]))


def test_publication(monkeypatch, tmp_path):
    from experiments.r10 import report

    abstract()
    text = (D.parent / "finsight_ieee_manuscript.tex").read_text()
    assert all(r["claim"] in text for r in register())
    assert list(rows(D.parent / "claim_verification.csv")) == list(register())
    assert set(
        re.findall(r"@\w+\{(\w+),", (D.parent / "references.bib").read_text())
    ) == {
        key
        for group in re.findall(r"\\cite\{([^}]+)", text)
        for key in group.split(",")
    }
    assert set(re.findall(r"\\label\{([^}]+)", text)) == set(
        re.findall(r"\\ref\{([^}]+)", text)
    )
    assert next(summarize([dict(a=2), dict(a=4)], [], "a"))["a"] == 3
    (tmp_path / "figures").mkdir()
    (tmp_path / "tables").mkdir()
    for k in ["power.csv", "intervals.csv"]:
        (tmp_path / "tables" / k).write_bytes((D / k).read_bytes())
    monkeypatch.setattr(report, "D", tmp_path / "tables")
    report.art()
    for path in re.findall(r"\\includegraphics\[.*?\]\{([^}]+)", text):
        assert (tmp_path / path).read_bytes().startswith(b"%PDF")
