from app.intelligence.embedded import predict
from app.intelligence.local import LocalCoach
from app.work_coach import Question, route


def test_embedded_topics(monkeypatch):
    monkeypatch.setenv("FINSIGHT_COACH", "embedded")
    assert predict("When are my upcoming bills?") == "bills"
    assert LocalCoach().plan("cash on hand", None, []).topic == "balance"
    for question, topic in [
        ("Unpaid invoices", "operations"),
        ("restock", "operations"),
        ("Unbilled hours", "operations"),
        ("turnover", "income"),
        ("delete my stock", "unknown"),
        ("Tell me a joke", "unknown"),
    ]:
        assert route(Question(question=question, local=True))[0] == topic
