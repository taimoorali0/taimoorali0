"""Warn-then-block rules, per-person unblock / allow, access requests."""
from datetime import timedelta

from app.core.db import SessionLocal, utcnow
from app.models import RuleState
from conftest import World


def rule(w, value, mode="warn", limit=1, kind="site", device_id=None):
    r = w.c.post("/api/rules", headers=w.owner, json={"kind": kind, "value": value, "mode": mode,
                                                      "warn_limit": limit, "device_id": device_id})
    assert r.status_code == 200, r.text
    return r.json()["id"]


def restr(hb, value):
    return next(x for x in hb["restrictions"] if x["value"] == value)


def alerts(w):
    return [a for a in w.c.get("/api/alerts", headers=w.owner).json()]


def test_warn_once_then_block_then_admin_unblocks(world):
    w = world
    d = w.enroll("PC-1", "Sara")
    rid = rule(w, "youtube.com", "warn", 1)

    hb = w.heartbeat("PC-1")
    assert hb["blocked_sites"] == []  # not blocked yet: warn first
    assert restr(hb, "youtube.com") == {"rule_id": rid, "kind": "site", "value": "youtube.com", "mode": "warn",
                                        "status": "warn", "strikes": 0, "limit": 1}

    # 1st visit -> warning, admin sees a warning-level alert
    hb = w.heartbeat("PC-1", violations=[{"rule_id": rid}])
    assert restr(hb, "youtube.com")["status"] == "warn" and restr(hb, "youtube.com")["strikes"] == 1
    assert hb["blocked_sites"] == []
    a = alerts(w)[0]
    assert a["level"] == "warning" and "Warning 1 of 1" in a["message"] and a["device"] == "Sara"

    # 2nd visit -> blocked on this computer, critical alert
    hb = w.heartbeat("PC-1", violations=[{"rule_id": rid}])
    assert hb["blocked_sites"] == ["youtube.com"] and restr(hb, "youtube.com")["status"] == "blocked"
    a = alerts(w)[0]
    assert a["level"] == "critical" and "now BLOCKED" in a["message"]

    # more attempts keep alerting but don't add strikes
    w.heartbeat("PC-1", violations=[{"rule_id": rid}])
    assert "Tried to open blocked youtube.com" in alerts(w)[0]["message"]

    # admin sees it on the device and unblocks it for this person only
    st = next(x for x in w.c.get(f"/api/devices/{d}/restrictions", headers=w.owner).json() if x["rule_id"] == rid)
    assert st["status"] == "blocked" and st["strikes"] == 2 and st["blocked_at"]
    r = w.c.post(f"/api/devices/{d}/restrictions/{rid}", headers=w.owner, json={"action": "unblock"})
    assert r.status_code == 200 and r.json()["status"] == "warn" and r.json()["strikes"] == 0
    hb = w.heartbeat("PC-1")
    assert hb["blocked_sites"] == [] and restr(hb, "youtube.com")["strikes"] == 0
    assert "Unblocked for one person" in [x["action"] for x in w.c.get("/api/audit", headers=w.owner).json()]


def test_block_is_per_person(world):
    w = world
    w.enroll("PC-1", "Sara")
    w.enroll("PC-2", "Ali")
    rid = rule(w, "facebook.com", "warn", 1)
    for _ in range(2):
        w.heartbeat("PC-1", violations=[{"rule_id": rid}])
    assert w.heartbeat("PC-1")["blocked_sites"] == ["facebook.com"]
    assert w.heartbeat("PC-2")["blocked_sites"] == []  # Ali was never warned
    assert restr(w.heartbeat("PC-2"), "facebook.com")["strikes"] == 0


def test_warn_limit_three(world):
    w = world
    w.enroll("PC-1")
    rid = rule(w, "netflix.com", "warn", 3)
    statuses = [restr(w.heartbeat("PC-1", violations=[{"rule_id": rid}]), "netflix.com")["status"] for _ in range(4)]
    assert statuses == ["warn", "warn", "warn", "blocked"]


def test_block_mode_and_alert_mode(world):
    w = world
    w.enroll("PC-1")
    b = rule(w, "tiktok.com", "block")
    a = rule(w, "linkedin.com", "alert")
    hb = w.heartbeat("PC-1", violations=[{"rule_id": a}, {"rule_id": b}])
    assert hb["blocked_sites"] == ["tiktok.com"]  # alert mode is never blocked
    assert restr(hb, "linkedin.com")["status"] == "watch"
    msgs = {x["message"]: x["level"] for x in alerts(w)}
    assert msgs["Opened linkedin.com (monitored)"] == "warning"
    assert msgs["Tried to open blocked tiktok.com"] == "critical"


def test_admin_allows_for_a_while_then_it_expires(world):
    w = world
    d = w.enroll("PC-1", "Sara")
    rid = rule(w, "youtube.com", "block")
    r = w.c.post(f"/api/devices/{d}/restrictions/{rid}", headers=w.owner, json={"action": "allow", "minutes": 60})
    assert r.json()["status"] == "allowed" and r.json()["allowed_by"] == "Olivia Owner"
    hb = w.heartbeat("PC-1")
    assert hb["blocked_sites"] == [] and not [x for x in hb["restrictions"] if x["value"] == "youtube.com"]
    # visits while allowed don't count
    w.heartbeat("PC-1", violations=[{"rule_id": rid}])
    assert not any("youtube" in x["message"] for x in alerts(w))
    # time passes -> blocked again
    with SessionLocal() as db:
        st = db.query(RuleState).filter_by(rule_id=rid).one()
        st.allowed_until = utcnow() - timedelta(minutes=1)
        db.commit()
    assert w.heartbeat("PC-1")["blocked_sites"] == ["youtube.com"]
    # allow always, then revoke
    w.c.post(f"/api/devices/{d}/restrictions/{rid}", headers=w.owner, json={"action": "allow"})
    assert w.heartbeat("PC-1")["blocked_sites"] == []
    w.c.post(f"/api/devices/{d}/restrictions/{rid}", headers=w.owner, json={"action": "revoke"})
    assert w.heartbeat("PC-1")["blocked_sites"] == ["youtube.com"]


def test_access_request_approve_and_deny(world):
    w = world
    d = w.enroll("PC-1", "Sara")
    rid = rule(w, "youtube.com", "block")
    w.heartbeat("PC-1", access_requests=[{"rule_id": rid, "reason": "Training video from HR"}])
    w.heartbeat("PC-1", access_requests=[{"rule_id": rid, "reason": "Training video from HR"}])  # no duplicate
    reqs = w.c.get("/api/access-requests", headers=w.owner).json()
    assert len(reqs) == 1 and reqs[0]["reason"] == "Training video from HR" and reqs[0]["device"] == "Sara"
    assert any("Asks to open youtube.com" in a["message"] for a in alerts(w))

    r = w.c.post(f"/api/access-requests/{reqs[0]['id']}", headers=w.owner, json={"approve": True, "minutes": 30})
    assert r.json()["status"] == "approved"
    hb = w.heartbeat("PC-1")
    assert hb["blocked_sites"] == []
    assert hb["notices"] == ["Your request was approved: youtube.com is open for you (30 min)."]
    assert w.heartbeat("PC-1")["notices"] == []  # told once
    assert w.c.post(f"/api/access-requests/{reqs[0]['id']}", headers=w.owner,
                    json={"approve": False}).status_code == 400  # already decided
    assert w.c.get("/api/access-requests", headers=w.owner).json() == []
    assert len(w.c.get("/api/access-requests?status=all", headers=w.owner).json()) == 1

    w.heartbeat("PC-1", access_requests=[{"rule_id": rid, "reason": "again"}])
    req = w.c.get("/api/access-requests", headers=w.owner).json()[0]
    w.c.post(f"/api/access-requests/{req['id']}", headers=w.owner, json={"approve": False})
    assert w.heartbeat("PC-1")["notices"] == ["Your request to open youtube.com was not approved."]


def test_only_admins_can_unblock_or_approve(client):
    w = World(client)
    sales = w.team("Sales")
    d = w.enroll("PC-1", "Sara", sales)
    rid = rule(w, "youtube.com", "warn")
    w.heartbeat("PC-1", access_requests=[{"rule_id": rid, "reason": "pls"}])
    req = client.get("/api/access-requests", headers=w.owner).json()[0]["id"]
    for role in ("manager", "viewer"):
        h = w.user(role, sales)
        assert client.get(f"/api/devices/{d}/restrictions", headers=h).status_code == 200  # may see
        assert len(client.get("/api/access-requests", headers=h).json()) == 1
        assert client.post(f"/api/devices/{d}/restrictions/{rid}", headers=h,
                           json={"action": "unblock"}).status_code == 403
        assert client.post(f"/api/access-requests/{req}", headers=h, json={"approve": True}).status_code == 403
        assert client.patch(f"/api/rules/{rid}", headers=h, json={"mode": "block"}).status_code == 403
    admin = w.user("admin")
    assert client.post(f"/api/access-requests/{req}", headers=admin, json={"approve": True}).status_code == 200


def test_tenant_isolation_for_restrictions(client):
    a = World(client)
    b = World(client, email="boss@other.com", company="Other")
    da = a.enroll("PC-A")
    rid = rule(a, "youtube.com", "warn")
    a.heartbeat("PC-A", access_requests=[{"rule_id": rid, "reason": "x"}])
    req = client.get("/api/access-requests", headers=a.owner).json()[0]["id"]
    b.enroll("PC-B")
    # another company's agent can't use our rule ids
    hb = b.heartbeat("PC-B", violations=[{"rule_id": rid}], access_requests=[{"rule_id": rid}])
    assert hb["restrictions"] == [] and client.get("/api/alerts", headers=b.owner).json() == []
    assert client.get(f"/api/devices/{da}/restrictions", headers=b.owner).status_code == 404
    assert client.post(f"/api/devices/{da}/restrictions/{rid}", headers=b.owner,
                       json={"action": "unblock"}).status_code == 404
    assert client.post(f"/api/access-requests/{req}", headers=b.owner, json={"approve": True}).status_code == 404
    assert client.get("/api/access-requests", headers=b.owner).json() == []


def test_device_only_rule_and_mode_change(world):
    w = world
    d1 = w.enroll("PC-1")
    w.enroll("PC-2")
    rid = rule(w, "steam.exe", "warn", 2, kind="app", device_id=d1)
    assert [x["value"] for x in w.heartbeat("PC-1")["restrictions"]] == ["steam.exe"]
    assert w.heartbeat("PC-2")["restrictions"] == []
    assert w.c.patch(f"/api/rules/{rid}", headers=w.owner, json={"mode": "block"}).status_code == 200
    assert w.heartbeat("PC-1")["blocked_apps"] == ["steam.exe"]
    rules = w.c.get("/api/rules", headers=w.owner).json()
    assert rules[0]["mode"] == "block" and rules[0]["warn_limit"] == 2
    # re-adding with another mode updates it instead of duplicating
    rule(w, "steam.exe", "alert", kind="app", device_id=d1)
    assert len(w.c.get("/api/rules", headers=w.owner).json()) == 1
    assert w.heartbeat("PC-1")["blocked_apps"] == []


def test_deleting_rule_or_device_cleans_up(world):
    w = world
    d = w.enroll("PC-1")
    rid = rule(w, "youtube.com", "warn")
    w.heartbeat("PC-1", violations=[{"rule_id": rid}], access_requests=[{"rule_id": rid}])
    assert w.c.delete(f"/api/rules/{rid}", headers=w.owner).status_code == 200
    with SessionLocal() as db:
        assert db.query(RuleState).count() == 0
    assert w.c.get("/api/access-requests", headers=w.owner).json() == []
    rid = rule(w, "x.com", "warn")
    w.heartbeat("PC-1", violations=[{"rule_id": rid}])
    assert w.c.delete(f"/api/devices/{d}", headers=w.owner).status_code == 200
    with SessionLocal() as db:
        assert db.query(RuleState).count() == 0


def test_alerts_after_id_for_live_notifications(world):
    w = world
    w.enroll("PC-1")
    rid = rule(w, "youtube.com", "alert")
    w.heartbeat("PC-1", violations=[{"rule_id": rid}])
    last = alerts(w)[0]["id"]
    assert w.c.get(f"/api/alerts?after_id={last}", headers=w.owner).json() == []
    w.heartbeat("PC-1", violations=[{"rule_id": rid}])
    new = w.c.get(f"/api/alerts?after_id={last}", headers=w.owner).json()
    assert len(new) == 1 and new[0]["id"] > last
