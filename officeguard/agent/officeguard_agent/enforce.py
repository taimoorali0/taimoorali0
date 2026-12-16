"""Website / app blocking and remote commands."""
import logging
import re
import sys
import threading
from pathlib import Path

import psutil

from . import winapi

log = logging.getLogger("officeguard.enforce")
IS_WIN = sys.platform == "win32"
HOSTS = Path(r"C:\Windows\System32\drivers\etc\hosts") if IS_WIN else Path("/etc/hosts")
MARK_START, MARK_END = "# >>> OfficeGuard (managed, do not edit) >>>", "# <<< OfficeGuard <<<"
PROTECTED = {"system", "smss.exe", "csrss.exe", "wininit.exe", "winlogon.exe", "services.exe", "lsass.exe",
             "svchost.exe", "explorer.exe", "dwm.exe", "officeguard.exe"}
# Common sub-domains so blocking "facebook.com" also blocks the mobile / app versions.
COMMON_SUBS = ("www", "m", "mobile", "web", "app", "touch", "l")


def render_hosts(original: str, domains: list[str]) -> str:
    text = re.sub(re.escape(MARK_START) + r".*?" + re.escape(MARK_END) + r"\r?\n?", "", original, flags=re.S)
    if not domains:
        return text
    lines = []
    for d in sorted(set(domains)):
        for h in [d] + [f"{s}.{d}" for s in COMMON_SUBS]:
            lines += [f"0.0.0.0 {h}", f":: {h}"]
    return text.rstrip("\r\n") + "\n" + MARK_START + "\n" + "\n".join(lines) + "\n" + MARK_END + "\n"


def apply_site_blocks(domains: list[str], hosts: Path = HOSTS) -> bool:
    try:
        original = hosts.read_text(encoding="utf-8", errors="ignore")
        new = render_hosts(original, domains)
        if new != original:
            hosts.write_text(new, encoding="utf-8")
            winapi.run(["ipconfig", "/flushdns"])
            log.info("hosts file updated: %d blocked domains", len(domains))
        return True
    except PermissionError:
        log.error("No permission to edit hosts file - the agent must run as SYSTEM/administrator")
        return False
    except OSError as e:
        log.error("hosts update failed: %s", e)
        return False


def kill_blocked_apps(blocked: set[str]) -> list[str]:
    killed = []
    if not blocked:
        return killed
    for p in psutil.process_iter(["name"]):
        name = (p.info["name"] or "").lower()
        if name in blocked and name not in PROTECTED:
            try:
                p.kill()
                killed.append(name)
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                pass
    return killed


def _admin_message(text: str):
    try:
        from . import ui
        ui.admin_message(text)  # modern card; falls back to a Windows message box
    except Exception:
        winapi.message_box(text)


def run_command(cmd: dict) -> bool:
    """Execute a remote command. Returns True when it was carried out."""
    action, payload = cmd.get("action"), cmd.get("payload") or ""
    log.info("command %s: %s", cmd.get("id"), action)
    if action == "lock":
        return winapi.lock_workstation() or not IS_WIN
    if action == "restart":
        return winapi.run(["shutdown", "/r", "/t", "30", "/c", "Your IT admin is restarting this computer in 30 seconds."])
    if action == "shutdown":
        return winapi.run(["shutdown", "/s", "/t", "30", "/c", "Your IT admin is shutting down this computer in 30 seconds."])
    if action == "logoff":
        return winapi.logoff() or not IS_WIN
    if action == "message":
        threading.Thread(target=_admin_message, args=(payload,), daemon=True).start()
        return True
    log.warning("unknown command %r", action)
    return False
