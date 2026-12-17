"""Command line:
  officeguard run            run the agent in this session (normal mode, started by the supervisor)
  officeguard supervisor     run as SYSTEM at boot; keeps the agent running on the user's desktop
  officeguard check          test config, server connection and screen capture
  officeguard cleanup        remove hosts-file blocks (used by the uninstaller)
"""
import argparse
import sys
import threading

from . import __version__


def main(argv=None):
    p = argparse.ArgumentParser(prog="officeguard", description="OfficeGuard Windows agent")
    p.add_argument("command", nargs="?", default="run", choices=["run", "supervisor", "check", "cleanup"])
    p.add_argument("-v", "--verbose", action="store_true")
    p.add_argument("--version", action="version", version=__version__)
    a = p.parse_args(argv)

    from . import log as logsetup
    log = logsetup.setup(a.command if a.command != "run" else "agent", a.verbose)

    if a.command == "cleanup":
        from .enforce import apply_site_blocks
        ok = apply_site_blocks([])
        print("hosts cleaned" if ok else "could not clean hosts (run as administrator)")
        return 0 if ok else 1

    if a.command == "supervisor":
        from .supervisor import supervise
        supervise()
        return 0

    from .config import Config
    try:
        cfg = Config.load()
    except Exception as e:
        log.error("%s", e)
        return 2

    if a.command == "check":
        return check(cfg)

    if not _single_instance():
        log.info("another agent is already running in this session")
        return 0
    from .agent import Agent
    from .screen import ScreenWorker
    from .ui import LiveIndicator, show_notice, start_tray
    agent = Agent(cfg)
    if cfg.show_notice:
        show_notice()
    start_tray(__version__, cfg.server)
    agent.ensure_enrolled()
    sw = ScreenWorker(agent.client, LiveIndicator())
    threading.Thread(target=sw.run, daemon=True, name="screen").start()
    agent.run()
    return 0


def check(cfg) -> int:
    import logging
    import time
    _log = logging.getLogger("officeguard.check")

    def print(*parts):  # noqa: A001 - also goes to logs\check.log (the .exe has no console)
        _log.info(" ".join(str(p) for p in parts))
    from .client import ServerClient
    from .screen import grab_jpeg
    ok = True
    print(f"OfficeGuard agent {__version__}\nServer: {cfg.server}")
    try:
        import requests
        r = requests.get(cfg.server + "/api/health", timeout=10)
        print(f"  server health: {r.status_code} {r.json()}")
        ok &= r.status_code == 200
    except Exception as e:
        print(f"  server NOT reachable: {e}")
        ok = False
    try:
        t = time.time()
        jpg = grab_jpeg(1280, 55)
        print(f"  screen capture OK: {len(jpg)//1024} KB in {time.time()-t:.2f}s")
    except Exception as e:
        print(f"  screen capture FAILED: {e}")
        ok = False
    from . import winapi
    print(f"  active window: {winapi.foreground()}  idle: {winapi.idle_seconds()}s")
    print("RESULT:", "OK" if ok else "PROBLEMS FOUND")
    return 0 if ok else 1


_mutex = None


def _single_instance() -> bool:
    global _mutex
    if sys.platform != "win32":
        return True
    import win32api
    import win32event
    import winerror
    _mutex = win32event.CreateMutex(None, False, "Global\\OfficeGuardAgent")
    return win32api.GetLastError() != winerror.ERROR_ALREADY_EXISTS


if __name__ == "__main__":
    sys.exit(main())
