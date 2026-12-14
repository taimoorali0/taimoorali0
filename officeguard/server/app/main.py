"""OfficeGuard API - multi-tenant (SaaS) laptop monitoring & control."""
from datetime import datetime, timedelta
from pathlib import Path
import os
import re
import secrets
from fastapi import FastAPI, Depends, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import OAuth2PasswordRequestForm
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel
from sqlalchemy import func
from sqlalchemy.orm import Session

from .db import Base, engine, get_db
from .models import Company, User, Device, Activity, Rule, Command, Alert, Screenshot
from .screens import router as screens_router, start_cleanup
from .auth import (hash_pw, verify_pw, make_token, current_user, current_device, require, device_query,
                   visible_device, audit, CAN_CONTROL, CAN_ADMIN)
from .admin import router as admin_router
from .security import PRODUCTION, SecurityHeaders, limiter, client_ip, sha256

Base.metadata.create_all(engine)
app = FastAPI(title="OfficeGuard API", docs_url=None if PRODUCTION else "/docs",
              redoc_url=None, openapi_url=None if PRODUCTION else "/openapi.json")
app.add_middleware(SecurityHeaders)
# Dashboard is served from the same origin; only allow extra origins if configured (e.g. a mobile app)
_origins = [o for o in os.getenv("CORS_ORIGINS", "").split(",") if o]
if _origins:
    app.add_middleware(CORSMiddleware, allow_origins=_origins, allow_methods=["*"], allow_headers=["*"])
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def check_password(p: str):
    if len(p) < 8 or p.isdigit() or p.isalpha():
        raise HTTPException(400, "Password must be at least 8 characters with letters and numbers")

app.include_router(screens_router)
app.include_router(admin_router)
start_cleanup()

PLANS = {"free": 5, "pro": 50, "enterprise": 10000}
ONLINE_WINDOW = timedelta(seconds=90)


# ---------- Schemas ----------
class SignupIn(BaseModel):
    company: str
    name: str
    email: str
    password: str


class EnrollIn(BaseModel):
    enroll_token: str
    hostname: str
    employee_name: str = ""
    os: str = "Windows"


class ActivityItem(BaseModel):
    started_at: datetime
    seconds: int
    app: str
    title: str = ""
    domain: str = ""
    idle: bool = False


class HeartbeatIn(BaseModel):
    current_app: str = ""
    current_title: str = ""
    idle_seconds: int = 0
    activities: list[ActivityItem] = []
    alerts: list[str] = []
    done_commands: list[int] = []


class RuleIn(BaseModel):
    kind: str
    value: str
    device_id: int | None = None


class CommandIn(BaseModel):
    action: str
    payload: str = ""


ACTIONS = {"lock", "restart", "shutdown", "logoff", "message"}


# ---------- Auth / tenants ----------
@app.post("/api/auth/signup")
def signup(data: SignupIn, req: Request, db: Session = Depends(get_db)):
    limiter.check("signup:" + client_ip(req), 5, 3600)
    if not EMAIL_RE.match(data.email) or not data.company.strip() or not data.name.strip():
        raise HTTPException(400, "Please enter a valid company, name and email")
    check_password(data.password)
    if db.query(User).filter_by(email=data.email.lower()).first():
        raise HTTPException(400, "Email already registered")
    company = Company(name=data.company.strip()[:200], plan="free", max_devices=PLANS["free"])
    db.add(company)
    db.flush()
    user = User(company_id=company.id, email=data.email.lower(), name=data.name,
                password_hash=hash_pw(data.password), role="owner")
    db.add(user)
    db.commit()
    return {"token": make_token(user)}


@app.post("/api/auth/login")
def login(req: Request, form: OAuth2PasswordRequestForm = Depends(), db: Session = Depends(get_db)):
    email = form.username.lower().strip()
    limiter.check("login-ip:" + client_ip(req), 20, 300)      # 20 tries / 5 min per IP
    limiter.check("login-user:" + email, 8, 900)               # 8 tries / 15 min per account
    user = db.query(User).filter_by(email=email).first()
    if not user or not verify_pw(form.password, user.password_hash):
        raise HTTPException(401, "Wrong email or password")
    return {"access_token": make_token(user), "token_type": "bearer"}


@app.get("/api/me")
def me(u: User = Depends(current_user)):
    c = u.company
    return {"id": u.id, "name": u.name, "email": u.email, "role": u.role, "team_id": u.team_id,
            "company": {"name": c.name, "plan": c.plan, "retention_days": c.retention_days, "max_devices": c.max_devices,
                        "enroll_token": c.enroll_token, "device_count": len(c.devices)}}


# ---------- Agent endpoints ----------
@app.post("/api/agent/enroll")
def enroll(data: EnrollIn, req: Request, db: Session = Depends(get_db)):
    limiter.check("enroll:" + client_ip(req), 30, 3600)
    company = db.query(Company).filter_by(enroll_token=data.enroll_token).first()
    if not company:
        raise HTTPException(401, "Invalid enrollment token")
    existing = db.query(Device).filter_by(company_id=company.id, hostname=data.hostname).first()
    key = secrets.token_urlsafe(32)  # only the hash is stored; re-enrolling issues a new key
    if existing:
        existing.agent_key_hash = sha256(key)
        db.commit()
        return {"agent_key": key, "device_id": existing.id}
    if len(company.devices) >= company.max_devices:
        raise HTTPException(402, "Device limit reached for plan - upgrade")
    dev = Device(company_id=company.id, hostname=data.hostname[:200], agent_key_hash=sha256(key),
                 employee_name=data.employee_name[:200], os=data.os[:100])
    db.add(dev)
    db.commit()
    return {"agent_key": key, "device_id": dev.id}


@app.post("/api/agent/heartbeat")
def heartbeat(data: HeartbeatIn, dev: Device = Depends(current_device), db: Session = Depends(get_db)):
    dev.last_seen = datetime.utcnow()
    dev.current_app, dev.current_title, dev.idle_seconds = data.current_app, data.current_title[:500], data.idle_seconds
    for a in data.activities:
        db.add(Activity(company_id=dev.company_id, device_id=dev.id, **a.model_dump()))
    for msg in data.alerts:
        db.add(Alert(company_id=dev.company_id, device_id=dev.id, message=msg[:500]))
    if data.done_commands:
        db.query(Command).filter(Command.device_id == dev.id, Command.id.in_(data.done_commands)) \
            .update({"status": "done"}, synchronize_session=False)
    # policy for this device
    rules = db.query(Rule).filter(Rule.company_id == dev.company_id,
                                  (Rule.device_id.is_(None)) | (Rule.device_id == dev.id)).all()
    cmds = db.query(Command).filter_by(device_id=dev.id, status="pending").all()
    for c in cmds:
        c.status = "sent"
    db.commit()
    return {
        "blocked_sites": sorted({r.value for r in rules if r.kind == "site"}),
        "blocked_apps": sorted({r.value.lower() for r in rules if r.kind == "app"}),
        "commands": [{"id": c.id, "action": c.action, "payload": c.payload} for c in cmds],
    }


# ---------- Dashboard endpoints (scoped to the user's company) ----------
def own_device(db: Session, u: User, device_id: int) -> Device:
    return visible_device(db, u, device_id)


@app.get("/api/devices")
def devices(u: User = Depends(current_user), db: Session = Depends(get_db)):
    now = datetime.utcnow()
    out = []
    for d in device_query(db, u).order_by(Device.hostname):
        online = bool(d.last_seen and now - d.last_seen < ONLINE_WINDOW)
        out.append({"id": d.id, "hostname": d.hostname, "employee_name": d.employee_name, "os": d.os, "team_id": d.team_id,
                    "online": online, "last_seen": d.last_seen, "current_app": d.current_app,
                    "current_title": d.current_title, "idle_seconds": d.idle_seconds,
                    "recording_enabled": d.recording_enabled, "recording_interval": d.recording_interval})
    return out


@app.delete("/api/devices/{device_id}")
def remove_device(device_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    dev = own_device(db, u, device_id)
    audit(db, u, "Removed device", dev.hostname)
    for M in (Activity, Command, Alert, Rule, Screenshot):
        db.query(M).filter(M.device_id == dev.id).delete()
    db.delete(dev)
    db.commit()
    return {"ok": True}


@app.get("/api/devices/{device_id}/report")
def report(device_id: int, days: int = 1, u: User = Depends(current_user), db: Session = Depends(get_db)):
    dev = own_device(db, u, device_id)
    since = datetime.utcnow() - timedelta(days=days)
    q = db.query(Activity).filter(Activity.device_id == dev.id, Activity.started_at >= since)
    active = q.filter(Activity.idle.is_(False))
    apps = active.with_entities(Activity.app, func.sum(Activity.seconds)).group_by(Activity.app) \
        .order_by(func.sum(Activity.seconds).desc()).limit(15).all()
    sites = active.filter(Activity.domain != "").with_entities(Activity.domain, func.sum(Activity.seconds)) \
        .group_by(Activity.domain).order_by(func.sum(Activity.seconds).desc()).limit(15).all()
    total_active = active.with_entities(func.coalesce(func.sum(Activity.seconds), 0)).scalar()
    total_idle = q.filter(Activity.idle.is_(True)).with_entities(func.coalesce(func.sum(Activity.seconds), 0)).scalar()
    return {"active_seconds": total_active, "idle_seconds": total_idle,
            "apps": [{"name": a, "seconds": s} for a, s in apps],
            "sites": [{"name": a, "seconds": s} for a, s in sites]}


@app.post("/api/devices/{device_id}/commands")
def send_command(device_id: int, data: CommandIn, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_CONTROL)
    dev = own_device(db, u, device_id)
    if data.action not in ACTIONS:
        raise HTTPException(400, f"action must be one of {sorted(ACTIONS)}")
    audit(db, u, f"Sent {data.action}", dev.hostname + (f": {data.payload}" if data.payload else ""))
    c = Command(company_id=u.company_id, device_id=dev.id, action=data.action, payload=data.payload[:500])
    db.add(c)
    db.commit()
    return {"id": c.id, "status": c.status}


@app.get("/api/rules")
def list_rules(u: User = Depends(current_user), db: Session = Depends(get_db)):
    return [{"id": r.id, "kind": r.kind, "value": r.value, "device_id": r.device_id}
            for r in db.query(Rule).filter_by(company_id=u.company_id)]


@app.post("/api/rules")
def add_rule(data: RuleIn, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    if data.kind not in ("site", "app"):
        raise HTTPException(400, "kind must be site or app")
    if data.device_id:
        own_device(db, u, data.device_id)
    value = data.value.strip().lower().removeprefix("https://").removeprefix("http://").removeprefix("www.").strip("/")
    r = Rule(company_id=u.company_id, kind=data.kind, value=value, device_id=data.device_id)
    audit(db, u, f"Blocked {data.kind}", value)
    db.add(r)
    db.commit()
    return {"id": r.id}


@app.delete("/api/rules/{rule_id}")
def del_rule(rule_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    r = db.get(Rule, rule_id)
    if not r or r.company_id != u.company_id:
        raise HTTPException(404, "Rule not found")
    audit(db, u, f"Unblocked {r.kind}", r.value)
    db.delete(r)
    db.commit()
    return {"ok": True}


@app.get("/api/alerts")
def alerts(u: User = Depends(current_user), db: Session = Depends(get_db)):
    rows = db.query(Alert, Device.hostname).join(Device, Alert.device_id == Device.id) \
        .filter(Alert.device_id.in_([d.id for d in device_query(db, u)])).order_by(Alert.created_at.desc()).limit(100).all()
    return [{"id": a.id, "device": h, "message": a.message, "created_at": a.created_at} for a, h in rows]


# Serve the dashboard (web + mobile-responsive)
dash = Path(__file__).resolve().parents[2] / "dashboard"
if dash.exists():
    app.mount("/", StaticFiles(directory=dash, html=True), name="dashboard")
