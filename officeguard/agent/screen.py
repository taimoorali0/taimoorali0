"""Screen capture: live view frames + periodic recording screenshots."""
import io
import threading
import time

import mss
import requests
from PIL import Image


def grab_jpeg(max_width=1280, quality=60) -> bytes:
    with mss.mss() as sct:
        mon = sct.monitors[0]  # all monitors combined
        shot = sct.grab(mon)
    img = Image.frombytes("RGB", shot.size, shot.bgra, "raw", "BGRX")
    if img.width > max_width:
        img = img.resize((max_width, int(img.height * max_width / img.width)))
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=quality, optimize=True)
    return buf.getvalue()


class LiveIndicator:
    """Small always-on-top red badge while an admin is watching the screen live."""

    def __init__(self):
        self.on = False
        self._root = None
        threading.Thread(target=self._ui, daemon=True).start()

    def _ui(self):
        try:
            import tkinter as tk
        except Exception:
            return
        root = tk.Tk()
        root.overrideredirect(True)
        root.attributes("-topmost", True)
        root.configure(bg="#c0392b")
        tk.Label(root, text="● Screen is being viewed by IT admin", fg="white", bg="#c0392b",
                 font=("Segoe UI", 9, "bold"), padx=10, pady=4).pack()
        root.update_idletasks()
        root.geometry(f"+{root.winfo_screenwidth() - root.winfo_width() - 20}+10")
        root.withdraw()

        def tick():
            root.deiconify() if self.on else root.withdraw()
            root.after(500, tick)
        tick()
        root.mainloop()


def screen_loop(server: str, headers: dict):
    indicator = LiveIndicator()
    status = {"live": False, "recording": False, "interval": 60}
    last_status = last_shot = last_frame = 0.0
    while True:
        now = time.time()
        try:
            if now - last_status >= (2 if status["live"] else 5):
                status = requests.get(f"{server}/api/agent/screen-status", headers=headers, timeout=10).json()
                last_status = now
            indicator.on = status["live"]
            # single full view: big frame every 1s; wall view: small frame every 3s
            if status["live"] and (status.get("hq") or now - last_frame >= 3):
                big = status.get("hq")
                requests.post(f"{server}/api/agent/live-frame", data=grab_jpeg(1280 if big else 640, 55 if big else 45),
                              headers={**headers, "Content-Type": "image/jpeg"}, timeout=10)
                last_frame = now
            if status["recording"] and now - last_shot >= status["interval"]:
                requests.post(f"{server}/api/agent/screenshot", data=grab_jpeg(1600, 65),
                              headers={**headers, "Content-Type": "image/jpeg"}, timeout=20)
                last_shot = now
        except Exception as e:
            print("screen error:", e)
            time.sleep(5)
        time.sleep(1 if status["live"] else 2)
