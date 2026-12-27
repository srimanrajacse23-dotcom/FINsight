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
