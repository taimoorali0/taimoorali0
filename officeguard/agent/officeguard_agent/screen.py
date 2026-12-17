"""Screen capture for live view (small for the wall, large for single view) and recording."""
import io
import logging
import time

import mss
from PIL import Image

log = logging.getLogger("officeguard.screen")

LIVE_HQ = (1280, 55)     # width, JPEG quality - single full view, every 1s
LIVE_WALL = (640, 45)    # live wall tile, every 3s
RECORDING = (1600, 65)   # saved screenshots


def grab_jpeg(max_width: int = 1280, quality: int = 60) -> bytes:
    """All monitors combined into one JPEG, scaled to max_width."""
    with mss.mss() as sct:
        shot = sct.grab(sct.monitors[0])
    img = Image.frombytes("RGB", shot.size, shot.bgra, "raw", "BGRX")
    if img.width > max_width:
        img = img.resize((max_width, max(1, int(img.height * max_width / img.width))), Image.BILINEAR)
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=quality, optimize=True)
    return buf.getvalue()


class ScreenWorker:
    """Polls the server for live/recording status and uploads frames."""

    def __init__(self, client, indicator=None, grab=grab_jpeg, clock=time.time, sleep=time.sleep):
        self.client, self.indicator = client, indicator
        self.grab, self.clock, self.sleep = grab, clock, sleep
        self.status = {"live": False, "hq": False, "recording": False, "interval": 60}
        self.last_status = self.last_frame = self.last_shot = 0.0
        self.running = True

    def step(self):
        now = self.clock()
        if now - self.last_status >= (2 if self.status["live"] else 5):
            self.status = self.client.screen_status()
            self.last_status = now
        if self.indicator:
            self.indicator.set_live(self.status["live"])
        if self.status["live"]:
            hq = self.status.get("hq")
            if hq or now - self.last_frame >= 3:
                self.client.upload("live", self.grab(*(LIVE_HQ if hq else LIVE_WALL)))
                self.last_frame = now
        if self.status["recording"] and now - self.last_shot >= self.status["interval"]:
            self.client.upload("shot", self.grab(*RECORDING))
            self.last_shot = now

    def run(self):
        from .client import AuthError
        while self.running:
            try:
                self.step()
            except AuthError:
                log.error("server rejected agent key; screen worker paused")
                self.sleep(30)
            except Exception as e:
                log.warning("screen worker: %s", e)
                self.sleep(5)
            self.sleep(1 if self.status["live"] else 2)
