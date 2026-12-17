"""Warn-then-block logic on the laptop."""
import json

from officeguard_agent import enforce, winapi
from officeguard_agent.activity import domain_from
from officeguard_agent.agent import Agent
from officeguard_agent.config import Config, State
from officeguard_agent.policy import KEEP_GOING, VISIT_GAP, Event, Restrictions, message_for


def item(rid=1, value="youtube.com", status="warn", strikes=0, limit=1, kind="site", mode=None):
    return {"rule_id": rid, "kind": kind, "value": value, "mode": mode or ("block" if status == "blocked" else status),
            "status": status, "strikes": strikes, "limit": limit}


class Clock:
    def __init__(self):
        self.t = 1000.0

    def __call__(self):
        return self.t


def test_warn_once_then_block_on_next_visit():
    c = Clock()
    r = Restrictions([item()], clock=c)
    ev = r.check("chrome.exe", "youtube.com")
    assert [(e.kind, e.strikes) for e in ev] == [("warn", 1)] and r.violations == [1]
    c.t += 5
    assert r.check("chrome.exe", "youtube.com") == []          # same visit: no new strike
    c.t += 5
    assert r.check("excel.exe", "") == []
    c.t += VISIT_GAP + 1                                          # comes back later
    ev = r.check("chrome.exe", "m.youtube.com")                   # sub-domains count too
    assert [e.kind for e in ev] == ["blocked"] and r.blocked_values("site") == {"youtube.com"}
    assert r.violations == [1, 1]
    c.t += 5
    assert [e.kind for e in r.check("chrome.exe", "youtube.com")] == ["close"]  # re-opened: close again


def test_staying_on_a_warned_site_counts_as_another_strike():
    c = Clock()
    r = Restrictions([item(limit=1)], clock=c)
    r.check("chrome.exe", "youtube.com")
    for _ in range(int(KEEP_GOING / 5) - 1):
        c.t += 5
        assert r.check("chrome.exe", "youtube.com") == []
    c.t += 5
    assert [e.kind for e in r.check("chrome.exe", "youtube.com")] == ["blocked"]


def test_limit_and_server_strikes():
    c = Clock()
    r = Restrictions([item(limit=3, strikes=1)], clock=c)    # already warned once earlier
    kinds = []
    for _ in range(3):
        kinds += [(e.kind, e.strikes) for e in r.check("chrome.exe", "youtube.com")]
        c.t += VISIT_GAP + 1
    assert kinds == [("warn", 2), ("warn", 3), ("blocked", 4)]


def test_server_answer_replaces_local_decisions():
    c = Clock()
    r = Restrictions([item()], clock=c)
    r.check("chrome.exe", "youtube.com")
    c.t += VISIT_GAP + 1
    r.check("chrome.exe", "youtube.com")
    assert r.blocked_values("site") == {"youtube.com"}
    r.update([item(strikes=0)])                                   # admin unblocked
    assert r.blocked_values("site") == set() and r.local_strikes == {}
    c.t += VISIT_GAP + 1
    assert [(e.kind, e.strikes) for e in r.check("chrome.exe", "youtube.com")] == [("warn", 1)]


def test_reused_rule_id_starts_fresh():
    c = Clock()
    r = Restrictions([item(1, "youtube.com", "blocked")], clock=c)
    r.check("chrome.exe", "youtube.com")
    r.update([item(1, "facebook.com", "warn")])                   # rule 1 now means something else
    assert [e.kind for e in r.check("chrome.exe", "facebook.com")] == ["warn"]


def test_watch_mode_reports_once_per_visit_without_popup():
    c = Clock()
    r = Restrictions([item(value="linkedin.com", status="watch")], clock=c)
    assert r.check("chrome.exe", "linkedin.com") == []
    c.t += 5
    r.check("chrome.exe", "linkedin.com")
    assert r.violations == [1]
    c.t += VISIT_GAP + 1
    r.check("chrome.exe", "linkedin.com")
    assert r.violations == [1, 1]


def test_apps_warn_then_block():
    c = Clock()
    r = Restrictions([item(value="steam.exe", kind="app")], clock=c)
    assert [e.kind for e in r.check("steam.exe", "")] == ["warn"]
    c.t += VISIT_GAP + 1
    assert [e.kind for e in r.check("steam.exe", "")] == ["blocked"]
    assert r.blocked_values("app") == {"steam.exe"}
    c.t += 5
    assert r.check("steam.exe", "") == []  # blocked apps are closed by the app killer instead


def test_sent_removes_only_what_was_sent():
    r = Restrictions([item()])
    r.violations += [1, 1]
    r.request_access(1, "  for work  ")
    r.sent(1, 0)
    r.request_access(1, "again")
    assert r.violations == [1] and r.requests == [{"rule_id": 1, "reason": "for work"}, {"rule_id": 1, "reason": "again"}]
    r.sent(1, 1)
    assert r.violations == [] and r.requests == [{"rule_id": 1, "reason": "again"}]


def test_messages():
    h, t = message_for(Event("warn", item(limit=1), 1))
    assert h == "Warning 1 of 1" and "BLOCKED" in t and "youtube.com" in t
    h, t = message_for(Event("warn", item(limit=3), 1))
    assert "2 more warning(s)" in t
    h, t = message_for(Event("blocked", item(value="steam.exe", kind="app")))
    assert h == "Blocked" and t.startswith("steam is blocked") and "Only your admin" in t


def test_searching_for_a_site_is_not_visiting_it():
    assert domain_from("chrome.exe", "youtube - Google Search - Google Chrome") == "google.com"
    assert domain_from("msedge.exe", "facebook - Search - Microsoft​ Edge") == "bing.com"
    assert domain_from("chrome.exe", "(3) YouTube - Google Chrome") == "youtube.com"


# ---------- the agent acting on it ----------
class FakeClient:
    def __init__(self, reply):
        self.agent_key, self.reply, self.sent = "k", reply, []

    def heartbeat(self, payload):
        self.sent.append(json.loads(json.dumps(payload)))
        return self.reply


def make_agent(tmp_path, monkeypatch, reply):
    applied, closed = [], []
    monkeypatch.setattr(enforce, "apply_site_blocks", lambda d: applied.append(list(d)) or True)
    monkeypatch.setattr(winapi, "close_tab", lambda title: closed.append(title) or True)
    monkeypatch.setattr("officeguard_agent.agent.data_dir", lambda: tmp_path)
    a = Agent(Config(server="http://x"), State(tmp_path / "s.json"), FakeClient(reply))
    a.dialogs, a.messages = [], []
    a.show_dialog = lambda ev, cb: a.dialogs.append((ev, cb))
    a.show_message = a.messages.append
    a.applied, a.closed = applied, closed
    c = Clock()
    a.restr.clock = c
    return a, c


def test_agent_warns_blocks_closes_tab_and_requests(tmp_path, monkeypatch):
    reply = {"blocked_sites": [], "blocked_apps": [], "commands": [], "restrictions": [item()]}
    a, c = make_agent(tmp_path, monkeypatch, reply)
    a.sync()
    a.tick("chrome.exe", "YouTube - Google Chrome", 0)
    assert a.dialogs[-1][0].kind == "warn" and a.closed == []
    assert a.applied[-1] == []                                    # warning only, nothing blocked
    a.sync()
    assert a.client.sent[-1]["violations"] == [{"rule_id": 1}]
    a.client.reply = {**reply, "restrictions": [item(strikes=1)]}
    a.sync()
    assert a.client.sent[-1]["violations"] == []                  # not sent twice
    c.t += VISIT_GAP + 1
    a.tick("chrome.exe", "YouTube - Google Chrome", 0)
    assert a.dialogs[-1][0].kind == "blocked"
    assert a.applied[-1] == ["youtube.com"]                       # hosts file updated straight away
    assert a.closed == ["YouTube - Google Chrome"]                 # open tab closed
    a.dialogs[-1][1]("Need a training video")                     # employee presses "Request access"
    assert a.last_sync == 0                                       # syncs right away
    a.client.reply = {**reply, "blocked_sites": ["youtube.com"],
                      "restrictions": [item(status="blocked", strikes=2)], "notices": []}
    a.sync()
    assert a.client.sent[-1]["access_requests"] == [{"rule_id": 1, "reason": "Need a training video"}]
    assert a.applied[-1] == ["youtube.com"]
    # admin approves -> site leaves the list, employee is told
    a.client.reply = {**reply, "restrictions": [], "notices": ["Your request was approved: youtube.com is open"]}
    a.sync()
    assert a.applied[-1] == [] and a.messages == ["Your request was approved: youtube.com is open"]
    assert a.client.sent[-1]["access_requests"] == []


def test_idle_or_older_server_keeps_working(tmp_path, monkeypatch):
    a, c = make_agent(tmp_path, monkeypatch, {"blocked_sites": ["youtube.com"], "blocked_apps": [], "commands": []})
    a.sync()
    a.tick("chrome.exe", "YouTube - Google Chrome", 0)
    assert a.alerts == ["Tried to open blocked site youtube.com"] and a.dialogs == []
    a2, _ = make_agent(tmp_path / "b", monkeypatch, {"blocked_sites": [], "blocked_apps": [], "commands": [],
                                                    "restrictions": [item()]})
    a2.sync()
    a2.tick("chrome.exe", "YouTube - Google Chrome", 500)           # idle: nobody is at the computer
    assert a2.dialogs == [] and a2.restr.violations == []
    a2.tick("chrome.exe", "YouTube - Google Chrome", 30)            # watching a video, mouse still: counts
    assert [e[0].kind for e in a2.dialogs] == ["warn"]
