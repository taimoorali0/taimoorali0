from conftest import PASSWORD


def test_signup_creates_owner_and_company(client):
    r = client.post("/api/auth/signup", json={"company": "Acme", "name": "Ali", "email": "Ali@Acme.com",
                                              "password": PASSWORD})
    assert r.status_code == 200
    me = client.get("/api/me", headers={"Authorization": "Bearer " + r.json()["token"]}).json()
    assert me["role"] == "owner" and me["email"] == "ali@acme.com"
    assert me["company"]["name"] == "Acme" and me["company"]["plan"] == "free" and me["company"]["max_devices"] == 5
    assert me["company"]["enroll_token"]


def test_signup_validation(client):
    bad = [
        ({"company": "A", "name": "B", "email": "not-an-email", "password": PASSWORD}, 422),
        ({"company": "  ", "name": "B", "email": "a@b.com", "password": PASSWORD}, 422),
        ({"company": "A", "name": "B", "email": "a@b.com", "password": "12345678"}, 400),
        ({"company": "A", "name": "B", "email": "a@b.com", "password": "abcdefgh"}, 400),
        ({"company": "A", "name": "B", "email": "a@b.com", "password": "ab1"}, 400),
    ]
    for body, code in bad:
        r = client.post("/api/auth/signup", json=body)
        assert r.status_code == code, (body, r.text)
        assert isinstance(r.json()["detail"], str)  # readable message for the UI


def test_duplicate_email_rejected(client, world):
    r = client.post("/api/auth/signup", json={"company": "X", "name": "Y", "email": "owner@acme.com",
                                              "password": PASSWORD})
    assert r.status_code == 400


def test_login_success_and_failure(client, world):
    assert client.post("/api/auth/login", data={"username": "owner@acme.com", "password": PASSWORD}).status_code == 200
    assert client.post("/api/auth/login", data={"username": "OWNER@acme.com", "password": PASSWORD}).status_code == 200
    assert client.post("/api/auth/login", data={"username": "owner@acme.com", "password": "Wrong123"}).status_code == 401
    assert client.post("/api/auth/login", data={"username": "nobody@acme.com", "password": PASSWORD}).status_code == 401


def test_login_bruteforce_lockout(client, world):
    codes = [client.post("/api/auth/login", data={"username": "owner@acme.com", "password": "Wrong123"}).status_code
             for _ in range(10)]
    assert codes[:8] == [401] * 8 and codes[8:] == [429, 429]
    # even the right password is refused while locked
    assert client.post("/api/auth/login", data={"username": "owner@acme.com", "password": PASSWORD}).status_code == 429


def test_protected_routes_need_token(client):
    for path in ["/api/me", "/api/devices", "/api/overview", "/api/rules", "/api/alerts", "/api/teams"]:
        assert client.get(path).status_code == 401
    assert client.get("/api/me", headers={"Authorization": "Bearer garbage"}).status_code == 401


def test_password_change_revokes_other_sessions(client, world):
    old = world.owner
    r = client.post("/api/me/password", headers=old, json={"current": PASSWORD, "new": "NewSecret456"})
    assert r.status_code == 200
    assert client.get("/api/me", headers=old).status_code == 401
    assert client.get("/api/me", headers={"Authorization": "Bearer " + r.json()["token"]}).status_code == 200
    assert client.post("/api/auth/login", data={"username": "owner@acme.com", "password": "NewSecret456"}).status_code == 200


def test_password_change_validation(client, world):
    assert client.post("/api/me/password", headers=world.owner, json={"current": "Wrong123", "new": "NewSecret456"}).status_code == 400
    assert client.post("/api/me/password", headers=world.owner, json={"current": PASSWORD, "new": "short"}).status_code == 400


def test_logout_all(client, world):
    assert client.post("/api/me/logout-all", headers=world.owner).status_code == 200
    assert client.get("/api/me", headers=world.owner).status_code == 401
