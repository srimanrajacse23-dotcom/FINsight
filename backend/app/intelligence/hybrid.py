"""Read-only next steps. No raw account records or model-written amounts."""

import json
import os
import re
import subprocess
import sys
from functools import lru_cache
from pathlib import Path
from threading import BoundedSemaphore

slot = BoundedSemaphore(1)
CHECKS = {
    "personal": (
        "review your next unpaid bill",
        "compare the largest spending categories",
        "check how much is earmarked for goals",
    ),
    "business": (
        "review outstanding customer invoices",
        "check supplier bills due soon",
        "compare collections with operating costs",
    ),
    "freelancer": (
        "review outstanding client invoices",
        "check unbilled project time",
        "compare expenses with collected fees",
    ),
    "merchant": (
        "check low stock against incoming orders",
        "compare refunds with gross sales",
        "review cash receipts against closing totals",
    ),
}
HINTS = {
    "income": "Separate expected income from receipts already recorded.",
    "balance": "Keep opening balances separate from this month's net flow.",
    "forecast": "A forecast assumes historical patterns continue. Check upcoming exceptions.",
    "comparison": "Compare equal periods before interpreting a change.",
    "spending": "Check refunds and one-off costs before projecting a trend.",
    "operations": "Check open items before treating them as settled.",
    "health": "Check the underlying figures before interpreting a score or warning.",
    "budget": "Look for an overrun in individual categories as well as the total.",
    "savings": "Allow for committed spending before setting a savings target.",
    "categories": "Check that purchases and refunds use the correct category.",
    "patterns": "An unusual entry deserves review and may have an ordinary explanation.",
    "bills": "Check due dates against your next expected income.",
    "affordability": "Consider what would remain after bills and earmarked savings.",
}


def enabled():
    return os.getenv("FINSIGHT_COACH") in ("hybrid", "ollama-hybrid")


def infer(prompt, choices):
    folder = os.getenv("FINSIGHT_FLAN_DIR")
    if not folder or not slot.acquire(blocking=False):
        return None
    try:
        result = subprocess.run(
            [sys.executable, str(Path(__file__).with_name("flan_worker.py"))],
            input=json.dumps(dict(prompt=prompt, choices=choices)),
            capture_output=True,
            text=True,
            timeout=8,
            check=True,
            env=dict(
                FINSIGHT_FLAN_DIR=folder,
                OPENBLAS_NUM_THREADS="1",
                OMP_NUM_THREADS="1",
                TOKENIZERS_PARALLELISM="false",
                PYTHONPATH=os.environ.get("PYTHONPATH", ""),
            ),
        )
        value = int(result.stdout.strip())
        return choices[value] if 0 <= value < len(choices) else None
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    finally:
        slot.release()


def guide(profile, topic, question, net, source):
    if (
        topic not in HINTS
        or not question.strip()
        or re.search(
            r"\b(send|delete|pay|transfer|buy|sell|approve|issue|cancel)\b",
            question,
            re.I,
        )
    ):
        return "", source
    if not enabled():
        return "", source
    prompt, choices = options(profile, topic, net)
    path = os.getenv("FINSIGHT_GUIDANCE")
    if path:
        index = catalog(path).get(prompt)
        text = (
            choices[index] if type(index) is int and 0 <= index < len(choices) else None
        )
    else:
        text = infer(prompt, choices)
    if text is None:
        return HINTS[topic], "FINsight fallback · calculated figures"
    label = "FLAN-T5 Small · guided reply · calculated figures"
    if path:
        label = "FLAN-T5 Small · preselected guidance · calculated figures"
    if "Ollama" in source:
        label = source.split(" · ")[0] + " + " + label
    return HINTS[topic] + " " + text, label


@lru_cache(maxsize=1)
def catalog(path):
    try:
        result = json.loads(Path(path).read_text())
        return result if isinstance(result, dict) else {}
    except (OSError, ValueError):
        return {}


def options(profile, topic, net):
    status = "negative cash flow" if net < 0 else "nonnegative cash flow"
    checks = CHECKS[profile]
    if topic in {"forecast", "balance", "health", "budget"}:
        checks = (
            *checks,
            "compare expected income with upcoming commitments"
            if net >= 0
            else "identify the largest outgoing payments behind the deficit",
        )
    elif topic in {"spending", "income", "comparison", "categories"}:
        checks = (*checks, "separate recurring activity from one-off entries")

    prompt = (
        f"Suggest one next check for a {profile} user with {status}. Topic: {topic}. Options: "
        + ", ".join(checks)
    )
    choices = [
        f"{lead} {check}." for lead in ("For context,", "Next,") for check in checks
    ]
    return prompt, choices


def follow_mode(text):
    value = text.lower().strip(" ?!.")
    if value in {
        "why",
        "how so",
        "explain",
        "tell me more",
        "more",
        "break it down",
        "can you explain that",
        "what does that mean",
        "explain that",
        "why is that",
        "how did you get that",
    }:
        return "explain"
    if value in {
        "what now",
        "what next",
        "and then",
        "what should i do",
        "what should i do next",
        "how can i improve that",
        "any tips",
        "what would you suggest",
    }:
        return "next"
    return None


def small_talk(profile, question):
    text = question.lower().strip(" ?!.")
    if text in {
        "hi",
        "hello",
        "hey",
        "hi coach",
        "hello coach",
        "what can you do",
        "help",
    }:
        example = {
            "personal": "How much can I safely save?",
            "merchant": "How is my stock looking?",
            "business": "Which invoices are overdue?",
            "freelancer": "How much time is unbilled?",
        }[profile]
        return f"Hi! I can walk you through your {profile} finances. Try “{example}” or ask about your forecast."
    if text in {"thanks", "thank you", "thanks coach", "got it"}:
        return "You’re welcome. We can also compare this month with last month if you’d like."
    return None


def conversation(profile, topic, question, summary, guidance):
    """Use current figures only. The caller must validate the prior topic."""
    from .analytics import money

    mode = follow_mode(question)
    if mode == "next":
        return f"I’d start with one check. {guidance or HINTS[topic]}"
    income, expenses, net = (money(summary[k]) for k in ("income", "expenses", "net"))
    if topic in {"balance", "income", "spending"}:
        return f"Here’s how the money moved this month. {income} came in and {expenses} went out. That leaves a net change of {net}, separate from the opening balance."
    if topic == "forecast":
        return f"Think of the forecast as a starting point based on past activity. So far this month, you’ve recorded {income} coming in and {expenses} going out. A one-off payment can change the outcome. Ask me “What should I do next?” to choose a check."
    if topic == "comparison":
        return f"This month is still in progress. Its net change is {net}. Comparing it with a full month can make a normal difference look unusually large."
    if topic == "operations":
        return (
            "Here’s what I’d check first. "
            + CHECKS[profile][0].capitalize()
            + ". "
            + HINTS[topic]
        )
    return f"Here’s how I’d read that. {HINTS[topic]} Your net change this month is {net}. That’s a cash-flow figure, not necessarily what you can spend."


if __name__ == "__main__":
    from .flan_worker import generate

    rows = {}
    for profile in CHECKS:
        for topic in HINTS:
            for net in (-1, 0):
                prompt, choices = options(profile, topic, net)
                rows[prompt] = generate(prompt, choices)
    Path(sys.argv[1]).write_text(json.dumps(rows))
