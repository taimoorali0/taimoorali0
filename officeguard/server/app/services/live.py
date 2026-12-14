"""Latest live-screen frame per device, kept in memory (single server process)."""
import threading
import time

_frames: dict[int, tuple[float, bytes]] = {}
_lock = threading.Lock()
MAX_AGE = 15


def put(device_id: int, jpeg: bytes):
    with _lock:
        _frames[device_id] = (time.time(), jpeg)


def get(device_id: int) -> tuple[float, bytes] | None:
    with _lock:
        f = _frames.get(device_id)
    if not f or time.time() - f[0] > MAX_AGE:
        return None
    return f


def drop(device_id: int):
    with _lock:
        _frames.pop(device_id, None)


def purge_stale():
    now = time.time()
    with _lock:
        for k in [k for k, (t, _) in _frames.items() if now - t > MAX_AGE * 4]:
            del _frames[k]
