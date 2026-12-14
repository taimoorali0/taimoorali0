from datetime import timedelta

from app.core.db import SessionLocal, utcnow
from app.models import Activity, Screenshot
from conftest import jpeg


def test_health(client):
    r = client.get("/api/health")
    assert r.status_code == 200 and r.json()["status"] == "ok"


def test_security_headers(client):
    r = client.get("/api/health")
    for h in ["X-Content-Type-Options", "X-Frame-Options", "Content-Security-Policy", "Referrer-Policy"]:
        assert h in r.headers
    assert r.headers["Cache-Control"] == "no-store"
    assert "Strict-Transport-Security" in client.get("/api/health", headers={"X-Forwarded-Proto": "https"}).headers


def test_dashboard_served(client):
    r = client.get("/")
    assert r.status_code == 200 and "OfficeGuard" in r.text
    assert client.get("/manifest.json").status_code == 200
    assert client.get("/sw.js").status_code == 200


def test_retention_cleanup(client, world):
    did = world.enroll("PC-1")
    client.put(f"/api/devices/{did}/recording", headers=world.owner, json={"enabled": True})
    for _ in range(2):
        client.post("/api/agent/screenshot", headers={**world.agents["PC-1"], "Content-Type": "image/jpeg"}, content=jpeg())
    world.heartbeat("PC-1", activities=[{"started_at": utcnow().isoformat(), "seconds": 5, "app": "a.exe"}])
    from app.core.config import settings
    with SessionLocal() as db:
        old = db.query(Screenshot).first()
        old.taken_at = utcnow() - timedelta(days=8)  # default retention 7 days
        old_path = settings.data_dir / old.path
        db.query(Activity).update({"started_at": utcnow() - timedelta(days=400)})
        db.commit()
    from app.services.maintenance import run_once
    stats = run_once()
    assert stats["screenshots"] == 1 and stats["activities"] == 1
    assert not old_path.exists()
    assert len(client.get(f"/api/devices/{did}/screenshots", headers=world.owner).json()) == 1


def test_productivity_classifier():
    from app.services.productivity import classify
    assert classify("chrome.exe", "youtube.com") == "unproductive"
    assert classify("chrome.exe", "m.youtube.com") == "unproductive"
    assert classify("chrome.exe", "github.com") == "productive"
    assert classify("steam.exe") == "unproductive"
    assert classify("explorer.exe") == "neutral"
    assert classify("excel.exe") == "productive"


def test_production_requires_secret(monkeypatch):
    from app.core.config import Settings
    import pytest
    s = Settings(env="production", jwt_secret="")
    with pytest.raises(RuntimeError):
        s.secret()
    with pytest.raises(RuntimeError):
        Settings(env="production", jwt_secret="short").secret()
    assert Settings(env="production", jwt_secret="x" * 40).secret()
