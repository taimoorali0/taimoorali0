"""Runs as SYSTEM at boot (scheduled task). Keeps one agent running on the
desktop of whoever is logged in, and restarts it if it stops."""
import logging
import subprocess
import sys
import time

from . import winapi

log = logging.getLogger("officeguard.supervisor")


def agent_cmdline() -> str:
    if getattr(sys, "frozen", False):
        return f'"{sys.executable}" run'
    return f'"{sys.executable}" -m officeguard_agent run'


def supervise(poll: int = 5):
    log.info("supervisor started")
    proc_handle = proc_pid = proc_session = None
    while True:
        try:
            session = winapi.active_session_id()
            alive = False
            if proc_pid:
                import psutil
                alive = psutil.pid_exists(proc_pid)
            if alive and session != proc_session:
                log.info("user session changed %s -> %s, moving agent", proc_session, session)
                subprocess.run(["taskkill", "/F", "/PID", str(proc_pid)], capture_output=True)
                alive = False
            if not alive and session is not None:
                try:
                    proc_handle, proc_pid = winapi.spawn_in_session(agent_cmdline(), session)
                    proc_session = session
                    log.info("agent started in session %s (pid %s)", session, proc_pid)
                except Exception as e:
                    log.error("could not start agent in session %s: %s", session, e)
                    proc_pid = None
        except Exception:
            log.exception("supervisor loop error")
        time.sleep(poll)
