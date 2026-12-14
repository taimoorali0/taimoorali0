"""The agent: samples activity, syncs with the server, enforces policy."""
import json
import logging
import platform
import socket
import threading
import time
from pathlib import Path

from . import enforce, winapi
from .activity import Tracker, matches_blocked
from .client import AuthError, ServerClient
from .config import Config, State, data_dir

log = logging.getLogger("officeguard.agent")
MAX_BUFFER = 20_000  # segments kept while offline (~several days)


class OfflineBuffer:
    """Activity that could not be sent yet - survives restarts."""

    def __init__(self, path: Path):
        self.path = path
        try:
            self.items: list[dict] = json.loads(path.read_text())
        except (OSError, ValueError):
            self.items = []

    def add(self, items: list[dict]):
        self.items.extend(items)
        if len(self.items) > MAX_BUFFER:
            self.items = self.items[-MAX_BUFFER:]

    def take(self, n: int = 2000) -> list[dict]:
        return self.items[:n]

    def ack(self, n: int):
        self.items = self.items[n:]

    def save(self):
        try:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            self.path.write_text(json.dumps(self.items))
        except OSError as e:
            log.warning("could not save buffer: %s", e)


class Agent:
    def __init__(self, cfg: Config, state: State | None = None, client: ServerClient | None = None):
        self.cfg = cfg
        self.state = state or State()
        self.client = client or ServerClient(cfg.server, self.state.get("agent_key"))
        self.tracker = Tracker(cfg.idle_after_seconds)
        self.buffer = OfflineBuffer(data_dir() / "buffer.json")
        self.alerts: list[str] = []
        self.done_commands: list[int] = []
        self.blocked_sites: list[str] = self.state.get("blocked_sites", [])
        self.blocked_apps: set[str] = set(self.state.get("blocked_apps", []))
        self.last_sync = 0.0
        self.failures = 0
        self.stop = threading.Event()

    # ---------- enrollment ----------
    def ensure_enrolled(self):
        while not self.state.get("agent_key") and not self.stop.is_set():
            try:
                r = self.client.enroll(self.cfg.enroll_token, socket.gethostname(), self.cfg.employee_name,
                                       f"{platform.system()} {platform.release()}")
                self.state.set(agent_key=r["agent_key"], device_id=r["device_id"])
                self.client.agent_key = r["agent_key"]
                log.info("enrolled as device %s", r["device_id"])
            except Exception as e:
                log.error("enrollment failed: %s (retrying in 60s)", e)
                self.stop.wait(60)

    # ---------- one sampling tick ----------
    def tick(self, app: str, title: str, idle: int):
        seg = self.tracker.sample(app, title, idle, self.cfg.interval_seconds)
        if matches_blocked(seg.domain, self.blocked_sites):
            self.alerts.append(f"Tried to open blocked site {seg.domain}")
        for name in enforce.kill_blocked_apps(self.blocked_apps):
            self.alerts.append(f"Blocked app closed: {name}")

    # ---------- sync with server ----------
    def sync(self, app: str = "", title: str = "", idle: int = 0) -> bool:
        self.buffer.add([s.to_json() for s in self.tracker.collect()])
        batch = self.buffer.take()
        payload = {"current_app": app, "current_title": title[:500], "idle_seconds": idle,
                   "activities": batch, "alerts": list(dict.fromkeys(self.alerts))[:50],
                   "done_commands": self.done_commands[:100]}
        try:
            resp = self.client.heartbeat(payload)
        except AuthError:
            log.error("server rejected agent key (device removed?) - re-enrolling")
            self.state.set(agent_key=None)
            self.client.agent_key = None
            self.buffer.save()
            return False
        except Exception as e:
            self.failures += 1
            log.warning("sync failed (%d): %s", self.failures, e)
            self.buffer.save()
            return False
        self.failures = 0
        self.buffer.ack(len(batch))
        self.buffer.save()
        self.alerts, self.done_commands = [], self.done_commands[100:]
        self.apply_policy(resp)
        for c in resp.get("commands", []):
            try:
                if enforce.run_command(c):
                    self.done_commands.append(c["id"])
            except Exception:
                log.exception("command %s failed", c)
        return True

    def apply_policy(self, resp: dict):
        sites, apps = resp.get("blocked_sites", []), set(resp.get("blocked_apps", []))
        if sites != self.blocked_sites or not self.state.get("hosts_applied"):
            if enforce.apply_site_blocks(sites):
                self.state.set(hosts_applied=True)
            self.blocked_sites = sites
            self.state.set(blocked_sites=sites)
        if apps != self.blocked_apps:
            self.blocked_apps = apps
            self.state.set(blocked_apps=sorted(apps))

    # ---------- main loop ----------
    def run(self):
        self.ensure_enrolled()
        log.info("agent running (server %s)", self.cfg.server)
        self.sync()  # fetch block rules & pending commands before tracking starts
        self.last_sync = time.time()
        while not self.stop.is_set():
            if not self.state.get("agent_key"):
                self.ensure_enrolled()
            app, title = winapi.foreground()
            idle = winapi.idle_seconds()
            self.tick(app, title, idle)
            # back off when the server is unreachable: 30s, 60s, ... up to 5 min
            wait = min(300, self.cfg.sync_seconds * (2 ** min(self.failures, 4)))
            if time.time() - self.last_sync >= wait:
                self.sync(app, title, idle)
                self.last_sync = time.time()
            self.stop.wait(self.cfg.interval_seconds)
