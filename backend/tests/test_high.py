import pytest
from test_api import account, balance, client, date, login, ok, register


def person():
    a = client()
    return a, login(a, register(a))["user"]["id"]


def test_family():
    a, owner = person()
    b, guest = person()
    c, _ = person()
    path = "household"

    def plans(who):
        return ok(who.get(path))["plans"]

    current = ok(a.get(path))["month"]

    def send(who, action, revision, **v):
        return who.post(
            path,
            json=dict(
                owner=owner, action=action, revision=revision, month=current, **v
            ),
        )

    ok(send(a, "budget", 0, amount=1000))
    ok(send(a, "invite", 1, member=guest, label="Sibling"))
    assert len(plans(c)) == 1 and "limit" not in plans(b)[1]
    assert send(c, "join", 2).status_code == 409
    assert send(b, "expense", 2, label="Trip", amount=200).status_code == 409
    ok(send(b, "join", 2))
    assert send(b, "budget", 3, amount=500).status_code == 409
    ok(send(b, "expense", 3, label="Trip", amount=200))
    assert send(b, "expense", 3, label="Trip", amount=200).status_code == 409
    assert plans(a)[0]["spent"] == plans(b)[1]["spent"] == 200
    assert not ok(a.get("snapshot"))["transactions"]
    ok(send(b, "undo", 4))
    ok(send(a, "remove", 5, member=guest))
    assert len(plans(b)) == 1
    assert send(b, "expense", 6, label="Trip", amount=200).status_code == 409


@pytest.mark.parametrize("profile", ["personal", "business", "freelancer", "merchant"])
def test_coach(profile):
    a, _ = person()
    path = "household/coach/" + profile
    result = ok(a.post(path, json=dict(question="forecast", decline=20, extra=300)))
    assert result["estimate"] is None and result["evidence"]
    assert a.post(path, json=dict(question="send money")).status_code == 409
    assert a.post(path, json=dict(question="forecast", decline=101)).status_code == 422


def test_upcoming():
    a, _ = person()
    b, _ = person()
    key = ok(
        a.post(
            "bills", json=dict(name="Rent", amount=500, frequency="weekly", due=date(1))
        )
    )["id"]
    path = "household/commitments"
    assert ok(a.get(path))["totals"] == [500, 2500, 6500]
    assert not ok(b.get(path))["items"]
    ok(a.post("schedule/" + key + "/pause"))
    assert not ok(a.get(path))["items"]
    ok(a.post("schedule/" + key + "/resume"))
    ok(a.post("schedule/" + key + "/skip"))
    assert ok(a.get(path))["totals"] == [0, 2000, 6000]
    source = account(a, opening=5000)
    ok(
        a.post(
            "payments",
            json=dict(
                id="gift",
                amount=500,
                recipient="Test",
                description="Gift",
                account=source,
            ),
        )
    )
    ok(a.post("payments/gift/confirm"))
    for v, action in enumerate(["open", "review", "resolve", "reopen", "resolve"]):
        data = dict(action=action, note="Review", version=v)
        ok(a.post("wallet/issue/gift", json=data))
        assert a.post("wallet/issue/gift", json=data).status_code == 409
    assert ok(a.get(path))["cases"][0]["status"] == "Resolved"
    assert not ok(b.get(path))["cases"]
    assert balance(a, source) == 4500


def test_update_publication(monkeypatch):
    from app.pulse import ANDROID_BUILD, published_hash

    env = f"FINSIGHT_APK_{ANDROID_BUILD}_SHA256"
    monkeypatch.delenv(env, raising=False)
    assert published_hash() is None
    monkeypatch.setenv(env, "example")
    assert published_hash() is None
    monkeypatch.setenv(env, "a" * 64)
    assert published_hash() == "a" * 64


def test_household_membership_months_and_confirmation():
    a, owner = person()
    b, guest = person()
    path = "household"
    current = ok(a.get(path))["month"]

    def post(who, revision, action, **more):
        return who.post(
            path,
            json=dict(
                owner=owner, revision=revision, action=action, month=current, **more
            ),
        )

    assert (
        a.post(
            path,
            json=dict(
                owner=owner, revision=0, month="2001-01", action="budget", amount=1000
            ),
        ).status_code
        == 409
    )
    ok(post(a, 0, "budget", amount=5000))
    ok(post(a, 1, "invite", member=guest, label="Guest"))
    ok(post(b, 2, "leave"))
    assert post(b, 3, "join").status_code == 409
    ok(post(a, 3, "invite", member=guest, label="Guest"))
    ok(post(b, 4, "join"))
    ok(post(a, 5, "expense", amount=200, label="Soup"))
    assert post(b, 6, "undo").status_code == 409
    ok(post(b, 6, "leave"))
    assert len(ok(b.get(path))["plans"]) == 1


def test_backup_health_window(tmp_path, monkeypatch):
    import json

    import backup_watch as monitor

    journal = tmp_path / "journal"
    folder = tmp_path / "private"
    journal.mkdir()
    folder.mkdir(mode=0o700)
    uid = "a" * 32
    (journal / ".journal-id").write_text(uid)
    monkeypatch.setattr(monitor, "journal_root", lambda: journal)
    monkeypatch.setattr(monitor, "stamp", lambda: 111111)
    archive = folder / f"finsight-{uid}-sample.dump"
    archive.write_bytes(b"fixture")
    report = monitor.location(folder, "demo")
    assert not monitor.healthy(folder, "demo")
    for age, result in [(1, True), (-1, False), (108000, False)]:
        report.write_text(
            json.dumps(
                dict(
                    archive=archive.name,
                    verified=111111 - age,
                    sha256=monitor.checksum(archive),
                )
            )
        )
        assert monitor.healthy(folder, "demo") is result
