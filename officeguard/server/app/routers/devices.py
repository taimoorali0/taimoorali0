"""Dashboard: devices, reports, remote commands, live view, recordings."""
import time
from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, HTTPException, Request, Response
from fastapi.responses import FileResponse
from sqlalchemy import func
from sqlalchemy.orm import Session

from ..core.config import CAN_ADMIN, CAN_CONTROL, settings
from ..core.db import get_db, utcnow
from ..core.deps import audit, current_user, device_query, require, visible_device
from ..models import AccessRequest, Activity, Alert, Command, Device, Rule, RuleState, Screenshot, User
from ..schemas import CommandIn, DevicePatch, RecordingIn
from ..services import live
from ..services.maintenance import delete_screenshot_files
from .org import check_team

router = APIRouter(prefix="/api", tags=["devices"])


def device_out(d: Device, now: datetime) -> dict:
    return {"id": d.id, "hostname": d.hostname, "employee_name": d.employee_name, "os": d.os,
            "team_id": d.team_id, "agent_version": d.agent_version,
            "online": bool(d.last_seen and now - d.last_seen < timedelta(seconds=settings.online_window_seconds)),
            "last_seen": d.last_seen, "current_app": d.current_app, "current_title": d.current_title,
            "idle_seconds": d.idle_seconds, "recording_enabled": d.recording_enabled,
            "recording_interval": d.recording_interval}


@router.get("/devices")
def list_devices(u: User = Depends(current_user), db: Session = Depends(get_db)):
    now = utcnow()
    return [device_out(d, now) for d in device_query(db, u).order_by(Device.employee_name, Device.hostname)]


@router.patch("/devices/{device_id}")
def patch_device(device_id: int, data: DevicePatch, request: Request, u: User = Depends(current_user),
                 db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    d = visible_device(db, u, device_id)
    if data.employee_name is not None:
        d.employee_name = data.employee_name.strip()
    if data.clear_team:
        d.team_id = None
    elif data.team_id:
        check_team(db, u, data.team_id)
        d.team_id = data.team_id
    audit(db, u, "Updated device", d.hostname, request)
    db.commit()
    return device_out(d, utcnow())


@router.delete("/devices/{device_id}")
def delete_device(device_id: int, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    d = visible_device(db, u, device_id)
    shots = db.query(Screenshot).filter_by(device_id=d.id).all()
    delete_screenshot_files(shots)
    for M in (RuleState, AccessRequest, Activity, Command, Alert, Screenshot):
        db.query(M).filter(M.device_id == d.id).delete(synchronize_session=False)
    for r in db.query(Rule).filter_by(device_id=d.id):  # device-only rules and their states
        db.query(RuleState).filter_by(rule_id=r.id).delete(synchronize_session=False)
        db.query(AccessRequest).filter_by(rule_id=r.id).delete(synchronize_session=False)
        db.delete(r)
    live.drop(d.id)
    audit(db, u, "Removed device", d.hostname, request)
    db.delete(d)
    db.commit()
    return {"ok": True}


@router.get("/devices/{device_id}/report")
def report(device_id: int, days: int = 1, u: User = Depends(current_user), db: Session = Depends(get_db)):
    d = visible_device(db, u, device_id)
    days = max(1, min(days, 90))
    base = db.query(Activity).filter(Activity.device_id == d.id, Activity.started_at >= utcnow() - timedelta(days=days))
    active = base.filter(Activity.idle.is_(False))
    total = func.sum(Activity.seconds)
    apps = active.with_entities(Activity.app, total).group_by(Activity.app).order_by(total.desc()).limit(15).all()
    sites = active.filter(Activity.domain != "").with_entities(Activity.domain, total) \
        .group_by(Activity.domain).order_by(total.desc()).limit(15).all()
    return {"active_seconds": int(active.with_entities(func.coalesce(total, 0)).scalar() or 0),
            "idle_seconds": int(base.filter(Activity.idle.is_(True)).with_entities(func.coalesce(total, 0)).scalar() or 0),
            "apps": [{"name": a, "seconds": int(s)} for a, s in apps],
            "sites": [{"name": a, "seconds": int(s)} for a, s in sites]}


@router.post("/devices/{device_id}/commands")
def send_command(device_id: int, data: CommandIn, request: Request, u: User = Depends(current_user),
                 db: Session = Depends(get_db)):
    require(u, CAN_CONTROL)
    d = visible_device(db, u, device_id)
    if data.action == "message" and not data.payload.strip():
        raise HTTPException(400, "Message text is required")
    c = Command(company_id=u.company_id, device_id=d.id, action=data.action, payload=data.payload.strip(),
                created_by=u.name)
    db.add(c)
    audit(db, u, f"Sent {data.action}", d.hostname + (f": {c.payload}" if c.payload else ""), request)
    db.commit()
    return {"id": c.id, "status": c.status}


@router.get("/devices/{device_id}/commands")
def list_commands(device_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_CONTROL)
    d = visible_device(db, u, device_id)
    rows = db.query(Command).filter_by(device_id=d.id).order_by(Command.id.desc()).limit(20).all()
    return [{"id": c.id, "action": c.action, "status": c.status, "created_by": c.created_by,
             "created_at": c.created_at} for c in rows]


# ---------------- live screen ----------------
@router.post("/devices/{device_id}/live")
def live_start(device_id: int, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    """Start / keep alive the full-size live view. The dashboard pings this every few seconds."""
    require(u, CAN_CONTROL)
    d = visible_device(db, u, device_id)
    now = utcnow()
    if not (d.live_hq_until and d.live_hq_until > now):
        audit(db, u, "Started live screen view", d.hostname, request)
    d.live_until = d.live_hq_until = now + timedelta(seconds=settings.live_seconds)
    db.commit()
    return {"ok": True}


@router.delete("/devices/{device_id}/live")
def live_stop(device_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_CONTROL)
    d = visible_device(db, u, device_id)
    d.live_hq_until = None
    db.commit()
    return {"ok": True}


@router.get("/devices/{device_id}/live.jpg")
def live_jpg(device_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_CONTROL)
    d = visible_device(db, u, device_id)
    f = live.get(d.id)
    if not f:
        raise HTTPException(404, "No live frame yet")
    return Response(f[1], media_type="image/jpeg", headers={"X-Frame-Age": f"{time.time() - f[0]:.1f}"})


_wall_sessions: dict[int, datetime] = {}  # user id -> last wall keep-alive (audit once per session)


@router.post("/live/wall")
def live_wall(request: Request, team_id: int | None = None, u: User = Depends(current_user),
              db: Session = Depends(get_db)):
    """Start / keep alive the all-screens wall (small frames every ~3s) for online devices."""
    require(u, CAN_CONTROL)
    now = utcnow()
    q = device_query(db, u).filter(Device.last_seen > now - timedelta(seconds=settings.online_window_seconds))
    if team_id:
        q = q.filter(Device.team_id == team_id)
    devs = q.order_by(Device.employee_name, Device.hostname).all()
    last = _wall_sessions.get(u.id)
    if devs and (last is None or (now - last).total_seconds() > settings.live_seconds):
        audit(db, u, "Opened live wall", f"{len(devs)} devices", request)
    _wall_sessions[u.id] = now
    for d in devs:
        d.live_until = now + timedelta(seconds=settings.live_seconds)
    db.commit()
    return {"device_ids": [d.id for d in devs]}


# ---------------- recordings ----------------
@router.put("/devices/{device_id}/recording")
def set_recording(device_id: int, data: RecordingIn, request: Request, u: User = Depends(current_user),
                  db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    d = visible_device(db, u, device_id)
    d.recording_enabled, d.recording_interval = data.enabled, data.interval
    audit(db, u, "Recording " + ("on" if data.enabled else "off"), f"{d.hostname} every {data.interval}s", request)
    db.commit()
    return {"enabled": d.recording_enabled, "interval": d.recording_interval}


@router.get("/devices/{device_id}/screenshots")
def list_screenshots(device_id: int, date: str | None = None, tz_offset: int = 0,
                     u: User = Depends(current_user), db: Session = Depends(get_db)):
    """date = local day (YYYY-MM-DD); tz_offset = browser minutes east of UTC."""
    require(u, CAN_CONTROL)
    d = visible_device(db, u, device_id)
    try:
        day = datetime.strptime(date, "%Y-%m-%d") if date else (utcnow() + timedelta(minutes=tz_offset)).replace(
            hour=0, minute=0, second=0, microsecond=0)
    except ValueError:
        raise HTTPException(400, "date must be YYYY-MM-DD")
    start = day - timedelta(minutes=tz_offset)
    rows = db.query(Screenshot).filter(Screenshot.device_id == d.id, Screenshot.taken_at >= start,
                                       Screenshot.taken_at < start + timedelta(days=1)) \
        .order_by(Screenshot.taken_at).all()
    return [{"id": s.id, "taken_at": s.taken_at} for s in rows]


@router.get("/screenshots/{shot_id}.jpg")
def get_screenshot(shot_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_CONTROL)
    s = db.get(Screenshot, shot_id)
    if not s or s.company_id != u.company_id:
        raise HTTPException(404, "Not found")
    visible_device(db, u, s.device_id)  # team scoping
    path = settings.data_dir.joinpath(s.path).resolve()
    if not path.is_relative_to(settings.data_dir) or not path.exists():
        raise HTTPException(404, "Not found")
    return FileResponse(path, media_type="image/jpeg", headers={"Cache-Control": "private, max-age=86400"})
