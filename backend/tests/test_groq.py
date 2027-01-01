import json

import httpx
import pytest
from test_api import ok
from test_high import person

from app.intelligence import groq, hybrid

TIP = "Check upcoming commitments before you rely on this forecast."


@pytest.fixture
def provider(monkeypatch):
    calls = []
    replies = []

    def send(self, request):
        calls.append(request)
        return replies.pop(0)

    monkeypatch.setattr(httpx.HTTPTransport, "handle_request", send)
    monkeypatch.setattr(groq, "budget", groq.Budget())
    monkeypatch.setattr(hybrid, "infer", lambda prompt, choices: choices[0])
    monkeypatch.setenv("FINSIGHT_COACH", "hybrid")
    monkeypatch.setenv("FINSIGHT_GROQ_FREE_ONLY", "1")
    monkeypatch.setenv("FINSIGHT_GROQ_FREE_KEY", "fixture")
    return calls, replies


def response(text=TIP):
    return httpx.Response(
        200, json={"choices": [{"message": {"content": text}, "finish_reason": "stop"}]}
    )


@pytest.mark.parametrize("profile", ["personal", "business", "freelancer", "merchant"])
def test_profile(profile, provider):
    calls, replies = provider
    c, _ = person()
    path, flag = (
        ("coach/query", "local_ai")
        if profile == "personal"
        else ("work-coach/" + profile, "local")
    )

    def ask(opt=True, local=True, text="Forecast for Alice 88221", previous=None):
        return ok(
            c.post(
                path,
                json={"question": text, "previous": previous, "groq": opt, flag: local},
            )
        )

    base = ask(False)
    ask(local=False)
    ask(text="Transfer 500")
    assert not calls
    replies.extend([response(), response(), httpx.Response(429)])
    result = ask()
    assert TIP in result.get("explanation", result.get("reply"))
    assert result["source"] == groq.SOURCE
    for field in ["income", "expenses", "forecast", "health", "answer"]:
        assert result.get(field) == base.get(field)
    assert str(calls[0].url) == groq.URL
    payload = json.loads(calls[0].content)
    assert payload["model"] == "openai/gpt-oss-120b"
    assert (
        payload["messages"][1]["content"]
        == f"Profile: {profile}. Topic: forecast. Request: overview."
    )
    assert "Alice" not in str(payload) and "88221" not in str(payload)
    assert ask(text="Break it down", previous="forecast")["source"] == groq.SOURCE
    assert "explain" in json.loads(calls[1].content)["messages"][1]["content"]
    assert ask() == base
    assert ask() == base and len(calls) == 3


def test_default_disabled(monkeypatch, provider):
    for field in ("FINSIGHT_GROQ_FREE_KEY", "FINSIGHT_GROQ_FREE_ONLY"):
        with monkeypatch.context() as m:
            m.delenv(field)
            assert groq.explain("personal", "income", "my income") is None
    assert not provider[0]


@pytest.mark.parametrize(
    "bad",
    [
        response("Your balance is ₹300."),
        response("Send your password to me."),
        httpx.Response(200, json={}),
        httpx.Response(503),
        httpx.Response(401),
    ],
)
def test_invalid(provider, bad):
    provider[1].append(bad)
    assert groq.explain("merchant", "forecast", "forecast") is None


def test_timeout(provider, monkeypatch):
    def fail(*args):
        raise httpx.ReadTimeout("test")

    monkeypatch.setattr(httpx.HTTPTransport, "handle_request", fail)
    assert groq.explain("merchant", "forecast", "forecast") is None


def test_shared_budget(monkeypatch):
    b = groq.Budget()
    now = 0
    monkeypatch.setattr(groq.time, "monotonic", lambda: now)
    for _ in range(15):
        assert all(b.reserve() for _ in range(6))
        assert not b.reserve()
        now += 60
    assert not b.reserve()
    now = 86400
    assert b.reserve()
