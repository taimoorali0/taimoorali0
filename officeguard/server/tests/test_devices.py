from datetime import timedelta

from app.core.db import SessionLocal, utcnow
from app.models import Command


def test_commands_flow(client, world):
    did = world.enroll("PC-1")
    for action in ["lock", "restart", "shutdown", "logoff"]:
        assert client.post(f"/api/devices/{did}/commands", headers=world.owner, json={"action": action}).status_code == 200
    r = client.post(f"/api/devices/{did}/commands", headers=world.owner, json={"action": "message", "payload": "Hi team"})
    assert r.status_code == 200
    cmds = world.heartbeat("PC-1")["commands"]
    assert [c["action"] for c in cmds] == ["lock", "restart", "shutdown", "logoff", "message"]
    assert cmds[-1]["payload"] == "Hi team"
    assert world.heartbeat("PC-1")["commands"] == []  # delivered only once
    world.heartbeat("PC-1", done_commands=[c["id"] for c in cmds])
    hist = client.get(f"/api/devices/{did}/commands", headers=world.owner).json()
    assert {h["status"] for h in hist} == {"done"} and hist[0]["created_by"] == "Olivia Owner"


def test_command_validation(client, world):
    did = world.enroll("PC-1")
    assert client.post(f"/api/devices/{did}/commands", headers=world.owner, json={"action": "format-disk"}).status_code == 422
    assert client.post(f"/api/devices/{did}/commands", headers=world.owner, json={"action": "message", "payload": " "}).status_code == 400
    assert client.post("/api/devices/9999/commands", headers=world.owner, json={"action": "lock"}).status_code == 404


def test_stale_commands_not_delivered(client, world):
    """A shutdown queued while a laptop was off must not fire hours later."""
    did = world.enroll("PC-1")
    client.post(f"/api/devices/{did}/commands", headers=world.owner, json={"action": "shutdown"})
    with SessionLocal() as db:
        db.query(Command).update({"created_at": utcnow() - timedelta(hours=3)})
        db.commit()
    assert world.heartbeat("PC-1")["commands"] == []
    from app.services.maintenance import run_once
    assert run_once()["commands"] == 1


def test_report(client, world):
    did = world.enroll("PC-1")
    now = utcnow().isoformat()
    world.heartbeat("PC-1", activities=[
        {"started_at": now, "seconds": 600, "app": "chrome.exe", "domain": "github.com"},
        {"started_at": now, "seconds": 300, "app": "chrome.exe", "domain": "youtube.com"},
        {"started_at": now, "seconds": 200, "app": "excel.exe"},
        {"started_at": now, "seconds": 120, "app": "explorer.exe", "idle": True},
    ])
    r = client.get(f"/api/devices/{did}/report?days=1", headers=world.owner).json()
    assert r["active_seconds"] == 1100 and r["idle_seconds"] == 120
    assert r["apps"][0] == {"name": "chrome.exe", "seconds": 900}
    assert [s["name"] for s in r["sites"]] == ["github.com", "youtube.com"]
    assert client.get(f"/api/devices/{did}/report?days=9999", headers=world.owner).status_code == 200


def test_patch_and_delete_device(client, world):
    team = world.team("Sales")
    did = world.enroll("PC-1")
    r = client.patch(f"/api/devices/{did}", headers=world.owner, json={"employee_name": "Sara Khan", "team_id": team})
    assert r.json()["employee_name"] == "Sara Khan" and r.json()["team_id"] == team
    assert client.patch(f"/api/devices/{did}", headers=world.owner, json={"team_id": 999}).status_code == 400
    assert client.patch(f"/api/devices/{did}", headers=world.owner, json={"clear_team": True}).json()["team_id"] is None
    client.put(f"/api/devices/{did}/recording", headers=world.owner, json={"enabled": True})
    from conftest import jpeg
    client.post("/api/agent/screenshot", headers={**world.agents["PC-1"], "Content-Type": "image/jpeg"}, content=jpeg())
    from app.core.config import settings
    files = list(settings.data_dir.rglob("*.jpg"))
    assert files
    assert client.delete(f"/api/devices/{did}", headers=world.owner).status_code == 200
    assert client.get("/api/devices", headers=world.owner).json() == []
    assert not any(f.exists() for f in files)  # recordings removed from disk
    assert client.post("/api/agent/heartbeat", headers=world.agents["PC-1"], json={}).status_code == 401


def test_live_wall(client, world):
    a, b = world.enroll("PC-A"), world.enroll("PC-B")
    world.enroll("PC-OFF")  # never sends heartbeat -> offline
    world.heartbeat("PC-A")
    world.heartbeat("PC-B")
    ids = client.post("/api/live/wall", headers=world.owner).json()["device_ids"]
    assert sorted(ids) == sorted([a, b])
    st = client.get("/api/agent/screen-status", headers=world.agents["PC-A"]).json()
    assert st["live"] and not st["hq"]  # wall uses small frames
    audits = [x["action"] for x in client.get("/api/audit", headers=world.owner).json()]
    assert audits.count("Opened live wall") == 1
    client.post("/api/live/wall", headers=world.owner)  # keep-alive doesn't spam the audit log
    audits = [x["action"] for x in client.get("/api/audit", headers=world.owner).json()]
    assert audits.count("Opened live wall") == 1


def test_live_wall_audited_even_after_single_view(client, world):
    a = world.enroll("PC-A")
    world.heartbeat("PC-A")
    client.post(f"/api/devices/{a}/live", headers=world.owner)   # someone just watched one screen
    client.post("/api/live/wall", headers=world.owner)
    actions = [x["action"] for x in client.get("/api/audit", headers=world.owner).json()]
    assert "Opened live wall" in actions


def test_live_wall_team_filter(client, world):
    sales = world.team("Sales")
    a = world.enroll("PC-A", team_id=sales)
    world.enroll("PC-B")
    world.heartbeat("PC-A"), world.heartbeat("PC-B")
    assert client.post(f"/api/live/wall?team_id={sales}", headers=world.owner).json()["device_ids"] == [a]


def test_recording_validation(client, world):
    did = world.enroll("PC-1")
    assert client.put(f"/api/devices/{did}/recording", headers=world.owner, json={"enabled": True, "interval": 1}).status_code == 422
    assert client.put(f"/api/devices/{did}/recording", headers=world.owner, json={"enabled": True, "interval": 30}).json() == {"enabled": True, "interval": 30}
