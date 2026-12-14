import subprocess
import sys
import time

import pytest

from officeguard_agent import enforce
from officeguard_agent.enforce import MARK_END, MARK_START, apply_site_blocks, kill_blocked_apps, render_hosts

ORIGINAL = "127.0.0.1 localhost\n# my own entry\n10.0.0.5 intranet\n"


def test_render_hosts_adds_and_removes_block():
    out = render_hosts(ORIGINAL, ["facebook.com"])
    assert out.startswith(ORIGINAL.rstrip("\n"))
    assert "0.0.0.0 facebook.com" in out and "0.0.0.0 www.facebook.com" in out and "0.0.0.0 m.facebook.com" in out
    assert out.count(MARK_START) == 1
    again = render_hosts(out, ["facebook.com", "youtube.com"])
    assert again.count(MARK_START) == 1 and "youtube.com" in again
    cleaned = render_hosts(again, [])
    assert cleaned.strip() == ORIGINAL.strip() and MARK_END not in cleaned  # user entries preserved


def test_apply_site_blocks_on_file(tmp_path):
    hosts = tmp_path / "hosts"
    hosts.write_text(ORIGINAL)
    assert apply_site_blocks(["tiktok.com"], hosts)
    assert "0.0.0.0 tiktok.com" in hosts.read_text()
    assert apply_site_blocks([], hosts)
    assert hosts.read_text().strip() == ORIGINAL.strip()


def test_apply_site_blocks_permission_denied(tmp_path, monkeypatch):
    hosts = tmp_path / "hosts"
    hosts.write_text(ORIGINAL)
    monkeypatch.setattr(type(hosts), "write_text", lambda *a, **k: (_ for _ in ()).throw(PermissionError()))
    assert apply_site_blocks(["x.com"], hosts) is False


@pytest.mark.skipif(sys.platform == "win32", reason="uses a posix 'sleep' process")
def test_kill_blocked_apps():
    p = subprocess.Popen(["sleep", "30"])
    time.sleep(0.2)
    killed = kill_blocked_apps({"sleep"})
    assert "sleep" in killed
    p.wait(timeout=5)
    assert kill_blocked_apps(set()) == []


def test_protected_processes_never_killed():
    assert "explorer.exe" in enforce.PROTECTED and "officeguard.exe" in enforce.PROTECTED
    assert kill_blocked_apps({"explorer.exe", "csrss.exe"}) == []


def test_run_command_dispatch(monkeypatch):
    calls = []
    monkeypatch.setattr(enforce.winapi, "run", lambda cmd: calls.append(cmd) or True)
    monkeypatch.setattr(enforce.winapi, "message_box", lambda text, *a: calls.append(["msg", text]))
    # never lock / sign out the machine running the tests
    monkeypatch.setattr(enforce.winapi, "lock_workstation", lambda: calls.append(["lock"]) or True)
    monkeypatch.setattr(enforce.winapi, "logoff", lambda: calls.append(["logoff"]) or True)
    assert enforce.run_command({"id": 1, "action": "restart"})
    assert enforce.run_command({"id": 2, "action": "shutdown"})
    assert enforce.run_command({"id": 3, "action": "message", "payload": "Hello"})
    assert enforce.run_command({"id": 4, "action": "lock"})
    assert enforce.run_command({"id": 5, "action": "logoff"})
    assert not enforce.run_command({"id": 6, "action": "rm -rf"})
    time.sleep(0.1)
    assert calls[0][:2] == ["shutdown", "/r"] and calls[1][:2] == ["shutdown", "/s"] and ["msg", "Hello"] in calls
    assert ["lock"] in calls and ["logoff"] in calls
