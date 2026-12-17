"""Endpoints used by the Windows agent (authenticated by X-Agent-Key)."""
from datetime import timedelta
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.orm import Session

from ..core.config import settings
from ..core.db import get_db, utcnow
from ..core.deps import current_device
from ..core.security import client_ip, limiter, new_secret, sha256
from ..models import Alert, Command, Company, Device, Screenshot, Activity
from ..schemas import EnrollIn, HeartbeatIn, TokenCheckIn
from ..services import live, restrictions

router = APIRouter(prefix="/api/agent", tags=["agent"])


@router.post("/check-token")
def check_token(data: TokenCheckIn, request: Request, db: Session = Depends(get_db)):
    """Used by the installer to tell the person straight away if the address and token are right."""
    limiter.check("check:" + client_ip(request), 30, 3600)
    company = db.query(Company).filter_by(enroll_token=data.enroll_token.strip()).first()
    if not company:
        raise HTTPException(401, "Invalid enrollment token")
    used = db.query(Device).filter_by(company_id=company.id).count()
    return {"ok": True, "company": company.name, "devices": used, "max_devices": company.max_devices}


@router.post("/enroll")
def enroll(data: EnrollIn, request: Request, db: Session = Depends(get_db)):
    limiter.check("enroll:" + client_ip(request), 30, 3600)
    company = db.query(Company).filter_by(enroll_token=data.enroll_token.strip()).first()
    if not company:
        raise HTTPException(401, "Invalid enrollment token")
    key = new_secret(32)  # only its hash is stored
    dev = db.query(Device).filter_by(company_id=company.id, hostname=data.hostname).first()
    if dev:
        dev.agent_key_hash = sha256(key)  # re-install: rotate key, keep history
    else:
        if db.query(Device).filter_by(company_id=company.id).count() >= company.max_devices:
            raise HTTPException(402, "Device limit reached for your plan")
        dev = Device(company_id=company.id, hostname=data.hostname, agent_key_hash=sha256(key))
        db.add(dev)
    dev.employee_name = dev.employee_name or data.employee_name
    dev.os, dev.agent_version = data.os, data.agent_version
    db.commit()
    return {"agent_key": key, "device_id": dev.id}


@router.post("/heartbeat")
def heartbeat(data: HeartbeatIn, dev: Device = Depends(current_device), db: Session = Depends(get_db)):
    now = utcnow()
    dev.last_seen = now
    dev.current_app, dev.current_title = data.current_app, data.current_title[:500]
    dev.idle_seconds = data.idle_seconds
    if data.agent_version:
        dev.agent_version = data.agent_version
    db.bulk_save_objects([Activity(company_id=dev.company_id, device_id=dev.id, started_at=a.started_at,
                                   seconds=a.seconds, app=a.app[:300], title=a.title[:500],
                                   domain=a.domain[:300], idle=a.idle) for a in data.activities])
    for msg in dict.fromkeys(data.alerts):  # de-duplicate
        db.add(Alert(company_id=dev.company_id, device_id=dev.id, message=msg[:500], level="warning"))
    if data.done_commands:
        db.query(Command).filter(Command.device_id == dev.id, Command.id.in_(data.done_commands)) \
            .update({"status": "done"}, synchronize_session=False)
    rules = {r.id: r for r in restrictions.device_rules(db, dev)}  # only rules that apply to this device
    for v in data.violations:
        if v.rule_id in rules:
            restrictions.record_violation(db, dev, rules[v.rule_id], now)
    for a in data.access_requests:
        if a.rule_id in rules:
            restrictions.add_request(db, dev, rules[a.rule_id], a.reason)
    db.flush()
    policy = restrictions.policy_for(db, dev, now)
    notices = restrictions.take_notices(db, dev)
    fresh = now - timedelta(minutes=settings.command_ttl_minutes)
    cmds = db.query(Command).filter(Command.device_id == dev.id, Command.status == "pending",
                                    Command.created_at >= fresh).order_by(Command.id).all()
    for c in cmds:
        c.status = "sent"
    db.commit()
    return {
        **policy,  # blocked_sites, blocked_apps, restrictions
        "commands": [{"id": c.id, "action": c.action, "payload": c.payload} for c in cmds],
        "notices": notices,
        "server_time": now.isoformat(),
    }


@router.get("/screen-status")
def screen_status(dev: Device = Depends(current_device)):
    now = utcnow()
    return {"live": bool(dev.live_until and dev.live_until > now),
            "hq": bool(dev.live_hq_until and dev.live_hq_until > now),
            "recording": dev.recording_enabled, "interval": dev.recording_interval}


async def _jpeg(request: Request) -> bytes:
    body = await request.body()
    if len(body) > settings.max_upload_bytes or not body.startswith(b"\xff\xd8"):
        raise HTTPException(400, "Expected a JPEG image under the size limit")
    return body


@router.post("/live-frame")
async def live_frame(request: Request, dev: Device = Depends(current_device)):
    live.put(dev.id, await _jpeg(request))
    return {"ok": True}


@router.post("/screenshot")
async def screenshot(request: Request, dev: Device = Depends(current_device), db: Session = Depends(get_db)):
    img = await _jpeg(request)
    if not dev.recording_enabled:
        raise HTTPException(403, "Recording is disabled for this device")
    ts = utcnow()
    folder = settings.data_dir / str(dev.company_id) / str(dev.id) / ts.strftime("%Y-%m-%d")
    folder.mkdir(parents=True, exist_ok=True)
    f: Path = folder / ts.strftime("%H%M%S_%f.jpg")
    f.write_bytes(img)
    db.add(Screenshot(company_id=dev.company_id, device_id=dev.id, taken_at=ts, path=str(f.relative_to(settings.data_dir))))
    db.commit()
    return {"ok": True}
