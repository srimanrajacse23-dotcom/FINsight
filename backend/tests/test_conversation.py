import json

import httpx
import pytest
from test_high import person

from app.intelligence import groq, hybrid


@pytest.fixture
def cloud(monkeypatch):
    sent = []
    output = []

    async def send(self, request):
        sent.append(json.loads(request.content))
        return output.pop(0)

    monkeypatch.setattr(httpx.AsyncHTTPTransport, "handle_async_request", send)
    monkeypatch.setattr(groq, "budget", groq.Budget())
    monkeypatch.setattr(hybrid, "infer", lambda prompt, choices: choices[0])
    monkeypatch.setenv("FINSIGHT_COACH", "hybrid")
    monkeypatch.setenv("FINSIGHT_GROQ_FREE_ONLY", "1")
    monkeypatch.setenv("FINSIGHT_GROQ_FREE_KEY", "fixture")
    return sent, output


def reply(*tokens, done=True):
    lines = []
    for token in (*tokens, None):
        chunk = dict(
            delta=dict(content=token, reasoning="hidden"),
            finish_reason="stop" if token is None else None,
        )
        lines.append("data: " + json.dumps(dict(choices=[chunk])))
    if done:
        lines.append("data: [DONE]")
    return httpx.Response(200, text="\n\n".join(lines))


def ask(client, profile="personal", question="What is my forecast?", **kwargs):
    r = client.post(
        "coach/chat", json=dict(profile=profile, question=question, **kwargs)
    )
    assert r.status_code == 200
    assert r.headers["cache-control"] == "no-store"
    assert "hidden" not in r.text
    return [json.loads(line) for line in r.iter_lines()]


@pytest.mark.parametrize("profile", ["personal", "business", "merchant", "freelancer"])
def test_chat(profile, cloud):
    c, _ = person()
    sent, out = cloud
    assert ask(c, profile)[0]["kind"] == "fallback"
    assert not sent
    out.extend(
        [
            reply("Review your ", "next bill.", " Then check cash flow."),
            reply("Check expenses."),
        ]
    )
    events = ask(c, profile, consent=True)
    assert events[0]["kind"] == "start" and events[-1]["kind"] == "done"
    assert len(events) > 3
    answer = "".join(e["text"] for e in events[1:-1])
    assert answer == "Review your next bill. Then check cash flow."
    history = [dict(question="I want to save 98765 for a bike", reply=answer)]
    assert (
        ask(c, profile, "How about 900 per month?", history=history, consent=True)[-1][
            "kind"
        ]
        == "done"
    )
    payload = sent[-1]
    assert payload["stream"] and payload["model"] == groq.MODEL
    assert profile in payload["messages"][0]["content"]
    assert [i["role"] for i in payload["messages"]] == [
        "system",
        "user",
        "assistant",
        "user",
    ]
    assert (
        "bike" in str(payload)
        and "98765" not in str(payload)
        and "900" not in str(payload)
    )


def test_fail_closed(cloud):
    c, _ = person()
    sent, out = cloud
    for text in ("transfer cash", "My OTP is 112233", "Write to me@example.org"):
        assert ask(c, question=text, consent=True)[0]["kind"] == "fallback"
    assert not sent
    out.extend(
        [
            reply("Start with a plan.", done=False),
            reply("Look at your ", "balance of 500."),
            httpx.Response(429),
        ]
    )
    for _ in range(4):
        assert ask(c, consent=True)[-1]["kind"] == "fallback"
    assert len(sent) == 3


def test_chat_auth_and_bounds():
    from test_api import client

    body = dict(question="Hello", profile="personal", consent=True)
    assert client().post("coach/chat", json=body).status_code == 401
    c, _ = person()
    for bad in (
        dict(profile="admin"),
        dict(consent=1),
        dict(question=" "),
        dict(history=[{"question": "Hi", "reply": "Hi"}] * 7),
    ):
        assert c.post("coach/chat", json=body | bad).status_code == 422
