import json

import pytest

from officeguard_agent import enforce
from officeguard_agent.agent import Agent, OfflineBuffer
from officeguard_agent.client import AuthError
from officeguard_agent.config import Config, State
from officeguard_agent.screen import ScreenWorker


class FakeClient:
    def __init__(self):
        self.agent_key = "k"
        self.sent, self.fail, self.auth_fail = [], False, False
        self.reply = {"blocked_sites": [], "blocked_apps": [], "commands": []}
        self.enrolled = 0

    def heartbeat(self, payload):
        if self.auth_fail:
            raise AuthError("gone")
        if self.fail:
            raise ConnectionError("offline")
        self.sent.append(json.loads(json.dumps(payload)))
        return self.reply

    def enroll(self, *a):
        self.enrolled += 1
        return {"agent_key": "new-key", "device_id": 7}


@pytest.fixture
def agent(tmp_path, monkeypatch):
    applied = []
    monkeypatch.setattr(enforce, "apply_site_blocks", lambda d: applied.append(list(d)) or True)
    monkeypatch.setattr("officeguard_agent.agent.data_dir", lambda: tmp_path)
    cfg = Config(server="http://x", enroll_token="t")
    a = Agent(cfg, State(tmp_path / "state.json"), FakeClient())
    a.state.set(agent_key="k")
    a.applied = applied
    return a


def test_config_load(tmp_path):
    p = tmp_path / "config.json"
    p.write_text('{"server": "https://og.example.com/", "enroll_token": "abc", "custom": 1}')
    c = Config.load(p)
    assert c.server == "https://og.example.com" and c.sync_seconds == 30 and c.extra == {"custom": 1}
    p.write_text('{"server": "og.example.com"}')  # scheme added for addresses typed without it
    assert Config.load(p).server == "http://og.example.com"
    p.write_text('{"server": ""}')
    with pytest.raises(ValueError):
        Config.load(p)
    with pytest.raises(FileNotFoundError):
        Config.load(tmp_path / "missing.json")


def test_state_persists(tmp_path):
    s = State(tmp_path / "s.json")
    s.set(agent_key="abc")
    assert State(tmp_path / "s.json").get("agent_key") == "abc"


def test_sync_sends_activity_and_alerts(agent):
    agent.blocked_sites = ["youtube.com"]
    agent.tick("chrome.exe", "YouTube - Google Chrome", 0)
    agent.tick("chrome.exe", "YouTube - Google Chrome", 0)
    assert agent.sync("chrome.exe", "YouTube", 0)
    p = agent.client.sent[0]
    assert p["activities"][0]["domain"] == "youtube.com" and p["activities"][0]["seconds"] == 10
    assert p["alerts"] == ["Tried to open blocked site youtube.com"]
    assert agent.buffer.items == [] and agent.alerts == []


def test_offline_buffering_then_delivery(agent):
    agent.client.fail = True
    agent.tick("excel.exe", "a", 0)
    assert not agent.sync()
    agent.tick("word.exe", "b", 0)
    assert not agent.sync()
    assert len(agent.buffer.items) == 2 and agent.failures == 2
    assert json.loads(agent.buffer.path.read_text())  # saved to disk
    agent.client.fail = False
    assert agent.sync()
    assert [a["app"] for a in agent.client.sent[0]["activities"]] == ["excel.exe", "word.exe"]
    assert agent.buffer.items == [] and agent.failures == 0


def test_buffer_cap(tmp_path):
    b = OfflineBuffer(tmp_path / "b.json")
    b.add([{"i": i} for i in range(25_000)])
    assert len(b.items) == 20_000 and b.items[-1] == {"i": 24_999}


def test_auth_error_triggers_reenroll(agent):
    agent.client.auth_fail = True
    assert not agent.sync()
    assert agent.state.get("agent_key") is None
    agent.client.auth_fail = False
    agent.ensure_enrolled()
    assert agent.state.get("agent_key") == "new-key" and agent.client.agent_key == "new-key"


def test_policy_and_commands(agent, monkeypatch):
    ran = []
    monkeypatch.setattr(enforce, "run_command", lambda c: ran.append(c["action"]) or True)
    agent.client.reply = {"blocked_sites": ["facebook.com"], "blocked_apps": ["steam.exe"],
                          "commands": [{"id": 11, "action": "lock", "payload": ""}]}
    agent.sync()
    assert agent.applied[-1] == ["facebook.com"] and agent.blocked_apps == {"steam.exe"}
    assert ran == ["lock"] and agent.done_commands == [11]
    agent.client.reply = {"blocked_sites": ["facebook.com"], "blocked_apps": ["steam.exe"], "commands": []}
    agent.sync()
    assert agent.client.sent[-1]["done_commands"] == [11]  # reported back
    assert agent.done_commands == []
    assert len(agent.applied) == 1  # hosts not rewritten when nothing changed


class FakeScreenClient:
    def __init__(self, status):
        self.status, self.uploads = status, []

    def screen_status(self):
        return self.status

    def upload(self, kind, jpeg):
        self.uploads.append((kind, jpeg))


def test_screen_worker_modes():
    t = [1000.0]
    grabbed = []
    grab = lambda w, q: grabbed.append(w) or b"\xff\xd8jpeg"
    c = FakeScreenClient({"live": True, "hq": True, "recording": False, "interval": 60})
    w = ScreenWorker(c, grab=grab, clock=lambda: t[0], sleep=lambda s: None)
    for _ in range(3):
        w.step()
        t[0] += 1
    assert [k for k, _ in c.uploads] == ["live"] * 3 and grabbed == [1280] * 3   # full view: every second, large
    c.status = {"live": True, "hq": False, "recording": False, "interval": 60}
    c.uploads.clear(), grabbed.clear()
    t[0] += 10
    for _ in range(6):
        w.step()
        t[0] += 1
    assert len(c.uploads) == 2 and set(grabbed) == {640}                       # wall: every 3s, small
    c.status = {"live": False, "hq": False, "recording": True, "interval": 30}
    c.uploads.clear(), grabbed.clear()
    t[0] += 10
    for _ in range(61):
        w.step()
        t[0] += 1
    assert [k for k, _ in c.uploads] == ["shot"] * 3 and set(grabbed) == {1600}  # recording every 30s
