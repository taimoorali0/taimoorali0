"""Role matrix and tenant isolation - the most important security tests."""
from conftest import World, jpeg


def setup(client):
    w = World(client)
    sales, eng = w.team("Sales"), w.team("Engineering")
    s = w.enroll("PC-SALES", "Sara", sales)
    e = w.enroll("PC-ENG", "Hina", eng)
    for h in ("PC-SALES", "PC-ENG"):
        w.heartbeat(h)
    return w, s, e, sales


def test_manager_scoped_to_team(client):
    w, s, e, sales = setup(client)
    m = w.user("manager", sales)
    assert [d["id"] for d in client.get("/api/devices", headers=m).json()] == [s]
    assert client.post(f"/api/devices/{s}/commands", headers=m, json={"action": "lock"}).status_code == 200
    assert client.post(f"/api/devices/{e}/commands", headers=m, json={"action": "lock"}).status_code == 404
    assert client.get(f"/api/devices/{e}/report", headers=m).status_code == 404
    assert client.post(f"/api/devices/{e}/live", headers=m).status_code == 404
    assert client.post(f"/api/devices/{s}/live", headers=m).status_code == 200
    assert client.post("/api/live/wall", headers=m).json()["device_ids"] == [s]
    assert client.get("/api/overview", headers=m).json()["devices"] == 1


def test_manager_cannot_administer(client):
    w, s, e, sales = setup(client)
    m = w.user("manager", sales)
    assert client.post("/api/rules", headers=m, json={"kind": "site", "value": "x.com"}).status_code == 403
    assert client.get("/api/users", headers=m).status_code == 403
    assert client.post("/api/teams", headers=m, json={"name": "X"}).status_code == 403
    assert client.get("/api/audit", headers=m).status_code == 403
    assert client.patch("/api/company", headers=m, json={"name": "X"}).status_code == 403
    assert client.delete(f"/api/devices/{s}", headers=m).status_code == 403
    assert client.put(f"/api/devices/{s}/recording", headers=m, json={"enabled": True}).status_code == 403
    assert client.get("/api/me", headers=m).json()["company"]["enroll_token"] is None


def test_manager_cannot_see_other_team_screenshots(client):
    w, s, e, sales = setup(client)
    client.put(f"/api/devices/{e}/recording", headers=w.owner, json={"enabled": True})
    client.post("/api/agent/screenshot", headers={**w.agents["PC-ENG"], "Content-Type": "image/jpeg"}, content=jpeg())
    shot = client.get(f"/api/devices/{e}/screenshots", headers=w.owner).json()[0]["id"]
    m = w.user("manager", sales)
    assert client.get(f"/api/screenshots/{shot}.jpg", headers=m).status_code == 404


def test_viewer_read_only(client):
    w, s, e, sales = setup(client)
    v = w.user("viewer")
    assert len(client.get("/api/devices", headers=v).json()) == 2
    assert client.get(f"/api/devices/{s}/report", headers=v).status_code == 200
    assert client.get("/api/overview", headers=v).status_code == 200
    for method, path, body in [("post", f"/api/devices/{s}/commands", {"action": "lock"}),
                               ("post", f"/api/devices/{s}/live", None), ("post", "/api/live/wall", None),
                               ("get", f"/api/devices/{s}/live.jpg", None),
                               ("get", f"/api/devices/{s}/screenshots", None),
                               ("post", "/api/rules", {"kind": "site", "value": "x.com"})]:
        r = getattr(client, method)(path, headers=v, **({"json": body} if body else {}))
        assert r.status_code == 403, (path, r.status_code)


def test_viewer_with_team_scoped(client):
    w, s, e, sales = setup(client)
    v = w.user("viewer", sales)
    assert [d["id"] for d in client.get("/api/devices", headers=v).json()] == [s]


def test_tenant_isolation(client):
    w, s, e, sales = setup(client)
    client.put(f"/api/devices/{s}/recording", headers=w.owner, json={"enabled": True})
    client.post("/api/agent/screenshot", headers={**w.agents["PC-SALES"], "Content-Type": "image/jpeg"}, content=jpeg())
    client.post("/api/agent/live-frame", headers={**w.agents["PC-SALES"], "Content-Type": "image/jpeg"}, content=jpeg())
    shot = client.get(f"/api/devices/{s}/screenshots", headers=w.owner).json()[0]["id"]
    rule = client.post("/api/rules", headers=w.owner, json={"kind": "site", "value": "x.com"}).json()["id"]
    users = client.get("/api/users", headers=w.owner).json()

    other = World(client, email="boss@other.com", company="Other Co")
    h = other.owner
    assert client.get("/api/devices", headers=h).json() == []
    assert client.get("/api/rules", headers=h).json() == []
    assert client.get("/api/alerts", headers=h).json() == []
    assert client.get("/api/teams", headers=h).json() == []
    assert len(client.get("/api/users", headers=h).json()) == 1
    for method, path in [("get", f"/api/devices/{s}/report"), ("get", f"/api/devices/{s}/live.jpg"),
                         ("get", f"/api/screenshots/{shot}.jpg"), ("post", f"/api/devices/{s}/live"),
                         ("delete", f"/api/devices/{s}"), ("delete", f"/api/rules/{rule}"),
                         ("delete", f"/api/users/{users[0]['id']}"), ("delete", f"/api/teams/{sales}")]:
        assert getattr(client, method)(path, headers=h).status_code in (404, 400), path
    assert client.post(f"/api/devices/{s}/commands", headers=h, json={"action": "shutdown"}).status_code == 404
    assert client.patch(f"/api/devices/{s}", headers=h, json={"team_id": sales}).status_code == 404
    assert client.get("/api/overview", headers=h).json()["devices"] == 0
