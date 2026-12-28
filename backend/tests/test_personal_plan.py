from datetime import date, datetime, time, timedelta

from test_api import account, balance, client, login, ok, register

from app.ledger import shift, zone
from app.personal_plan import Debt, cadence, instalments

path = "personal-plan"
debts = path + "/debts"
subscriptions = path + "/subscriptions"
snapshot = "snapshot?paged=true&schedules=true&compact=true"


def signed_in():
    c = client()
    login(c, register(c))
    return c


def test_instalments_round_interest_cap_final_and_anchor_dates():
    body = Debt(
        id="a", name="Study", rate=1200, payment=100, principal=250, due="2028-01-31"
    )
    assert list(instalments(body)) == [
        (date(2028, 1, 31), 97, 100),
        (date(2028, 2, 29), 98, 100),
        (date(2028, 3, 31), 55, 56),
    ]
    assert cadence([d for d, *_ in instalments(body)]) == ("monthly", date(2028, 4, 30))


def test_debt_settlement_reserves_ownership_and_reversal():
    assert client().get(path).status_code == 401
    c, stranger = signed_in(), signed_in()
    a = account(c, opening=10000)
    today = datetime.now(zone)
    body = dict(
        id="study",
        name="Study",
        rate=1200,
        payment=600,
        principal=1000,
        due=today.date().isoformat(),
    )
    assert c.post(debts, json=dict(body, rate=0, payment=1)).status_code == 409
    assert c.post(debts, json=dict(body, payment=10)).status_code == 409
    assert c.post(debts, json=dict(body, rate=0.5)).status_code == 422
    for _ in range(2):
        ok(c.post(debts, json=body))
    assert c.post(debts, json=dict(body, id="dup")).status_code == 409
    stop = debts + "/study/stop"
    assert stranger.post(stop).status_code == 404
    assert not ok(stranger.get(path))["debts"]
    assert balance(c, a) == 10000
    (plan,) = ok(c.get(path))["debts"]
    assert (plan["outstanding"], plan["interest"], plan["count"]) == (1000, 14, 2)
    key = plan["next"]["id"]
    assert c.post(f"schedule/{key}/pause").status_code == 409
    assert c.post(f"bills/{key}/archive").status_code == 409
    assert (
        c.put(
            f"bills/{key}", json=dict(name="Changed", amount=1, due=today.isoformat())
        ).status_code
        == 409
    )
    assert ok(c.get(snapshot))["schedule"]["reserved"] == 600
    goal = ok(
        c.post(
            "goals",
            json=dict(name="Emergency fund", target=3000, deadline=today.isoformat()),
        )
    )
    ok(c.post(f"goals/{goal['id']}/contribute", json=dict(amount=1000)))
    ok(c.post("budgets", json=dict(amount=9500)))
    assert ok(c.get("analytics/overview"))["available"] == 8400
    ok(
        c.post(
            "payments",
            json=dict(
                account=a,
                id="p",
                bill=key,
                recipient="Study",
                description="Study",
                amount=600,
            ),
        )
    )
    assert c.post(stop).status_code == 409
    for _ in range(2):
        receipt = ok(c.post("payments/p/confirm"))
    assert balance(c, a) == 9400
    assert ok(c.get("analytics/overview"))["available"] == 8400
    assert ok(c.get(snapshot))["schedule"]["reserved"] == 0
    (plan,) = ok(c.get(path))["debts"]
    assert plan["outstanding"] == 410 and plan["next"]["amount"] == 414
    ok(c.post(f"transactions/{receipt['entry']}/reverse?revision=0"))
    assert ok(c.get(snapshot))["schedule"]["reserved"] == 600
    assert ok(c.get(path))["debts"][0]["outstanding"] == 1000
    ok(c.post(stop))
    assert ok(c.get(snapshot))["schedule"]["total"] == 0
    assert balance(c, a) == 10000


def test_recurring_detection_requires_review_and_does_not_count_twice():
    c = signed_in()
    a = account(c, opening=10000)
    today = datetime.now(zone).date()
    # Three consecutive month ends, followed by the upcoming month end.
    due = shift(today, 1, 1) - timedelta(days=1)
    for offset in [3, 2, 1]:
        when = shift(due, -offset, 31)
        ok(
            c.post(
                "transactions",
                json=dict(
                    account=a,
                    kind="expense",
                    amount=500,
                    merchant="Cinema",
                    description="Film",
                    category="Media",
                    date=datetime.combine(when, time.min, zone).isoformat(),
                ),
            )
        )
    (suggestion,) = ok(c.get(path))["suggestions"]
    assert suggestion["frequency"] == "monthly" and suggestion["due"] == due.isoformat()
    assert ok(c.get(snapshot))["schedule"]["reserved"] == 0
    body = dict(
        id="monthly",
        evidence=suggestion["evidence"],
        name="Cinema",
        frequency="monthly",
        amount=500,
        due=due.isoformat(),
    )
    assert c.post(subscriptions, json=dict(body, amount=1)).status_code == 409
    for _ in range(2):
        ok(c.post(subscriptions, json=body))
    assert c.post(subscriptions, json=dict(body, id="dup")).status_code == 409
    assert not ok(c.get(path))["suggestions"]
    assert balance(c, a) == 8500
    assert ok(c.get(snapshot))["schedule"]["reserved"] == 500
    report = ok(c.get("analytics/overview"))
    assert report["forecast"]["estimates"]["Remaining spending"]["high"] == 500
    (renewal,) = ok(c.get(path))["renewals"]
    key = renewal["id"]
    for action, reserve in [("pause", 0), ("resume", 500), ("skip", 0)]:
        ok(c.post(f"schedule/{key}/{action}"))
        assert ok(c.get(snapshot))["schedule"]["reserved"] == reserve
    ok(c.post(f"schedule/{key}+/end"))
    assert not ok(c.get(path))["renewals"]


def test_reviewed_weekly_history_and_modified_charges(monkeypatch):
    from app import personal_plan
    from app.intelligence import context

    instant = datetime(2023, 6, 7, 12, tzinfo=zone)
    monkeypatch.setattr(personal_plan, "now", lambda: instant)
    monkeypatch.setattr(context, "now", lambda: instant)
    c = signed_in()
    a = account(c, opening=100000)

    def expense(day):
        return dict(
            account=a,
            kind="expense",
            amount=500,
            merchant="Movies",
            description="Film",
            category="Media",
            date=day.isoformat(),
        )

    for weeks in range(1, 15):
        ok(
            c.post(
                "transactions",
                json=dict(
                    expense(instant - timedelta(weeks=weeks)), id=f"movie{weeks}"
                ),
            )
        )
    (candidate,) = ok(c.get(path))["suggestions"]
    assert candidate["frequency"] == "weekly"
    assert len(candidate["history"]) == 14
    body = dict(
        id="sub",
        name="Movies",
        amount=500,
        due=candidate["due"],
        frequency="weekly",
        evidence=candidate["evidence"],
    )
    # Editing an older entry after review invalidates the proposed evidence.
    old = expense(instant - timedelta(weeks=10))
    ok(c.put("transactions/movie10", json=dict(old, revision=0, description="Updated")))
    assert c.post(subscriptions, json=body).status_code == 409
    (replacement,) = ok(c.get(path))["suggestions"]
    ok(c.post(subscriptions, json=dict(body, evidence=replacement["evidence"])))

    def projected():
        return ok(c.get("analytics/overview"))["forecast"]["estimates"][
            "Remaining spending"
        ]

    # Four upcoming Wednesdays in June. No old renewal is projected twice.
    assert projected() == dict(low=2000, value=2000, high=2000)
    # A later edit no longer carries the approved classification.
    ok(c.put("transactions/movie10", json=dict(old, revision=1, amount=650)))
    assert projected()["high"] == 2650
