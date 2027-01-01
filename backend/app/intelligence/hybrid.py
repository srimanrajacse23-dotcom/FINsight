"""Read-only next steps. No raw account records or model-written amounts."""

import json
import os
import re
import subprocess
import sys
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
# Only the supported vocabulary can enter the model context.
TERMS = set(
    "why how what when compare forecast month next income received revenue receipts collected sales refund refunds outgoing expenses spending costs balance net cash flow budget stock inventory bills overdue client invoices unbilled projects time saving savings goals payment orders risk health trends change".split()
)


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
    words = " ".join(w for w in re.findall("[a-z]+", question.lower()) if w in TERMS)[
        :96
    ]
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
        f"Suggest one next check for a {profile} user with {status}. Topic: {topic}. Question keywords: {words}. Options: "
        + ", ".join(checks)
    )
    choices = [
        f"{lead} {check}." for lead in ("For context,", "Next,") for check in checks
    ]
    text = infer(prompt, choices)
    if text is None:
        return HINTS[topic], "FINsight fallback · calculated figures"
    label = "FLAN-T5 Small · guided reply · calculated figures"
    if "Ollama" in source:
        label = source.split(" · ")[0] + " + " + label
    return HINTS[topic] + " " + text, label
