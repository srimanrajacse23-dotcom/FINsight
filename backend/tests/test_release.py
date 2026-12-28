import pytest

from app.main import check_deployment
from app.retention import record_request


def test_hosted_controls(tmp_path, monkeypatch):
    monkeypatch.setenv("FINSIGHT_DEPLOYMENT", "hosted")
    monkeypatch.setenv("ERASURE_DIR", str(tmp_path))
    monkeypatch.setenv("WEB_ORIGIN", "http://example.test")
    monkeypatch.setenv("COOKIE_SECURE", "true")
    with pytest.raises(RuntimeError):
        check_deployment()
    monkeypatch.setenv("WEB_ORIGIN", "https://example.test")
    check_deployment()
    monkeypatch.setenv("COOKIE_SECURE", "false")
    with pytest.raises(RuntimeError):
        check_deployment()
    tmp_path.chmod(0o755)
    with pytest.raises(RuntimeError):
        record_request("a" * 32)


def test_markers(tmp_path, monkeypatch):
    monkeypatch.setenv("ERASURE_DIR", str(tmp_path))
    uid = "b" * 32
    record_request(uid)
    record_request(uid)
    assert [p.name for p in tmp_path.iterdir()] == [uid + ".erase"]
    assert (tmp_path / (uid + ".erase")).stat().st_size == 0
    with pytest.raises(ValueError):
        record_request("../bad")


def test_expiry_refuses_damaged_journal(tmp_path):
    from datetime import datetime, timezone

    from backup import expire

    with pytest.raises(RuntimeError):
        expire(tmp_path, datetime.now(timezone.utc), "*" * 32)


def test_hosted_readiness(tmp_path, monkeypatch):
    from fastapi.testclient import TestClient

    from app import main

    monkeypatch.setattr(main, "hosted", True)
    monkeypatch.setenv("WEB_ORIGIN", "https://example.test")
    monkeypatch.setenv("ERASURE_DIR", str(tmp_path))
    with TestClient(main.app, base_url="https://example.test") as c:
        assert c.get("/ready").json() == {"status": "ready"}
        assert c.get("/ready", headers={"host": "wrong.test"}).status_code == 400
        blocked = c.post(
            "/api/v1/auth/login", headers={"origin": "https://wrong.test"}, json={}
        )
        assert blocked.status_code == 403
        assert blocked.headers["Cache-Control"] == "no-store"
        assert "frame-ancestors 'none'" in blocked.headers["Content-Security-Policy"]
        tmp_path.chmod(0o755)
        assert c.get("/ready").status_code == 503


def test_private_exports_and_release_controls(monkeypatch):
    from test_api import client, login, ok, register

    owner, other = client(), client()
    path = "export/ledger"
    denied = other.get(path)
    assert denied.status_code == 401
    assert denied.headers["Cross-Origin-Resource-Policy"] == "same-origin"
    assert "default-src 'none'" in denied.headers["Content-Security-Policy"]
    assert denied.headers["Cache-Control"] == "no-store"
    uid = login(owner, register(owner))["user"]["id"]
    login(other, register(other))
    monkeypatch.setenv("FINSIGHT_DEMO_ADMINS", uid)
    monkeypatch.setenv("FINSIGHT_DEPLOYMENT", "hosted")
    assert owner.post("demo/start").status_code == 403
    ok(owner.post("accounts", json=dict(name="Synthetic reserve", opening=125)))
    assert ok(other.get(path))["accounts"] == []
    data = ok(owner.get(path))
    assert set(data) == {
        "accounts",
        "transactions",
        "payments",
        "work_entries",
        "budgets",
        "budget_categories",
        "goals",
        "bills",
    }
    assert len(data["accounts"]) == 1 and data["accounts"][0]["opening"] == 125
    for _ in range(3):
        ok(owner.get(path))
    limited = owner.get(path)
    assert limited.status_code == 429 and limited.headers["Retry-After"] == "60"
    assert owner.get("auth/me").status_code == 200


@pytest.mark.parametrize("length", ["invalid", "-1", "9999999999999"])
def test_invalid_body_size(length):
    from test_api import client

    response = client().post(
        "demo/start", content=b"{}", headers={"Content-Length": length}
    )
    assert response.status_code == 413
    assert response.headers["Cache-Control"] == "no-store"
