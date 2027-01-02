"""Integration and leakage controls with tiny synthetic contracts."""

import json
import numpy as np
import pytest
import yaml
from experiments.shared import data
from experiments.r8 import runner, local
from experiments.r6.fusion import route, fuse
from experiments.r7.finance import ledger
from experiments.r8.coach import answers


def test_versions(tmp_path, monkeypatch):
    monkeypatch.setattr(data, "ROOT", tmp_path)
    (tmp_path / "config").mkdir()
    (tmp_path / "config/r6.yaml").write_text(
        yaml.safe_dump(dict(output="exports/r5_results"))
    )
    with pytest.raises(ValueError):
        data.cfg(6)


def test_intervals():
    c = data.cfg(6)
    assert data.interval([1, 2, 3], c) == data.interval([1, 2, 3], c)
    assert data.interval([10] * 20, c) == [10.0, 10.0]


def test_past_only(tmp_path, monkeypatch):
    import experiments.r7.finance as finance

    monkeypatch.setattr(finance, "arm", lambda seed: tmp_path)
    f = tmp_path / "transactions.csv"
    f.write_text(
        "transaction_date,user_id,profile,amount_paise,transaction_type,category,is_recurring\n2026-09-15,SYN-00000001,personal,100,income,salary,true\n2026-10-01,SYN-00000001,personal,999,expense,rent,true\n"
    )
    d, _ = ledger(1, 21)
    assert d[1]["net"][-1] == 100 and "cat_rent" not in d[1]


def test_no_label_prompt():
    ctx = dict(month="2026-09", income=55, categories={"rent": 3}, saving=0, budget=1)
    assert local.prompt(ctx) == local.prompt(
        dict(ctx, reference="bad", kind=4, transaction_id=25)
    )


def test_explain():
    rng = np.random.default_rng(12)
    ev = rng.random((20, 7))
    x = np.zeros((20, 20))
    p = np.arange(20) % 4
    scores, active = fuse(ev, x, p)
    assert (active == ev * route(x, p, "context")).all()
    assert np.allclose(scores["context"], 1 - (1 - active).prod(1))
    ev[-1] = 0
    assert np.array_equal(scores["context"][:-1], fuse(ev, x, p)[0]["context"][:-1])


def test_ollama_offline(tmp_path, monkeypatch):
    monkeypatch.setattr(local, "ROOT", tmp_path)
    (tmp_path / data.cfg(8)["output"]).mkdir(parents=True)

    def offline(*args):
        raise OSError("offline")

    monkeypatch.setattr(local, "request", offline)
    local.run()
    status = json.loads(
        (tmp_path / data.cfg(8)["output"] / "local/status.json").read_text()
    )
    assert not status["available"] and status["completed"] == 0


def test_checked_context():
    f = dict(
        income=0,
        categories={"loan": 10},
        budget=0,
        saving=0,
        recurring=10,
        forecast={"income": 20, "expense": 30, "recurring": 5},
        health=25,
        alerts=[],
    )
    assert answers(f)["saving_rate"] is None and answers(f)["estimated_net"] == -10
    assert runner.audit("pressure", answers(f), f) == (True, 10)
