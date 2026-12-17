from datetime import datetime, timedelta, timezone

from conftest import World, jpeg


def test_enroll_requires_valid_token(client, world):
    r = client.post("/api/agent/enroll", json={"enroll_token": "nope", "hostname": "PC1"})
    assert r.status_code == 401


def test_installer_checks_token(client, world):
    r = client.post("/api/agent/check-token", json={"enroll_token": "  " + world.enroll_token + " "})
    assert r.status_code == 200 and r.json()["ok"] and r.json()["company"]
    assert client.post("/api/agent/check-token", json={"enroll_token": "wrong-token-123"}).status_code == 401
    # a token pasted with spaces still enrolls
    r = client.post("/api/agent/enroll", json={"enroll_token": world.enroll_token + " ", "hostname": "PC-SPACE"})
    assert r.status_code == 200


def test_enroll_and_heartbeat(client, world):
    did = world.enroll("PC-1", "Sara")
    resp = world.heartbeat("PC-1", current_app="excel.exe", current_title="Budget.xlsx", idle_seconds=3)
    assert resp["blocked_sites"] == [] and resp["commands"] == []
    d = client.get("/api/devices", headers=world.owner).json()[0]
    assert d["id"] == did and d["online"] and d["current_app"] == "excel.exe" and d["employee_name"] == "Sara"
    assert d["agent_version"] == "1.0.0"


def test_agent_key_required_and_hashed(client, world):
    world.enroll("PC-1")
    assert client.post("/api/agent/heartbeat", json={}).status_code == 422
    assert client.post("/api/agent/heartbeat", headers={"X-Agent-Key": "wrong"}, json={}).status_code == 401
    from app.core.db import SessionLocal
    from app.models import Device
    with SessionLocal() as db:
        key_hash = db.query(Device).first().agent_key_hash
    assert len(key_hash) == 64 and key_hash != world.agents["PC-1"]["X-Agent-Key"]


def test_reenroll_rotates_key_and_keeps_device(client, world):
    first = world.enroll("PC-1")
    old_key = world.agents["PC-1"]
    second = world.enroll("PC-1")
    assert first == second
    assert client.post("/api/agent/heartbeat", headers=old_key, json={}).status_code == 401
    assert len(client.get("/api/devices", headers=world.owner).json()) == 1


def test_device_limit(client, world):
    for i in range(5):
        world.enroll(f"PC-{i}")
    r = client.post("/api/agent/enroll", json={"enroll_token": world.enroll_token, "hostname": "PC-6"})
    assert r.status_code == 402


def test_activity_timezone_normalised(client, world):
    world.enroll("PC-1")
    local = datetime.now(timezone(timedelta(hours=5)))  # Pakistan time
    world.heartbeat("PC-1", activities=[{"started_at": local.isoformat(), "seconds": 60, "app": "code.exe"}])
    from app.core.db import SessionLocal
    from app.models import Activity
    with SessionLocal() as db:
        stored = db.query(Activity).first().started_at
    assert abs((stored - local.astimezone(timezone.utc).replace(tzinfo=None)).total_seconds()) < 1


def test_heartbeat_validation(client, world):
    world.enroll("PC-1")
    bad = {"activities": [{"started_at": "2026-01-01T00:00:00", "seconds": -5, "app": "x"}]}
    assert client.post("/api/agent/heartbeat", headers=world.agents["PC-1"], json=bad).status_code == 422


def test_alerts_deduplicated(client, world):
    world.enroll("PC-1")
    world.heartbeat("PC-1", alerts=["Blocked app closed: steam.exe"] * 5)
    assert len(client.get("/api/alerts", headers=world.owner).json()) == 1


def test_screen_status_and_live_frame(client, world):
    did = world.enroll("PC-1")
    world.heartbeat("PC-1")
    a = world.agents["PC-1"]
    assert client.get("/api/agent/screen-status", headers=a).json() == {"live": False, "hq": False,
                                                                        "recording": False, "interval": 60}
    client.post(f"/api/devices/{did}/live", headers=world.owner)
    st = client.get("/api/agent/screen-status", headers=a).json()
    assert st["live"] and st["hq"]
    assert client.get(f"/api/devices/{did}/live.jpg", headers=world.owner).status_code == 404
    assert client.post("/api/agent/live-frame", headers={**a, "Content-Type": "image/jpeg"}, content=jpeg()).status_code == 200
    r = client.get(f"/api/devices/{did}/live.jpg", headers=world.owner)
    assert r.status_code == 200 and r.headers["content-type"] == "image/jpeg" and r.content.startswith(b"\xff\xd8")
    client.delete(f"/api/devices/{did}/live", headers=world.owner)
    st = client.get("/api/agent/screen-status", headers=a).json()
    assert st["live"] and not st["hq"]  # wall-quality keepalive may still run briefly


def test_rejects_non_jpeg_and_oversize(client, world):
    world.enroll("PC-1")
    a = {**world.agents["PC-1"], "Content-Type": "image/jpeg"}
    assert client.post("/api/agent/live-frame", headers=a, content=b"not an image").status_code == 400
    big = b"\xff\xd8" + b"0" * (4 * 1024 * 1024)
    assert client.post("/api/agent/live-frame", headers=a, content=big).status_code == 400


def test_screenshot_only_when_recording(client, world):
    did = world.enroll("PC-1")
    a = {**world.agents["PC-1"], "Content-Type": "image/jpeg"}
    assert client.post("/api/agent/screenshot", headers=a, content=jpeg()).status_code == 403
    client.put(f"/api/devices/{did}/recording", headers=world.owner, json={"enabled": True, "interval": 10})
    assert client.get("/api/agent/screen-status", headers=world.agents["PC-1"]).json()["recording"]
    for _ in range(3):
        assert client.post("/api/agent/screenshot", headers=a, content=jpeg()).status_code == 200
    shots = client.get(f"/api/devices/{did}/screenshots", headers=world.owner).json()
    assert len(shots) == 3
    img = client.get(f"/api/screenshots/{shots[0]['id']}.jpg", headers=world.owner)
    assert img.status_code == 200 and img.content.startswith(b"\xff\xd8")


def test_screenshots_local_day_filter(client, world):
    did = world.enroll("PC-1")
    client.put(f"/api/devices/{did}/recording", headers=world.owner, json={"enabled": True, "interval": 10})
    client.post("/api/agent/screenshot", headers={**world.agents["PC-1"], "Content-Type": "image/jpeg"}, content=jpeg())
    today_local = (datetime.now(timezone.utc) + timedelta(hours=5)).strftime("%Y-%m-%d")
    assert len(client.get(f"/api/devices/{did}/screenshots?date={today_local}&tz_offset=300",
                          headers=world.owner).json()) == 1
    assert client.get(f"/api/devices/{did}/screenshots?date=2001-01-01", headers=world.owner).json() == []
    assert client.get(f"/api/devices/{did}/screenshots?date=bad", headers=world.owner).status_code == 400
