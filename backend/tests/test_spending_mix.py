"""Small synthetic holdout. No model or merchant data persisted."""

from sklearn.feature_extraction.text import CountVectorizer
from sklearn.naive_bayes import MultinomialNB
from sklearn.pipeline import make_pipeline

from app.intelligence.analytics import spending_class


def test_spending_mix_comparison():
    training = [
        ("Housing", "monthly rent"),
        ("Health", "clinic visit"),
        ("Utilities", "electric bill"),
        ("Groceries", "weekly food"),
        ("Transport", "work train"),
        ("Health", "medicine refill"),
        ("Entertainment", "cinema ticket"),
        ("Shopping", "gift box"),
        ("Travel", "holiday train"),
        ("Shopping", "fashion outlet"),
        ("Entertainment", "music festival"),
        ("Dining", "weekend treat"),
    ]
    held = [
        ("Housing", "rent payment"),
        ("Utilities", "water bill"),
        ("Shopping", "medicine delivery"),
        ("Transport", "train to work"),
        ("Health", "clinic checkup"),
        ("Groceries", "weekly vegetables"),
        ("Shopping", "gift purchase"),
        ("Entertainment", "live music"),
        ("Dining", "weekend outing"),
        ("Travel", "holiday trip"),
        ("Transport", "festival train"),
        ("Entertainment", "cinema pass"),
    ]
    labels = ["Essential"] * 6 + ["Discretionary"] * 6
    model = make_pipeline(CountVectorizer(), MultinomialNB())
    model.fit([" ".join(row) for row in training], labels)
    predictions = model.predict([" ".join(row) for row in held])
    rules = [spending_class(k) for k, _ in held]

    def correct(values):
        return sum(
            int(actual == pred) for actual, pred in zip(labels, values, strict=True)
        )

    print(
        "Correct out of 12",
        correct(rules),
        correct(predictions),
        "rule abstentions",
        rules.count("Unclassified"),
    )
    assert correct(rules) == 6 and rules.count("Unclassified") == 5
    assert len(predictions) == 12 and set(predictions) == set(labels)
