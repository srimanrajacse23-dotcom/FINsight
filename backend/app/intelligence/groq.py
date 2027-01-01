"""Optional, read-only explanations. Only server-defined labels leave FINsight."""

import os
import re
import time
from collections import deque
from threading import Lock

import httpx

from . import hybrid

MODEL = "openai/gpt-oss-120b"
URL = "https://api.groq.com/openai/v1/chat/completions"
SOURCE = "Groq GPT-OSS 120B · FINsight calculations"
SYSTEM = (
    "Give a friendly, practical explanation for this financial topic in plain English. "
    "Use one or two short sentences under fifty words. For next steps, suggest a check "
    "the reader can make. For explanations, explain why it matters. Do not claim to "
    "know their records, give numbers, make predictions, recommend products or trades, "
    "request personal information, or claim to perform actions. Plain text only."
)


class Budget:
    """Single Render process. Provider Free plan is the billing boundary."""

    def __init__(self):
        self.lock = Lock()
        self.calls = deque()
        self.retry_at = 0

    def reserve(self):
        with self.lock:
            now = time.monotonic()
            while self.calls and self.calls[0] <= now - 86400:
                self.calls.popleft()
            if (
                now < self.retry_at
                or len(self.calls) >= 90
                or (len(self.calls) >= 6 and self.calls[-6] > now - 60)
            ):
                return False
            self.calls.append(now)
            return True

    def pause(self):
        with self.lock:
            self.retry_at = time.monotonic() + 60


budget = Budget()


def explain(profile, topic, question):
    key = os.getenv("FINSIGHT_GROQ_FREE_KEY", "").strip()
    if (
        not hybrid.enabled()
        or os.getenv("FINSIGHT_GROQ_FREE_ONLY") != "1"
        or not key
        or profile not in hybrid.CHECKS
        or topic not in hybrid.HINTS
        or not question.strip()
        or hybrid.small_talk(profile, question)
        or re.search(
            r"\b(send|delete|pay|transfer|buy|sell|approve|issue|cancel)\b",
            question,
            re.I,
        )
        or not budget.reserve()
    ):
        return None
    mode = hybrid.follow_mode(question) or "overview"
    try:
        with httpx.Client(timeout=4, trust_env=False, follow_redirects=False) as client:
            response = client.post(
                URL,
                headers={"Authorization": f"Bearer {key}"},
                json={
                    "model": MODEL,
                    "reasoning_effort": "low",
                    "include_reasoning": False,
                    "max_completion_tokens": 512,
                    "temperature": 0.3,
                    "messages": [
                        {"role": "system", "content": SYSTEM},
                        {
                            "role": "user",
                            "content": f"Profile: {profile}. Topic: {topic}. Request: {mode}.",
                        },
                    ],
                },
            )
        if response.status_code != 200:
            budget.pause()
            return None
        choice = response.json()["choices"][0]
        text = choice["message"]["content"]
        if choice["finish_reason"] != "stop" or not isinstance(text, str):
            return None
        text = " ".join(text.split())
        if not 12 <= len(text) <= 420 or re.search(
            r"[\d₹$€£%<>@]|https?:|www\.|\b(buy|sell|invest|guaranteed|password|otp|pin|transfer|sent|paid|executed|approved|deleted)\b",
            text,
            re.I,
        ):
            return None
        return text
    except (httpx.HTTPError, ValueError, KeyError, TypeError, IndexError):
        budget.pause()
        return None
