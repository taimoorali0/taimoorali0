"""Live screen view + screen recording (screenshot timeline)."""
import os
import threading
import time
from datetime import datetime, timedelta
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, Request, Response
from fastapi.responses import FileResponse
from pydantic import BaseModel
from sqlalchemy.orm import Session

from .auth import current_device, current_user, visible_device, device_query, require, audit, CAN_CONTROL, CAN_ADMIN
from .db import get_db, SessionLocal
from .models import Device, Screenshot, User, Company

router = APIRouter()
DATA = Path(os.getenv("DATA_DIR", "./data")).resolve()
MAX_IMG = 3 * 1024 * 1024
LIVE_SECONDS = 20  # dashboard must keep pinging to keep live view on
_live_frames: dict[int, tuple[float, bytes]] = {}  # device_id -> (time, jpeg) in memory


def own(db, u, device_id) -> Device:
    return visible_device(db, u, device_id)


async def read_jpeg(req: Request) -> bytes:
    body = await req.body()
    if len(body) > MAX_IMG or not body.startswith(b"\xff\xd8"):
        raise HTTPException(400, "Expected JPEG under 3MB")
    return body


# ----- agent side -----
@router.get("/api/agent/screen-status")
def screen_status(dev: Device = Depends(current_device)):
    now = datetime.utcnow()
    live = bool(dev.live_until and dev.live_until > now)
    hq = bool(dev.live_hq_until and dev.live_hq_until > now)
    return {"live": live, "hq": hq, "recording": dev.recording_enabled, "interval": dev.recording_interval}


@router.post("/api/agent/live-frame")
async def live_frame(req: Request, dev: Device = Depends(current_device)):
    _live_frames[dev.id] = (time.time(), await read_jpeg(req))
    return {"ok": True}


@router.post("/api/agent/screenshot")
async def upload_shot(req: Request, dev: Device = Depends(current_device), db: Session = Depends(get_db)):
    img = await read_jpeg(req)
    if not dev.recording_enabled:
        raise HTTPException(403, "Recording disabled")
    ts = datetime.utcnow()
    folder = DATA / str(dev.company_id) / str(dev.id) / ts.strftime("%Y-%m-%d")
    folder.mkdir(parents=True, exist_ok=True)
    f = folder / ts.strftime("%H%M%S_%f.jpg")
    f.write_bytes(img)
    db.add(Screenshot(company_id=dev.company_id, device_id=dev.id, taken_at=ts, path=str(f)))
    db.commit()
    return {"ok": True}


# ----- dashboard side -----
@router.post("/api/devices/{device_id}/live")
def live_ping(device_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    """Start / keep alive live view. Call every few seconds while watching."""
    require(u, CAN_CONTROL)
    d = own(db, u, device_id)
    if not (d.live_until and d.live_until > datetime.utcnow()):
        audit(db, u, "Started live screen view", d.hostname)
    d.live_until = d.live_hq_until = datetime.utcnow() + timedelta(seconds=LIVE_SECONDS)
    db.commit()
    return {"ok": True}


@router.post("/api/live/wall")
def live_wall(team_id: int | None = None, u: User = Depends(current_user), db: Session = Depends(get_db)):
    """Start / keep alive the all-screens wall (small frames, every ~3s) for online devices."""
    require(u, CAN_CONTROL)
    now = datetime.utcnow()
    q = device_query(db, u).filter(Device.last_seen > now - timedelta(seconds=90))
    if team_id:
        q = q.filter(Device.team_id == team_id)
    devs = q.all()
    if devs and not any(d.live_until and d.live_until > now for d in devs):
        audit(db, u, "Opened live wall", f"{len(devs)} devices")
    for d in devs:
        d.live_until = now + timedelta(seconds=LIVE_SECONDS)
    db.commit()
    return {"device_ids": [d.id for d in devs]}


@router.delete("/api/devices/{device_id}/live")
def live_stop(device_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    d = own(db, u, device_id)
    d.live_hq_until = None
    db.commit()
    _live_frames.pop(d.id, None)
    return {"ok": True}


@router.get("/api/devices/{device_id}/live.jpg")
def live_jpg(device_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_CONTROL)
    d = own(db, u, device_id)
    fr = _live_frames.get(d.id)
    if not fr or time.time() - fr[0] > 15:
        raise HTTPException(404, "No live frame yet")
    return Response(fr[1], media_type="image/jpeg", headers={"Cache-Control": "no-store",
                                                             "X-Frame-Age": f"{time.time()-fr[0]:.1f}"})


class RecordingIn(BaseModel):
    enabled: bool
    interval: int = 60


@router.put("/api/devices/{device_id}/recording")
def set_recording(device_id: int, data: RecordingIn, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    d = own(db, u, device_id)
    audit(db, u, "Recording " + ("on" if data.enabled else "off"), d.hostname)
    d.recording_enabled, d.recording_interval = data.enabled, max(5, min(data.interval, 3600))
    db.commit()
    return {"enabled": d.recording_enabled, "interval": d.recording_interval}


@router.get("/api/devices/{device_id}/screenshots")
def list_shots(device_id: int, date: str | None = None, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_CONTROL)
    d = own(db, u, device_id)
    day = datetime.strptime(date, "%Y-%m-%d") if date else datetime.utcnow().replace(hour=0, minute=0, second=0, microsecond=0)
    rows = db.query(Screenshot).filter(Screenshot.device_id == d.id, Screenshot.taken_at >= day,
                                       Screenshot.taken_at < day + timedelta(days=1)).order_by(Screenshot.taken_at).all()
    return [{"id": s.id, "taken_at": s.taken_at} for s in rows]


@router.get("/api/screenshots/{shot_id}.jpg")
def get_shot(shot_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_CONTROL)
    s = db.get(Screenshot, shot_id)
    if not s or s.company_id != u.company_id or not Path(s.path).exists():
        raise HTTPException(404)
    own(db, u, s.device_id)  # team scoping for managers
    return FileResponse(s.path, media_type="image/jpeg")


# ----- retention: delete old screenshots hourly -----
def cleanup_once():
    db = SessionLocal()
    try:
        for c in db.query(Company).all():
            cutoff = datetime.utcnow() - timedelta(days=c.retention_days)
            old = db.query(Screenshot).filter(Screenshot.company_id == c.id, Screenshot.taken_at < cutoff).all()
            for s in old:
                Path(s.path).unlink(missing_ok=True)
                db.delete(s)
        db.commit()
    finally:
        db.close()


def start_cleanup():
    def loop():
        while True:
            try:
                cleanup_once()
            except Exception as e:
                print("cleanup error", e)
            time.sleep(3600)
    threading.Thread(target=loop, daemon=True).start()
