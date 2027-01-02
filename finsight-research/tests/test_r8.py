import json
import pytest
from experiments.r8.coach import answers, advise, inr, fraction, simulate
from experiments.r8.local import prompt, validate, KEYS
from experiments.r8.runner import audit
from experiments.shared.data import cfg
import numpy as np

F = dict(
    income=10000,
    categories={"rent": 12000},
    saving=0,
    budget=9000,
    health=40,
    forecast={"net": 5, "income": 4000, "expense": 6000, "recurring": 2000},
    recurring=2000,
    alerts=[],
    month="2026-09",
    top="rent",
)


def test_inr():
    assert inr(-5) == "INR -0.05" and fraction(1, 8) == 1250 and fraction(0, 0) is None
    with pytest.raises(TypeError):
        inr(1.2)


def test_claims():
    a = answers(F)
    assert a["net"] == -2000 and a["estimated_net"] == -2000
    assert "-2000" not in prompt(F)
    good = {k: a[k] for k in KEYS}
    assert sum(validate(json.dumps(good), a).values()) == 4
    for bad in ["bad", "[]", json.dumps(dict(good, liability=10))]:
        assert sum(validate(bad, a).values()) == 0


def test_advice():
    r = advise(F, cfg(8))
    assert r[0]["topic"] == "pressure" and len({v["topic"] for v in r}) == len(r)
    assert not audit("buffer", answers(F), F)[0]


def test_what_if():
    a = np.array([[n] * 6 for n in (10000, 12000, -2000, 0, 2000, 0)])
    for r in simulate(F, a, cfg(8), cfg(7)):
        assert r["base"] + r["delta"] == r["projected"]
