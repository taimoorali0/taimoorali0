"""Thin wrappers around Windows APIs. On other OSes they return safe defaults
so the agent logic can be developed and tested anywhere."""
import ctypes
import logging
import subprocess
import sys

IS_WIN = sys.platform == "win32"
log = logging.getLogger("officeguard.winapi")

if IS_WIN:
    import psutil
    import win32gui
    import win32process


class LASTINPUTINFO(ctypes.Structure):
    _fields_ = [("cbSize", ctypes.c_uint), ("dwTime", ctypes.c_uint)]


def idle_seconds() -> int:
    if not IS_WIN:
        return 0
    info = LASTINPUTINFO(cbSize=ctypes.sizeof(LASTINPUTINFO))
    if not ctypes.windll.user32.GetLastInputInfo(ctypes.byref(info)):
        return 0
    return max(0, (ctypes.windll.kernel32.GetTickCount() - info.dwTime) & 0xFFFFFFFF) // 1000


def foreground() -> tuple[str, str]:
    """(exe name lower-case, window title) of the window the user is working in."""
    if not IS_WIN:
        return "unknown", ""
    try:
        hwnd = win32gui.GetForegroundWindow()
        if not hwnd:
            return "lockapp.exe", ""
        title = win32gui.GetWindowText(hwnd)
        _, pid = win32process.GetWindowThreadProcessId(hwnd)
        return psutil.Process(pid).name().lower(), title
    except Exception:
        return "unknown", ""


def close_tab(expected_title: str) -> bool:
    """Close the browser tab the user is looking at (Ctrl+W) - only if it is still that tab."""
    if not IS_WIN or not expected_title:
        return False
    try:
        hwnd = win32gui.GetForegroundWindow()
        if not hwnd or win32gui.GetWindowText(hwnd) != expected_title:
            return False
        u = ctypes.windll.user32
        VK_CONTROL, VK_W, KEYUP = 0x11, 0x57, 0x0002
        u.keybd_event(VK_CONTROL, 0, 0, 0)
        u.keybd_event(VK_W, 0, 0, 0)
        u.keybd_event(VK_W, 0, KEYUP, 0)
        u.keybd_event(VK_CONTROL, 0, KEYUP, 0)
        return True
    except Exception:
        return False


def lock_workstation() -> bool:
    if not IS_WIN:
        return False
    return bool(ctypes.windll.user32.LockWorkStation())


def logoff() -> bool:
    """Sign the user out of the session this process runs in."""
    if not IS_WIN:
        return False
    import win32ts
    try:
        sid = win32ts.ProcessIdToSessionId(__import__("os").getpid())
        win32ts.WTSLogoffSession(win32ts.WTS_CURRENT_SERVER_HANDLE, sid, False)
        return True
    except Exception as e:
        log.error("logoff failed: %s", e)
        return run(["shutdown", "/l", "/f"])


def message_box(text: str, title: str = "OfficeGuard - message from your IT admin"):
    if IS_WIN:
        MB_ICONINFO, MB_TOPMOST, MB_SETFOREGROUND = 0x40, 0x40000, 0x10000
        ctypes.windll.user32.MessageBoxW(0, text, title, MB_ICONINFO | MB_TOPMOST | MB_SETFOREGROUND)
    else:
        log.info("MESSAGE: %s", text)


def run(cmd: list[str]) -> bool:
    if not IS_WIN:
        log.info("would run: %s", cmd)
        return True
    return subprocess.run(cmd, capture_output=True, creationflags=0x08000000).returncode == 0  # no window


def is_system() -> bool:
    if not IS_WIN:
        return False
    import getpass
    return getpass.getuser().upper().endswith("$") or getpass.getuser().upper() == "SYSTEM"


# ---------- supervisor: launch the agent inside the logged-in user's desktop ----------
def active_session_id() -> int | None:
    if not IS_WIN:
        return None
    sid = ctypes.windll.kernel32.WTSGetActiveConsoleSessionId()
    return None if sid == 0xFFFFFFFF else sid


def spawn_in_session(cmdline: str, session_id: int):
    """Start `cmdline` as SYSTEM on the interactive desktop of `session_id`.
    Running as SYSTEM means a normal employee cannot close it in Task Manager,
    while being on their desktop lets it see the screen and active window."""
    import win32con
    import win32security
    import win32api
    tok = win32security.OpenProcessToken(win32api.GetCurrentProcess(), win32con.MAXIMUM_ALLOWED)
    dup = win32security.DuplicateTokenEx(tok, win32security.SecurityImpersonation, win32con.MAXIMUM_ALLOWED,
                                         win32security.TokenPrimary)
    win32security.SetTokenInformation(dup, win32security.TokenSessionId, session_id)
    si = win32process.STARTUPINFO()
    si.lpDesktop = "winsta0\\default"
    flags = win32con.CREATE_NEW_CONSOLE | 0x08000000  # CREATE_NO_WINDOW
    hp, ht, pid, tid = win32process.CreateProcessAsUser(dup, None, cmdline, None, None, False, flags, None, None, si)
    ht.Close()
    return hp, pid
