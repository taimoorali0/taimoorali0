from app.core.db import utcnow


def test_rules_crud_and_normalisation(client, world):
    world.enroll("PC-1")
    r = client.post("/api/rules", headers=world.owner, json={"kind": "site", "value": "https://www.Facebook.com/home"})
    assert r.status_code == 200
    client.post("/api/rules", headers=world.owner, json={"kind": "app", "value": "Steam.exe"})
    dup = client.post("/api/rules", headers=world.owner, json={"kind": "site", "value": "facebook.com"})
    assert dup.json()["id"] == r.json()["id"]  # no duplicates
    rules = client.get("/api/rules", headers=world.owner).json()
    assert {(x["kind"], x["value"]) for x in rules} == {("site", "facebook.com"), ("app", "steam.exe")}
    hb = world.heartbeat("PC-1")
    assert hb["blocked_sites"] == ["facebook.com"] and hb["blocked_apps"] == ["steam.exe"]
    assert client.delete(f"/api/rules/{r.json()['id']}", headers=world.owner).status_code == 200
    assert world.heartbeat("PC-1")["blocked_sites"] == []


def test_rule_validation(client, world):
    for body in [{"kind": "site", "value": "nodot"}, {"kind": "app", "value": "notepad"},
                 {"kind": "site", "value": "bad domain.com"}, {"kind": "other", "value": "x.com"},
                 {"kind": "site", "value": "  "}]:
        assert client.post("/api/rules", headers=world.owner, json=body).status_code in (400, 422), body


def test_device_specific_rule(client, world):
    a = world.enroll("PC-A")
    world.enroll("PC-B")
    client.post("/api/rules", headers=world.owner, json={"kind": "site", "value": "netflix.com", "device_id": a})
    assert world.heartbeat("PC-A")["blocked_sites"] == ["netflix.com"]
    assert world.heartbeat("PC-B")["blocked_sites"] == []


def test_teams(client, world):
    t = world.team("Sales")
    assert client.post("/api/teams", headers=world.owner, json={"name": "Sales"}).status_code == 400
    world.enroll("PC-1", team_id=t)
    assert client.get("/api/teams", headers=world.owner).json() == [{"id": t, "name": "Sales", "devices": 1}]
    assert client.delete(f"/api/teams/{t}", headers=world.owner).status_code == 200
    assert client.get("/api/devices", headers=world.owner).json()[0]["team_id"] is None


def test_invite_user_must_change_password(client, world):
    r = client.post("/api/users", headers=world.owner, json={"name": "Ann", "email": "ann@acme.com", "role": "admin"})
    assert r.status_code == 200 and r.json()["temp_password"]
    login = client.post("/api/auth/login", data={"username": "ann@acme.com", "password": r.json()["temp_password"]}).json()
    assert login["must_change_password"] is True
    h = {"Authorization": "Bearer " + login["access_token"]}
    r2 = client.post("/api/me/password", headers=h, json={"current": r.json()["temp_password"], "new": "AnnPass123"})
    assert client.get("/api/me", headers={"Authorization": "Bearer " + r2.json()["token"]}).json()["must_change_password"] is False


def test_user_management_rules(client, world):
    admin = world.user("admin")
    users = {u["email"]: u for u in client.get("/api/users", headers=world.owner).json()}
    owner_id = users["owner@acme.com"]["id"]
    # admin cannot create/modify/remove owners
    assert client.post("/api/users", headers=admin, json={"name": "X", "email": "x@acme.com", "role": "owner"}).status_code == 403
    assert client.patch(f"/api/users/{owner_id}", headers=admin, json={"role": "viewer"}).status_code == 403
    assert client.delete(f"/api/users/{owner_id}", headers=admin).status_code == 403
    # nobody changes own role or deletes themselves
    assert client.patch(f"/api/users/{owner_id}", headers=world.owner, json={"role": "viewer"}).status_code == 400
    assert client.delete(f"/api/users/{owner_id}", headers=world.owner).status_code == 400
    # duplicate email / bad role
    assert client.post("/api/users", headers=world.owner, json={"name": "Y", "email": "admin@acme.com"}).status_code == 400
    assert client.post("/api/users", headers=world.owner, json={"name": "Y", "email": "y@acme.com", "role": "god"}).status_code == 422


def test_role_change_signs_user_out(client, world):
    viewer = world.user("viewer")
    vid = [u for u in client.get("/api/users", headers=world.owner).json() if u["role"] == "viewer"][0]["id"]
    assert client.patch(f"/api/users/{vid}", headers=world.owner, json={"role": "manager"}).json()["role"] == "manager"
    assert client.get("/api/me", headers=viewer).status_code == 401


def test_reset_password_and_delete_user(client, world):
    viewer = world.user("viewer")
    vid = [u for u in client.get("/api/users", headers=world.owner).json() if u["role"] == "viewer"][0]["id"]
    temp = client.post(f"/api/users/{vid}/reset-password", headers=world.owner).json()["temp_password"]
    assert client.get("/api/me", headers=viewer).status_code == 401
    assert client.post("/api/auth/login", data={"username": "viewer@acme.com", "password": temp}).status_code == 200
    assert client.delete(f"/api/users/{vid}", headers=world.owner).status_code == 200
    assert client.post("/api/auth/login", data={"username": "viewer@acme.com", "password": temp}).status_code == 401


def test_company_settings_and_token_rotation(client, world):
    r = client.patch("/api/company", headers=world.owner, json={"name": "Acme Digital", "retention_days": 30})
    assert r.json() == {"name": "Acme Digital", "retention_days": 30}
    assert client.patch("/api/company", headers=world.owner, json={"retention_days": 999}).status_code == 422
    world.enroll("PC-1")
    new = client.post("/api/company/rotate-enroll-token", headers=world.owner).json()["enroll_token"]
    assert new != world.enroll_token
    assert client.post("/api/agent/enroll", json={"enroll_token": world.enroll_token, "hostname": "PC-2"}).status_code == 401
    world.heartbeat("PC-1")  # existing agents keep working


def test_audit_log_records_actions(client, world):
    did = world.enroll("PC-1")
    client.post(f"/api/devices/{did}/commands", headers=world.owner, json={"action": "lock"})
    client.post("/api/rules", headers=world.owner, json={"kind": "site", "value": "x.com"})
    actions = [a["action"] for a in client.get("/api/audit", headers=world.owner).json()]
    assert "Sent lock" in actions and "Blocked site" in actions and "Created workspace" in actions


def test_overview(client, world):
    sales = world.team("Sales")
    world.enroll("PC-1", "Sara", sales)
    world.enroll("PC-2", "Bilal")
    now = utcnow().isoformat()
    world.heartbeat("PC-1", activities=[{"started_at": now, "seconds": 3000, "app": "code.exe"},
                                        {"started_at": now, "seconds": 1000, "app": "chrome.exe", "domain": "youtube.com"},
                                        {"started_at": now, "seconds": 500, "app": "explorer.exe"},
                                        {"started_at": now, "seconds": 900, "app": "x", "idle": True}],
                    alerts=["Tried to open blocked site facebook.com"])
    o = client.get("/api/overview?tz_offset=300", headers=world.owner).json()
    assert o["devices"] == 2 and o["online"] == 1
    assert o["active_seconds"] == 4500 and o["idle_seconds"] == 900
    assert o["productivity"] == 75  # 3000 / (3000 + 1000)
    assert o["categories"] == {"productive": 3000, "unproductive": 1000, "neutral": 500}
    assert sum(o["hourly"]) == 4500 and len(o["hourly"]) == 24
    assert o["top_sites"][0] == {"name": "youtube.com", "seconds": 1000, "category": "unproductive"}
    assert o["people"][0]["name"] == "Sara" and o["people"][0]["score"] == 75
    assert o["alerts_24h"] == 1


def test_overview_empty(client, world):
    o = client.get("/api/overview", headers=world.owner).json()
    assert o["devices"] == 0 and o["productivity"] is None and o["people"] == []
