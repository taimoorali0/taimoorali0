"""OfficeGuard Windows agent.

Runs on each company laptop (as Administrator / service). It:
  * records which app + window is in focus and for how long, plus idle time
  * detects the website from the browser window title
  * blocks websites (hosts file) and apps (kills blocked processes)
  * executes remote commands: lock, restart, shutdown, logoff, message
  * live screen view + optional screen recording (see screen.py)
  * shows a visible notice so employees know monitoring is active
"""
import ctypes
import json
import os
import platform
import re
import socket
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import psutil
import requests

IS_WIN = sys.platform == "win32"
if IS_WIN:
    import win32gui
    import win32process

BASE = Path(sys.executable).parent if getattr(sys, "frozen", False) else Path(__file__).parent
CONFIG = BASE / "config.json"
STATE = BASE / "state.json"
HOSTS = Path(r"C:\Windows\System32\drivers\etc\hosts") if IS_WIN else Path("/etc/hosts")
MARK_START, MARK_END = "# >>> OfficeGuard >>>", "# <<< OfficeGuard <<<"
BROWSERS = {"chrome.exe", "msedge.exe", "firefox.exe", "brave.exe", "opera.exe"}
DOMAIN_RE = re.compile(r"\b((?:[a-z0-9-]+\.)+(?:com|net|org|io|pk|co|tv|me|app|dev|gov|edu|info|uk|in))\b", re.I)
KNOWN_TITLES = {"youtube": "youtube.com", "facebook": "facebook.com", "instagram": "instagram.com",
                "whatsapp": "web.whatsapp.com", "netflix": "netflix.com", "gmail": "mail.google.com",
                "linkedin": "linkedin.com", "twitter": "x.com", " / x": "x.com", "tiktok": "tiktok.com",
                "reddit": "reddit.com", "chatgpt": "chatgpt.com"}
PROTECTED = {"system", "explorer.exe", "csrss.exe", "winlogon.exe", "services.exe", "lsass.exe", "officeguard.exe"}


def load(p, default):
    try:
        return json.loads(p.read_text())
    except Exception:
        return default


# ---------- Activity sensing ----------
class LASTINPUTINFO(ctypes.Structure):
    _fields_ = [("cbSize", ctypes.c_uint), ("dwTime", ctypes.c_uint)]


def idle_seconds() -> int:
    if not IS_WIN:
        return 0
    info = LASTINPUTINFO(cbSize=ctypes.sizeof(LASTINPUTINFO))
    ctypes.windll.user32.GetLastInputInfo(ctypes.byref(info))
    return (ctypes.windll.kernel32.GetTickCount() - info.dwTime) // 1000


def foreground():
    """Return (exe_name, window_title)."""
    if not IS_WIN:
        return "unknown", ""
    try:
        hwnd = win32gui.GetForegroundWindow()
        title = win32gui.GetWindowText(hwnd)
        _, pid = win32process.GetWindowThreadProcessId(hwnd)
        return psutil.Process(pid).name().lower(), title
    except Exception:
        return "unknown", ""


def domain_from(app: str, title: str) -> str:
    if app not in BROWSERS or not title:
        return ""
    m = DOMAIN_RE.search(title)
    if m:
        return m.group(1).lower().removeprefix("www.")
    low = title.lower()
    for key, dom in KNOWN_TITLES.items():
        if key in low:
            return dom
    return ""


# ---------- Enforcement ----------
def apply_site_blocks(domains):
    try:
        text = HOSTS.read_text(encoding="utf-8", errors="ignore")
    except Exception:
        return
    text = re.sub(re.escape(MARK_START) + r".*?" + re.escape(MARK_END) + r"\n?", "", text, flags=re.S)
    if domains:
        lines = []
        for d in domains:
            for h in {d, "www." + d}:
                lines += [f"0.0.0.0 {h}", f":: {h}"]
        text = text.rstrip("\n") + f"\n{MARK_START}\n" + "\n".join(lines) + f"\n{MARK_END}\n"
    try:
        HOSTS.write_text(text, encoding="utf-8")
        if IS_WIN:
            subprocess.run(["ipconfig", "/flushdns"], capture_output=True)
    except PermissionError:
        print("Run agent as Administrator to block websites")


def kill_blocked_apps(blocked) -> list[str]:
    killed = []
    if not blocked:
        return killed
    for p in psutil.process_iter(["name"]):
        name = (p.info["name"] or "").lower()
        if name in blocked and name not in PROTECTED:
            try:
                p.kill()
                killed.append(name)
            except Exception:
                pass
    return killed


def notify(msg: str):
    if IS_WIN:
        ctypes.windll.user32.MessageBoxW(0, msg, "OfficeGuard - Message from Admin", 0x40 | 0x40000)
    else:
        print("MESSAGE:", msg)


def run_command(cmd) -> bool:
    a = cmd["action"]
    if not IS_WIN:
        print("Would run:", a)
        return True
    if a == "lock":
        ctypes.windll.user32.LockWorkStation()
    elif a == "restart":
        subprocess.run(["shutdown", "/r", "/t", "30", "/c", "Restart requested by IT admin"])
    elif a == "shutdown":
        subprocess.run(["shutdown", "/s", "/t", "30", "/c", "Shutdown requested by IT admin"])
    elif a == "logoff":
        subprocess.run(["shutdown", "/l"])
    elif a == "message":
        import threading
        threading.Thread(target=notify, args=(cmd.get("payload") or "",), daemon=True).start()
    else:
        return False
    return True


# ---------- Main loop ----------
def main():
    cfg = load(CONFIG, None)
    if not cfg:
        sys.exit(f"Missing {CONFIG}. Copy config.example.json to config.json")
    server = cfg["server"].rstrip("/")
    state = load(STATE, {})
    if "agent_key" not in state:
        r = requests.post(f"{server}/api/agent/enroll", json={
            "enroll_token": cfg["enroll_token"], "hostname": socket.gethostname(),
            "employee_name": cfg.get("employee_name", ""), "os": f"{platform.system()} {platform.release()}"},
            timeout=15)
        r.raise_for_status()
        state = r.json()
        STATE.write_text(json.dumps(state))
    headers = {"X-Agent-Key": state["agent_key"]}

    import threading
    from screen import screen_loop
    threading.Thread(target=screen_loop, args=(server, headers), daemon=True).start()

    interval, sync_every = cfg.get("interval_seconds", 5), cfg.get("sync_seconds", 30)
    if IS_WIN:
        import threading
        threading.Thread(target=notify, daemon=True, args=(
            "This company laptop is monitored by OfficeGuard (apps, websites, active time, screen) "
            "according to company IT policy.",)).start()

    buffer, alerts, done = [], [], []
    current = None  # [started_at, app, title, domain, idle, seconds]
    blocked_sites, blocked_apps = [], set()
    last_sync = 0.0
    while True:
        app, title = foreground()
        idle = idle_seconds() >= 120
        dom = domain_from(app, title)
        key = (app, title, dom, idle)
        if current and current[1:5] == list(key):
            current[5] += interval
        else:
            if current:
                buffer.append(current)
            current = [datetime.now(timezone.utc).isoformat(), *key, interval]

        if dom and any(dom == b or dom.endswith("." + b) for b in blocked_sites):
            alerts.append(f"Tried to open blocked site {dom}")
        for k in kill_blocked_apps(blocked_apps):
            alerts.append(f"Blocked app closed: {k}")

        if time.time() - last_sync >= sync_every:
            items = buffer + ([current] if current else [])
            payload = {
                "current_app": app, "current_title": title, "idle_seconds": idle_seconds(),
                "activities": [{"started_at": s, "app": a, "title": t[:500], "domain": d, "idle": i, "seconds": sec}
                               for s, a, t, d, i, sec in items],
                "alerts": list(dict.fromkeys(alerts))[:20], "done_commands": done,
            }
            try:
                r = requests.post(f"{server}/api/agent/heartbeat", json=payload, headers=headers, timeout=15)
                r.raise_for_status()
                resp = r.json()
                buffer, alerts, done, current = [], [], [], None
                if resp["blocked_sites"] != blocked_sites:
                    blocked_sites = resp["blocked_sites"]
                    apply_site_blocks(blocked_sites)
                blocked_apps = set(resp["blocked_apps"])
                for c in resp["commands"]:
                    if run_command(c):
                        done.append(c["id"])
            except Exception as e:
                print("sync failed:", e)  # keep buffering, retry next cycle
            last_sync = time.time()
        time.sleep(interval)


if __name__ == "__main__":
    main()
