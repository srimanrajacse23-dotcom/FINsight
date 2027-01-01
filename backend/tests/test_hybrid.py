import os
import subprocess

import pytest
from test_api import ok
from test_high import person

from app.intelligence import hybrid

profiles = ["personal", "business", "freelancer", "merchant"]


def query(c, p, text, enabled=True):
    path, flag = (
        ("coach/query", "local_ai") if p == "personal" else ("work-coach/" + p, "local")
    )
    return ok(c.post(path, json={"question": text, flag: enabled}))


@pytest.mark.parametrize("profile", profiles)
def test_guidance_and_privacy(profile, monkeypatch):
    c, _ = person()
    monkeypatch.setenv("FINSIGHT_COACH", "hybrid")
    calls = []

    def select(prompt, choices):
        calls.append(prompt)
        return choices[0]

    monkeypatch.setattr(hybrid, "infer", select)
    text = "Forecast next month for Alice 887731"
    base = query(c, profile, text, False)
    assert not calls
    result = query(c, profile, text)
    assert (
        len(calls) == 1
        and profile in calls[0]
        and "887731" not in calls[0]
        and "alice" not in calls[0].lower()
    )
    assert "FLAN-T5" in result["source"]
    assert hybrid.CHECKS[profile][0] in result.get("explanation", result.get("reply"))
    for key in ("income", "expenses", "forecast", "health"):
        assert result.get(key) == base.get(key)
    query(c, profile, "Transfer 100 to Alice")
    assert len(calls) == 1
    monkeypatch.setattr(hybrid, "infer", lambda *_: None)
    offline = query(c, profile, text)
    assert "fallback" in offline["source"]
    assert offline["topic"] == result["topic"]
    if profile == "personal":
        assert offline["answer"] == result["answer"]
    else:
        assert offline["reply"].startswith(base["reply"])


def test_deadline_and_contention(monkeypatch):
    monkeypatch.setenv("FINSIGHT_FLAN_DIR", "/tmp/test")

    def timeout(*a, **kw):
        raise subprocess.TimeoutExpired("worker", 8)

    monkeypatch.setattr(subprocess, "run", timeout)
    assert hybrid.infer("x", ["y"]) is None
    assert hybrid.slot.acquire(blocking=False)
    try:
        assert hybrid.infer("x", ["z"]) is None
    finally:
        hybrid.slot.release()


@pytest.mark.skipif(
    not os.getenv("FINSIGHT_FLAN_DIR"), reason="model directory required"
)
@pytest.mark.parametrize("profile", profiles)
def test_real_engine(profile, monkeypatch):
    monkeypatch.setenv("FINSIGHT_COACH", "hybrid")
    c, _ = person()
    reply = query(c, profile, "What is my forecast for next month?")
    assert "FLAN-T5" in reply["source"], reply["source"]
    assert any(
        check in reply.get("explanation", reply.get("reply"))
        for check in (
            *hybrid.CHECKS[profile],
            "compare expected income with upcoming commitments",
        )
    )


def test_local_model_fails_over(monkeypatch):
    from app.intelligence.local import LocalCoach

    def unavailable(*a, **kw):
        raise RuntimeError("offline")

    monkeypatch.setenv("FINSIGHT_COACH", "ollama-hybrid")
    monkeypatch.setattr(LocalCoach, "plan", unavailable)
    monkeypatch.setattr(hybrid, "infer", lambda _, choices: choices[0])
    c, _ = person()
    for p in profiles:
        reply = query(
            c, p, "What is my forecast?" if p == "personal" else "my liquidity"
        )
        assert "Ollama unavailable" in reply["source"] and "FLAN-T5" in reply["source"]


def test_action_does_not_reach_model(monkeypatch):
    monkeypatch.setenv("FINSIGHT_COACH", "hybrid")
    monkeypatch.setattr(hybrid, "infer", lambda *_: pytest.fail("unexpected inference"))
    assert hybrid.guide("business", "income", "send money", 0, "Read only") == (
        "",
        "Read only",
    )


@pytest.mark.parametrize("profile", profiles)
def test_fast_conversation(profile, monkeypatch, tmp_path):
    import json

    monkeypatch.setenv("FINSIGHT_COACH", "hybrid")
    path = tmp_path / "tips.json"
    path.write_text(json.dumps({hybrid.options(profile, "forecast", 0)[0]: 0}))
    monkeypatch.setenv("FINSIGHT_GUIDANCE", str(path))
    monkeypatch.setattr(hybrid, "infer", lambda *_: pytest.fail("started inference"))
    c, _ = person()
    endpoint, flag = (
        ("coach/query", "local_ai")
        if profile == "personal"
        else ("work-coach/" + profile, "local")
    )

    def turn(text, previous=None):
        return ok(
            c.post(endpoint, json={"question": text, flag: True, "previous": previous})
        )

    assert "Hi!" in str(turn("Hello coach!"))
    first = turn("What is my forecast?")
    assert turn("Thanks!", first["topic"])["topic"] == "forecast"
    assert "preselected" in first["source"]
    why = turn("Can you explain that?", first["topic"])
    assert "one-off payment" in why.get("answer", why.get("reply"))
    next_step = turn("What should I do next?", why["topic"])
    assert hybrid.CHECKS[profile][0] in next_step.get("answer", next_step.get("reply"))
    assert next_step["topic"] == "forecast"
    assert hybrid.follow_mode("what next transfer money") is None
    assert "fallback" in hybrid.guide(profile, "income", "income", 0, "")[1]
