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
