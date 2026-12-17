"""Configuration and file locations."""
import json
import os
import sys
from dataclasses import dataclass, field
from pathlib import Path

IS_WIN = sys.platform == "win32"


def data_dir() -> Path:
    if os.getenv("OFFICEGUARD_HOME"):
        return Path(os.environ["OFFICEGUARD_HOME"])
    if IS_WIN:
        return Path(os.getenv("PROGRAMDATA", r"C:\ProgramData")) / "OfficeGuard"
    return Path.home() / ".officeguard"


def clean_server(url: str) -> str:
    """'192.168.1.5:8090/#overview ' -> 'http://192.168.1.5:8090' (people paste the browser address)."""
    url = (url or "").strip().split("#")[0].split("?")[0].strip()
    if url and "://" not in url:
        url = "http://" + url
    for tail in ("/index.html", "/download/OfficeGuard-Setup.exe"):
        if url.endswith(tail):
            url = url[: -len(tail)]
    return url.rstrip("/")


@dataclass
class Config:
    server: str
    enroll_token: str = ""
    employee_name: str = ""
    interval_seconds: int = 5       # how often the active window is sampled
    sync_seconds: int = 30          # how often data is sent to the server
    idle_after_seconds: int = 120   # no keyboard/mouse for this long = idle
    show_notice: bool = True        # transparency notice at start
    extra: dict = field(default_factory=dict)

    @classmethod
    def load(cls, path: Path | None = None) -> "Config":
        path = path or data_dir() / "config.json"
        if not path.exists():
            raise FileNotFoundError(f"Config not found: {path}")
        raw = json.loads(path.read_text(encoding="utf-8-sig"))
        raw["server"] = clean_server(raw.get("server", ""))
        if not raw["server"].startswith(("http://", "https://")):
            raise ValueError("config.json: 'server' must start with http:// or https://")
        known = {k: raw.pop(k) for k in list(raw) if k in cls.__dataclass_fields__ and k != "extra"}
        cfg = cls(**known, extra=raw)
        cfg.server = cfg.server.rstrip("/")
        cfg.interval_seconds = max(1, int(cfg.interval_seconds))
        cfg.sync_seconds = max(5, int(cfg.sync_seconds))
        return cfg


class State:
    """Persistent agent state (agent key), stored next to the config."""

    def __init__(self, path: Path | None = None):
        self.path = path or data_dir() / "state.json"
        try:
            self.data = json.loads(self.path.read_text())
        except (OSError, ValueError):
            self.data = {}

    def get(self, k, default=None):
        return self.data.get(k, default)

    def set(self, **kw):
        self.data.update(kw)
        self.path.parent.mkdir(parents=True, exist_ok=True)
        tmp = self.path.with_suffix(".tmp")
        tmp.write_text(json.dumps(self.data))
        os.replace(tmp, self.path)

    def clear(self):
        self.data = {}
        self.path.unlink(missing_ok=True)
