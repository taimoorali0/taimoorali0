"""End-to-end: real server process + real agent code + real screen capture.
Needs the server code next to the agent (../server) and a display (Windows, or Xvfb on Linux)."""
import io
import os
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import pytest
import requests

SERVER_DIR = Path(__file__).resolve().parents[2] / "server"
pytestmark = pytest.mark.skipif(not SERVER_DIR.exists(), reason="server code not available")


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


@pytest.fixture(scope="module")
def server():
    tmp = tempfile.mkdtemp()
    port = free_port()
    env = {**os.environ, "DATABASE_URL": f"sqlite:///{tmp}/e2e.db", "DATA_DIR": f"{tmp}/data",
           "JWT_SECRET": "e2e-" + "x" * 40, "OG_BACKGROUND_JOBS": "0"}
    p = subprocess.Popen([sys.executable, "-m", "uvicorn", "app.main:app", "--port", str(port)],
                         cwd=SERVER_DIR, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
    url = f"http://127.0.0.1:{port}"
    for _ in range(60):
        try:
            if requests.get(url + "/api/health", timeout=1).ok:
                break
        except requests.ConnectionError:
            time.sleep(0.5)
    else:
        p.kill()
        pytest.fail("server did not start")
    yield url
    p.terminate()
    p.wait(10)


def can_capture():
    try:
        from officeguard_agent.screen import grab_jpeg
        grab_jpeg(320, 40)
        return True
    except Exception:
        return False


def test_full_flow(server, tmp_path, monkeypatch):
    from officeguard_agent import enforce, winapi
    from officeguard_agent.agent import Agent
    from officeguard_agent.client import ServerClient
    from officeguard_agent.config import Config, State
    from officeguard_agent.screen import ScreenWorker

    s = requests.Session()
    tok = s.post(server + "/api/auth/signup", json={"company": "E2E Co", "name": "Admin",
                                                    "email": "e2e@example.com", "password": "E2eSecret1"}).json()["token"]
    H = {"Authorization": "Bearer " + tok}
    enroll = s.get(server + "/api/me", headers=H).json()["company"]["enroll_token"]
    s.post(server + "/api/rules", headers=H, json={"kind": "site", "value": "youtube.com"})

    hosts = tmp_path / "hosts"
    hosts.write_text("127.0.0.1 localhost\n")
    real_apply = enforce.apply_site_blocks
    monkeypatch.setattr(enforce, "apply_site_blocks", lambda d: real_apply(d, hosts))
    monkeypatch.setattr("officeguard_agent.agent.data_dir", lambda: tmp_path)
    executed = []
    monkeypatch.setattr(enforce, "run_command", lambda c: executed.append(c["action"]) or True)

    cfg = Config(server=server, enroll_token=enroll, employee_name="Sara E2E", interval_seconds=5)
    state = State(tmp_path / "state.json")
    agent = Agent(cfg, state, ServerClient(server))
    agent.ensure_enrolled()
    assert state.get("agent_key")
    assert agent.sync()  # startup sync (as Agent.run does) loads the block list
    assert "0.0.0.0 youtube.com" in hosts.read_text()

    # 1. activity + blocked-site alert reach the server
    agent.tick("excel.exe", "Q4 Budget.xlsx - Excel", 0)
    agent.tick("chrome.exe", "YouTube - Google Chrome", 0)
    assert agent.sync("chrome.exe", "YouTube - Google Chrome", 0)
    assert "0.0.0.0 youtube.com" in hosts.read_text()              # website blocked locally
    dev = s.get(server + "/api/devices", headers=H).json()[0]
    assert dev["online"] and dev["employee_name"] == "Sara E2E" and dev["current_app"] == "chrome.exe"
    rep = s.get(f"{server}/api/devices/{dev['id']}/report", headers=H).json()
    assert rep["active_seconds"] == 10 and rep["sites"][0]["name"] == "youtube.com"
    assert "blocked site youtube.com" in s.get(server + "/api/alerts", headers=H).json()[0]["message"]

    # 2. remote command round trip
    s.post(f"{server}/api/devices/{dev['id']}/commands", headers=H, json={"action": "lock"})
    agent.sync()
    assert executed == ["lock"]
    agent.sync()
    assert s.get(f"{server}/api/devices/{dev['id']}/commands", headers=H).json()[0]["status"] == "done"

    # 3. unblocking removes the hosts entry
    rid = s.get(server + "/api/rules", headers=H).json()[0]["id"]
    s.delete(f"{server}/api/rules/{rid}", headers=H)
    agent.sync()
    assert "youtube.com" not in hosts.read_text()

    # 4. live screen + recording with REAL screen capture
    if not can_capture():
        pytest.skip("no display for screen capture")
    worker = ScreenWorker(agent.client)
    s.post(f"{server}/api/devices/{dev['id']}/live", headers=H)
    worker.step()
    img = s.get(f"{server}/api/devices/{dev['id']}/live.jpg", headers=H)
    assert img.status_code == 200 and img.content[:2] == b"\xff\xd8"
    from PIL import Image
    w, h = Image.open(io.BytesIO(img.content)).size
    assert w <= 1280 and h > 0
    s.put(f"{server}/api/devices/{dev['id']}/recording", headers=H, json={"enabled": True, "interval": 5})
    worker.last_status = 0
    worker.step()
    shots = s.get(f"{server}/api/devices/{dev['id']}/screenshots", headers=H).json()
    assert len(shots) == 1
    assert s.get(f"{server}/api/screenshots/{shots[0]['id']}.jpg", headers=H).content[:2] == b"\xff\xd8"
