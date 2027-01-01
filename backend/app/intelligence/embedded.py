"""Small nearest-example financial intent model. No network or user training data."""

import os
import re
from functools import lru_cache

EXAMPLES = {
    "balance": "available funds|money left|net cash flow|remaining balance|cash position|liquidity|cash on hand|profit and loss",
    "income": "income|money coming in|revenue|earnings|turnover|sales|how much did i make|salary|client payments",
    "health": "health score|financial performance|financial risk|doing financially|financial condition",
    "forecast": "next month|forecast|projected spending|prediction|future outlook|month end|expected costs",
    "comparison": "last month|compared to before|change over time|previous period|month over month",
    "spending": "expenses|money going out|spending|costs|outgoings|expenditure|what did i spend",
}
PERSONAL = {
    "categories": "biggest expense|where did my money go|categories|largest purchases|top merchants",
    "budget": "budget|spending cap|limits|overspending",
    "bills": "upcoming bills|due dates|commitments|payments due|recurring charges",
    "savings": "savings|save money|set aside|put away",
    "patterns": "unusual activity|unusual charges|outliers|patterns|anomalies",
    "affordability": "can i afford|affordability",
}
WORK = {
    "operations": "stock|low inventory|receivables|unpaid invoices|late clients|unbilled hours|dues|supplier orders|overdue payments|projects|restock"
}


def enabled():
    return os.getenv("FINSIGHT_COACH") in ("embedded", "hybrid")


def features(s):
    return {
        t[i : i + 3]
        for w in re.findall("[a-z]+", s.lower())
        if len(w) > 2
        for t in [" " + w + " "]
        for i in range(len(w))
    }


@lru_cache(maxsize=2)
def examples(work):
    corpus = EXAMPLES | (WORK if work else PERSONAL)
    return [
        (features(p), topic)
        for topic, phrases in corpus.items()
        for p in phrases.split("|")
    ]


# Explicit phrases keep script-specific vowel marks intact.
PHRASES = {
    "forecast": ("bulan depan", "அடுத்த மாதம்", "अगले महीने", "അടുത്ത മാസം"),
    "balance": ("baki", "இருப்பு", "शेष राशि", "ബാക്കി"),
    "spending": ("perbelanjaan", "செலவு", "खर्च", "ചെലവ്"),
    "income": ("pendapatan", "வருமானம்", "आय", "വരുമാനം"),
    "savings": ("simpanan", "சேமிப்பு", "बचत", "സമ്പാദ്യം"),
    "budget": ("bajet", "பட்ஜெட்", "बजट", "ബജറ്റ്"),
    "operations": ("stok", "சரக்கு", "स्टॉक", "സ്റ്റോക്ക്"),
}


def predict(question, work=False):
    if re.search(r"\b(send|delete|transfer|buy|sell|approve|cancel)\b", question, re.I):
        return "unknown"
    normalized = (
        " " + " ".join(re.sub(r"[?.,!]", " ", question.casefold()).split()) + " "
    )
    for topic, phrases in PHRASES.items():
        if topic in PERSONAL and work or topic in WORK and not work:
            continue
        if any(f" {phrase} " in normalized for phrase in phrases):
            return topic
    words = features(question)
    score, topic = max(
        (len(words & x) / (len(words) * len(x)) ** 0.5 if words else 0, label)
        for x, label in examples(work)
    )
    return topic if score >= 0.43 else "unknown"


def monthly_reply(question, topic, summary):
    """Localised, ledger-derived monthly flows. Other topics use the normal reply."""
    from .analytics import money

    if topic not in ("income", "spending", "balance"):
        return None
    normalized = (
        " " + " ".join(re.sub(r"[?.,!]", " ", question.casefold()).split()) + " "
    )
    templates = (
        "Bulan ini, pendapatan {0}, perbelanjaan {1}, aliran tunai bersih {2}.",
        "இந்த மாத வருமானம் {0}, செலவு {1}, நிகர பணப்புழக்கம் {2}.",
        "इस महीने की आय {0}, खर्च {1}, शुद्ध नकदी प्रवाह {2}।",
        "ഈ മാസത്തെ വരുമാനം {0}, ചെലവ് {1}, അറ്റ പണമൊഴുക്ക് {2}.",
    )
    for phrase, template in zip(PHRASES[topic], templates, strict=True):
        if f" {phrase} " in normalized:
            return template.format(
                *(money(summary[key]) for key in ("income", "expenses", "net"))
            )
    return None
