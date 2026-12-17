"""HTTP client for the OfficeGuard server."""
import logging

import requests

from . import __version__

log = logging.getLogger("officeguard.client")


class AuthError(Exception):
    """The server no longer recognises this agent (deleted or key rotated)."""


class ServerClient:
    def __init__(self, server: str, agent_key: str | None = None, timeout: int = 15):
        self.server = server.rstrip("/")
        self.agent_key = agent_key
        self.timeout = timeout
        self.s = requests.Session()
        self.s.headers["User-Agent"] = f"OfficeGuardAgent/{__version__}"

    def _h(self, extra=None):
        h = {"X-Agent-Key": self.agent_key or ""}
        h.update(extra or {})
        return h

    def _check(self, r: requests.Response):
        if r.status_code == 401:
            raise AuthError(r.text)
        r.raise_for_status()
        return r

    def enroll(self, token: str, hostname: str, employee: str, os_name: str) -> dict:
        r = self.s.post(f"{self.server}/api/agent/enroll", timeout=self.timeout, json={
            "enroll_token": token, "hostname": hostname, "employee_name": employee,
            "os": os_name, "agent_version": __version__})
        if r.status_code in (401, 402):
            raise RuntimeError(r.json().get("detail", r.text))
        r.raise_for_status()
        return r.json()

    def heartbeat(self, payload: dict) -> dict:
        payload.setdefault("agent_version", __version__)
        return self._check(self.s.post(f"{self.server}/api/agent/heartbeat", json=payload,
                                       headers=self._h(), timeout=self.timeout)).json()

    def screen_status(self) -> dict:
        return self._check(self.s.get(f"{self.server}/api/agent/screen-status", headers=self._h(),
                                      timeout=self.timeout)).json()

    def upload(self, kind: str, jpeg: bytes):
        path = {"live": "live-frame", "shot": "screenshot"}[kind]
        self._check(self.s.post(f"{self.server}/api/agent/{path}", data=jpeg, timeout=30,
                                headers=self._h({"Content-Type": "image/jpeg"})))
