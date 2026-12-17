"""Visible, employee-facing UI: start-up notice, 'screen is being viewed' badge, tray icon."""
import logging
import threading

log = logging.getLogger("officeguard.ui")

NOTICE = ("This company computer is monitored by OfficeGuard according to company IT policy: "
          "apps and websites used, active time, and the screen.")


# 2027 look: black surfaces, green/yellow accents (matches the web dashboard)
BG, PANEL, LINE, INK, MUTE = "#0a0c0a", "#121612", "#232a23", "#f2f6f2", "#9aa59a"
GREEN, YELLOW, RED = "#22c55e", "#facc15", "#ef4444"
ACCENT = {"info": GREEN, "success": GREEN, "warning": YELLOW, "warn": YELLOW, "critical": RED, "blocked": RED}
ICON = {"info": "i", "success": "✓", "warning": "!", "warn": "!", "critical": "✕", "blocked": "⛔"}
FONT = "Segoe UI"


def _round_corners(win):
    """Windows 11: rounded corners + dark frame on our borderless windows (ignored elsewhere)."""
    try:
        import ctypes
        hwnd = ctypes.windll.user32.GetParent(win.winfo_id()) or win.winfo_id()
        for attr, val in ((33, 2), (20, 1)):  # DWMWA_WINDOW_CORNER_PREFERENCE=ROUND, IMMERSIVE_DARK_MODE
            v = ctypes.c_int(val)
            ctypes.windll.dwmapi.DwmSetWindowAttribute(hwnd, attr, ctypes.byref(v), ctypes.sizeof(v))
    except Exception:
        pass


def _fade_in(win, target=0.97, step=0.08):
    try:
        win.attributes("-alpha", 0.0)
    except Exception:
        return

    def go(a=0.0):
        a = min(target, a + step)
        try:
            win.attributes("-alpha", a)
        except Exception:
            return
        if a < target:
            win.after(16, go, a)
    go()


def _button(parent, text, command, primary=False, tk=None):
    b = tk.Label(parent, text=text, font=(FONT, 10, "bold"), cursor="hand2", padx=16, pady=7,
                 bg=GREEN if primary else PANEL, fg="#06210f" if primary else INK,
                 highlightthickness=1, highlightbackground=GREEN if primary else LINE)
    hover = "#4ade80" if primary else "#1a201a"
    b.bind("<Enter>", lambda e: b.configure(bg=hover))
    b.bind("<Leave>", lambda e: b.configure(bg=GREEN if primary else PANEL))
    b.bind("<Button-1>", lambda e: command())
    return b


_toast_slots = []
_toast_lock = threading.Lock()


def toast(title: str, text: str = "", level: str = "info", seconds: float | None = 8) -> bool:
    """Modern pop-up card in the bottom-right corner. seconds=None keeps it until closed.
    Returns False when no display is available (caller can fall back)."""
    try:
        import tkinter as tk
        tk.Tk  # noqa: B018 - import check
    except Exception:
        return False
    ok = threading.Event()
    res = {"ok": False}

    def run():
        try:
            root = tk.Tk()
        except Exception as e:
            log.debug("toast unavailable: %s", e)
            ok.set()
            return
        res["ok"] = True
        ok.set()
        accent = ACCENT.get(level, GREEN)
        root.overrideredirect(True)
        root.attributes("-topmost", True)
        root.configure(bg=LINE)
        card = tk.Frame(root, bg=BG, padx=16, pady=14)
        card.pack(padx=1, pady=1, fill="both")
        tk.Frame(card, bg=accent, width=4).pack(side="left", fill="y", padx=(0, 14))
        ic = tk.Label(card, text=ICON.get(level, "i"), font=(FONT, 13, "bold"), width=2, pady=2,
                      bg=accent, fg="#fff" if accent == RED else "#06210f")
        ic.pack(side="left", anchor="n", padx=(0, 12))
        body = tk.Frame(card, bg=BG)
        body.pack(side="left", fill="both", expand=True)
        head = tk.Frame(body, bg=BG)
        head.pack(fill="x")
        tk.Label(head, text="OfficeGuard", font=(FONT, 8, "bold"), bg=BG, fg=accent).pack(side="left")
        close = tk.Label(head, text="✕", font=(FONT, 10), bg=BG, fg=MUTE, cursor="hand2", padx=4)
        close.pack(side="right")
        tk.Label(body, text=title, font=(FONT, 11, "bold"), bg=BG, fg=INK, justify="left",
                 wraplength=280, anchor="w").pack(fill="x", pady=(2, 0))
        if text:
            tk.Label(body, text=text, font=(FONT, 9), bg=BG, fg=MUTE, justify="left",
                     wraplength=280, anchor="w").pack(fill="x", pady=(2, 0))
        bar = tk.Frame(root, bg=accent, height=3)
        if seconds is None:
            _button(body, "OK", lambda: done(), primary=True, tk=tk).pack(anchor="e", pady=(10, 0))
        else:
            bar.place(x=1, rely=1.0, y=-4, relwidth=1.0, height=3)
        with _toast_lock:
            slot = 0
            while slot in _toast_slots:
                slot += 1
            _toast_slots.append(slot)

        def done(*_):
            with _toast_lock:
                if slot in _toast_slots:
                    _toast_slots.remove(slot)
            try:
                root.destroy()
            except Exception:
                pass
        close.bind("<Button-1>", done)
        root.update_idletasks()
        w = 380
        h = root.winfo_reqheight()
        x = root.winfo_screenwidth() - w - 20
        y = root.winfo_screenheight() - 64 - (h + 12) * (slot + 1)
        root.geometry(f"{w}x{h}+{x}+{max(12, y)}")
        _round_corners(root)
        _fade_in(root)
        if seconds is not None:
            total = int(seconds * 1000)
            t0 = [0]

            def shrink():
                t0[0] += 50
                frac = max(0.0, 1 - t0[0] / total)
                bar.place_configure(relwidth=frac)
                if frac <= 0:
                    done()
                else:
                    root.after(50, shrink)
            root.after(50, shrink)
        root.mainloop()

    threading.Thread(target=run, daemon=True, name="toast").start()
    ok.wait(3)
    return res["ok"]


class LiveIndicator:
    """Small always-on-top pill while an admin is watching this screen live."""

    def __init__(self):
        self._on = False
        threading.Thread(target=self._ui, daemon=True, name="live-badge").start()

    def set_live(self, on: bool):
        self._on = on

    def _ui(self):
        try:
            import tkinter as tk
            root = tk.Tk()
        except Exception as e:  # no display (e.g. tests / headless)
            log.debug("badge unavailable: %s", e)
            return
        root.overrideredirect(True)
        root.attributes("-topmost", True)
        root.configure(bg=LINE)
        pill = tk.Frame(root, bg=BG, padx=12, pady=6)
        pill.pack(padx=1, pady=1)
        dot = tk.Label(pill, text="●", fg=RED, bg=BG, font=(FONT, 10))
        dot.pack(side="left")
        tk.Label(pill, text=" LIVE ", fg=RED, bg=BG, font=(FONT, 8, "bold")).pack(side="left")
        tk.Label(pill, text="Your screen is being viewed by IT", fg=INK, bg=BG,
                 font=(FONT, 9, "bold")).pack(side="left")
        root.update_idletasks()
        pos = f"+{root.winfo_screenwidth() - root.winfo_reqwidth() - 24}+14"
        root.geometry(pos)
        _round_corners(root)
        root.withdraw()
        shown = [False]
        blink = [0]

        def tick():
            if self._on != shown[0]:
                if self._on:
                    root.deiconify()
                    root.geometry(pos)
                else:
                    root.withdraw()
                shown[0] = self._on
            if self._on:
                root.lift()
                blink[0] ^= 1
                dot.configure(fg=RED if blink[0] else "#7f1d1d")
            root.after(500, tick)
        tick()
        root.mainloop()


def start_tray(version: str, server: str):
    """Tray icon so employees can always see monitoring is active."""
    try:
        import pystray
        from PIL import Image, ImageDraw
    except Exception as e:
        log.debug("tray unavailable: %s", e)
        return
    img = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((4, 4, 60, 60), 14, fill=(0, 0, 0, 255))
    d.polygon([(32, 12), (52, 32), (32, 52), (12, 32)], fill=(34, 197, 94, 255))
    d.polygon([(32, 24), (40, 32), (32, 40), (24, 32)], fill=(0, 0, 0, 255))
    menu = pystray.Menu(pystray.MenuItem(f"OfficeGuard {version} - monitoring active", None, enabled=False),
                        pystray.MenuItem(f"Server: {server}", None, enabled=False),
                        pystray.MenuItem("About monitoring", lambda: show_notice()))
    icon = pystray.Icon("OfficeGuard", img, "OfficeGuard - this computer is monitored", menu)
    threading.Thread(target=icon.run, daemon=True, name="tray").start()


def show_notice():
    if toast("This computer is monitored", NOTICE, "info", seconds=20):
        return
    from .winapi import message_box
    threading.Thread(target=message_box, args=(NOTICE, "OfficeGuard"), daemon=True).start()


_dialog_lock = threading.Lock()


def policy_dialog(event, on_request):
    """Warning / blocked pop-up for the employee, with 'Request access'. Never blocks the caller."""
    threading.Thread(target=_policy_dialog, args=(event, on_request), daemon=True, name="policy-dialog").start()


def _policy_dialog(event, on_request):
    from .policy import message_for
    if not _dialog_lock.acquire(blocking=False):
        return  # one pop-up at a time
    try:
        import tkinter as tk
        heading, text = message_for(event)
        warn = event.kind == "warn"
        accent = YELLOW if warn else RED
        root = tk.Tk()
        root.title("OfficeGuard")
        root.overrideredirect(True)
        root.attributes("-topmost", True)
        root.configure(bg=LINE)
        card = tk.Frame(root, bg=BG)
        card.pack(padx=1, pady=1, fill="both")
        tk.Frame(card, bg=accent, height=4).pack(fill="x")
        top = tk.Frame(card, bg=BG, padx=22, pady=18)
        top.pack(fill="x")
        tk.Label(top, text="!" if warn else "⛔", font=(FONT, 18, "bold"), width=2, bg=accent,
                 fg="#2a1d00" if warn else "#fff").pack(side="left", anchor="n")
        head = tk.Frame(top, bg=BG, padx=14)
        head.pack(side="left", fill="x", expand=True)
        tk.Label(head, text="OFFICEGUARD  ·  " + ("WARNING" if warn else "BLOCKED"), font=(FONT, 8, "bold"),
                 bg=BG, fg=accent, anchor="w").pack(fill="x")
        tk.Label(head, text=heading, font=(FONT, 15, "bold"), bg=BG, fg=INK, anchor="w").pack(fill="x")
        x = tk.Label(top, text="✕", font=(FONT, 11), bg=BG, fg=MUTE, cursor="hand2")
        x.pack(side="right", anchor="n")
        x.bind("<Button-1>", lambda e: root.destroy())
        tk.Label(card, text=text, bg=BG, fg="#c9d2c9", font=(FONT, 10), justify="left",
                 wraplength=440, padx=22, anchor="w").pack(fill="x")
        req = tk.Frame(card, bg=BG, padx=22, pady=12)
        tk.Label(req, text="Why do you need it for work?", bg=BG, fg=MUTE,
                 font=(FONT, 9, "bold")).pack(anchor="w")
        reason = tk.Entry(req, font=(FONT, 10), width=52, bg=PANEL, fg=INK, insertbackground=INK,
                          relief="flat", highlightthickness=1, highlightbackground=LINE, highlightcolor=GREEN)
        reason.pack(fill="x", pady=(6, 0), ipady=6)
        status = tk.Label(card, text="", bg=BG, fg=GREEN, font=(FONT, 9, "bold"), padx=22, pady=8, anchor="w")
        btns = tk.Frame(card, bg=BG, padx=22, pady=18)
        btns.pack(fill="x", side="bottom")

        def send():
            if not req.winfo_ismapped():
                req.pack(fill="x", before=btns)
                ask.configure(text="Send request")
                reason.focus_set()
                return
            on_request(reason.get())
            req.pack_forget()
            ask.pack_forget()
            status.configure(text="✓  Request sent to your admin. You will see the answer here.")
            status.pack(fill="x", before=btns)
            root.after(4000, root.destroy)

        _button(btns, "OK", root.destroy, primary=False, tk=tk).pack(side="right")
        ask = _button(btns, "Request access", send, primary=True, tk=tk)
        ask.pack(side="right", padx=10)
        reason.bind("<Return>", lambda e: send())
        root.bind("<Escape>", lambda e: root.destroy())
        root.update_idletasks()
        w, h = max(500, root.winfo_reqwidth()), root.winfo_reqheight()
        root.geometry(f"{w}x{h}+{(root.winfo_screenwidth() - w) // 2}+{(root.winfo_screenheight() - h) // 3}")
        _round_corners(root)
        _fade_in(root, target=0.98)
        root.lift()
        root.focus_force()
        root.after(60_000, root.destroy)  # never stays forever
        root.mainloop()
    except Exception as e:  # no display (tests / headless)
        log.debug("dialog unavailable: %s", e)
    finally:
        _dialog_lock.release()


def show_message(text: str):
    """Notice from the server (e.g. request approved/denied) as a modern toast."""
    level = "success" if "approved:" in text or "is open for you" in text else (
        "warning" if "not approved" in text else "info")
    title = {"success": "Access approved", "warning": "Request not approved"}.get(level, "Message")
    if toast(title, text, level, seconds=12):
        return
    from .winapi import message_box
    threading.Thread(target=message_box, args=(text, "OfficeGuard"), daemon=True).start()


def admin_message(text: str):
    """Message sent by the IT admin from the dashboard: stays until the employee clicks OK."""
    if toast("Message from your IT admin", text, "info", seconds=None):
        return
    from .winapi import message_box
    message_box(text)
