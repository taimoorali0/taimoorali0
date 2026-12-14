import io
import os
import sys
import tempfile
from pathlib import Path

_tmp = tempfile.mkdtemp(prefix="og-test-")
os.environ.setdefault("DATABASE_URL", f"sqlite:///{_tmp}/test.db")
os.environ["DATA_DIR"] = f"{_tmp}/data"
os.environ["OG_BACKGROUND_JOBS"] = "0"
os.environ.setdefault("JWT_SECRET", "test-secret-" + "x" * 40)
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from PIL import Image  # noqa: E402

from app.core.db import Base, engine  # noqa: E402
from app.core.security import limiter  # noqa: E402
from app.main import app  # noqa: E402
from app.services import live  # noqa: E402

PASSWORD = "Secret123"


@pytest.fixture(autouse=True)
def fresh_db():
    Base.metadata.drop_all(engine)
    Base.metadata.create_all(engine)
    limiter.reset()
    live._frames.clear()
    from app.routers import devices as _d
    _d._wall_sessions.clear()
    import shutil
    from app.core.config import settings
    shutil.rmtree(settings.data_dir, ignore_errors=True)
    settings.data_dir.mkdir(parents=True)
    yield


@pytest.fixture
def client():
    return TestClient(app)


def jpeg(color="blue", size=(64, 36)) -> bytes:
    b = io.BytesIO()
    Image.new("RGB", size, color).save(b, "JPEG")
    return b.getvalue()


class World:
    """Helper that builds a company with users, teams and enrolled devices."""

    def __init__(self, client: TestClient, email="owner@acme.com", company="Acme"):
        self.c = client
        r = client.post("/api/auth/signup", json={"company": company, "name": "Olivia Owner",
                                                  "email": email, "password": PASSWORD})
        assert r.status_code == 200, r.text
        self.owner = {"Authorization": "Bearer " + r.json()["token"]}
        self.me = client.get("/api/me", headers=self.owner).json()
        self.enroll_token = self.me["company"]["enroll_token"]
        self.agents: dict[str, dict] = {}
        self.device_ids: dict[str, int] = {}

    def team(self, name):
        return self.c.post("/api/teams", headers=self.owner, json={"name": name}).json()["id"]

    def enroll(self, hostname, employee="", team_id=None):
        r = self.c.post("/api/agent/enroll", json={"enroll_token": self.enroll_token, "hostname": hostname,
                                                   "employee_name": employee, "agent_version": "1.0.0"})
        assert r.status_code == 200, r.text
        self.agents[hostname] = {"X-Agent-Key": r.json()["agent_key"]}
        self.device_ids[hostname] = r.json()["device_id"]
        if team_id:
            self.c.patch(f"/api/devices/{r.json()['device_id']}", headers=self.owner, json={"team_id": team_id})
        return r.json()["device_id"]

    def heartbeat(self, hostname, **body):
        r = self.c.post("/api/agent/heartbeat", headers=self.agents[hostname], json=body)
        assert r.status_code == 200, r.text
        return r.json()

    def user(self, role, team_id=None, email=None):
        email = email or f"{role}{team_id or ''}@acme.com"
        r = self.c.post("/api/users", headers=self.owner,
                        json={"name": role.title() + " User", "email": email, "role": role, "team_id": team_id})
        assert r.status_code == 200, r.text
        tok = self.c.post("/api/auth/login", data={"username": email, "password": r.json()["temp_password"]})
        return {"Authorization": "Bearer " + tok.json()["access_token"]}


@pytest.fixture
def world(client):
    return World(client)
