"""Visible, employee-facing UI: start-up notice, 'screen is being viewed' badge, tray icon."""
import logging
import threading

log = logging.getLogger("officeguard.ui")

NOTICE = ("This company computer is monitored by OfficeGuard according to company IT policy: "
          "apps and websites used, active time, and the screen.")


class LiveIndicator:
    """Small always-on-top red badge while an admin is watching this screen live."""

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
        root.configure(bg="#c0392b")
        tk.Label(root, text="●  Your screen is being viewed by IT", fg="white", bg="#c0392b",
                 font=("Segoe UI", 9, "bold"), padx=12, pady=5).pack()
        root.update_idletasks()
        root.geometry(f"+{root.winfo_screenwidth() - root.winfo_width() - 24}+12")
        root.withdraw()
        shown = [False]

        def tick():
            if self._on != shown[0]:
                (root.deiconify if self._on else root.withdraw)()
                shown[0] = self._on
            if self._on:
                root.lift()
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
    d.rounded_rectangle((4, 4, 60, 60), 14, fill=(91, 91, 246, 255))
    d.polygon([(32, 14), (50, 32), (32, 50), (14, 32)], fill="white")
    menu = pystray.Menu(pystray.MenuItem(f"OfficeGuard {version} - monitoring active", None, enabled=False),
                        pystray.MenuItem(f"Server: {server}", None, enabled=False),
                        pystray.MenuItem("About monitoring", lambda: show_notice()))
    icon = pystray.Icon("OfficeGuard", img, "OfficeGuard - this computer is monitored", menu)
    threading.Thread(target=icon.run, daemon=True, name="tray").start()


def show_notice():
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
        color = "#d68910" if event.kind == "warn" else "#c0392b"
        root = tk.Tk()
        root.title("OfficeGuard")
        root.attributes("-topmost", True)
        root.resizable(False, False)
        root.configure(bg="white")
        top = tk.Frame(root, bg=color)
        top.pack(fill="x")
        tk.Label(top, text=("⚠  " if event.kind == "warn" else "⛔  ") + heading, fg="white", bg=color,
                 font=("Segoe UI", 14, "bold"), padx=18, pady=12, anchor="w").pack(fill="x")
        tk.Label(root, text=text, bg="white", fg="#1f2937", font=("Segoe UI", 10), justify="left",
                 wraplength=420, padx=18, pady=14, anchor="w").pack(fill="x")
        req = tk.Frame(root, bg="white", padx=18)
        tk.Label(req, text="Why do you need it for work?", bg="white", fg="#374151",
                 font=("Segoe UI", 9, "bold")).pack(anchor="w")
        reason = tk.Entry(req, font=("Segoe UI", 10), width=52)
        reason.pack(fill="x", pady=(4, 0), ipady=4)
        status = tk.Label(root, text="", bg="white", fg="#047857", font=("Segoe UI", 9, "bold"), padx=18)
        btns = tk.Frame(root, bg="white", padx=18, pady=14)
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
            status.configure(text="Request sent to your admin. You will see the answer here.")
            status.pack(fill="x", before=btns)
            root.after(4000, root.destroy)

        tk.Button(btns, text="OK", width=10, command=root.destroy, font=("Segoe UI", 10)).pack(side="right")
        ask = tk.Button(btns, text="Request access", command=send, font=("Segoe UI", 10))
        ask.pack(side="right", padx=8)
        reason.bind("<Return>", lambda e: send())
        root.update_idletasks()
        w, h = root.winfo_reqwidth(), root.winfo_reqheight()
        root.geometry(f"+{(root.winfo_screenwidth() - w) // 2}+{(root.winfo_screenheight() - h) // 3}")
        root.lift()
        root.focus_force()
        root.after(60_000, root.destroy)  # never stays forever
        root.mainloop()
    except Exception as e:  # no display (tests / headless): fall back to a plain message box
        log.debug("dialog unavailable: %s", e)
    finally:
        _dialog_lock.release()


def show_message(text: str):
    from .winapi import message_box
    threading.Thread(target=message_box, args=(text, "OfficeGuard"), daemon=True).start()
