"""Organisation management: users & roles, teams, overview analytics, audit log, settings."""
import secrets
from collections import defaultdict
from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel
from sqlalchemy import func
from sqlalchemy.orm import Session

from .auth import current_user, hash_pw, require, device_query, visible_device, audit, ROLES, CAN_ADMIN
from .db import get_db
from .models import User, Team, Device, Activity, AuditLog, Alert

router = APIRouter(prefix="/api")

# Built-in productivity classification (company can override later)
UNPRODUCTIVE = {"youtube.com", "facebook.com", "instagram.com", "tiktok.com", "netflix.com", "x.com",
                "twitter.com", "reddit.com", "twitch.tv", "steam.exe", "spotify.exe", "epicgameslauncher.exe"}
NEUTRAL = {"explorer.exe", "unknown", "lockapp.exe", "searchhost.exe", "web.whatsapp.com", "whatsapp.exe"}


def classify(app: str, domain: str) -> str:
    key = (domain or app or "").lower()
    if key in UNPRODUCTIVE or app.lower() in UNPRODUCTIVE:
        return "unproductive"
    if key in NEUTRAL:
        return "neutral"
    return "productive"


# ---------- Users & roles ----------
class InviteIn(BaseModel):
    name: str
    email: str
    role: str = "viewer"
    team_id: int | None = None


class UserPatch(BaseModel):
    role: str | None = None
    team_id: int | None = None
    clear_team: bool = False


def _user_out(x: User):
    return {"id": x.id, "name": x.name, "email": x.email, "role": x.role, "team_id": x.team_id}


@router.get("/users")
def users(u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    return [_user_out(x) for x in db.query(User).filter_by(company_id=u.company_id).order_by(User.name)]


def _check_team(db, u, team_id):
    if team_id and not db.query(Team).filter_by(id=team_id, company_id=u.company_id).first():
        raise HTTPException(400, "Unknown team")


@router.post("/users")
def invite(data: InviteIn, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    if data.role not in ROLES or (data.role == "owner" and u.role != "owner"):
        raise HTTPException(400, "Invalid role")
    if db.query(User).filter_by(email=data.email.lower()).first():
        raise HTTPException(400, "Email already registered")
    _check_team(db, u, data.team_id)
    temp = secrets.token_urlsafe(9) + "7"
    x = User(company_id=u.company_id, name=data.name, email=data.email.lower(), role=data.role,
             team_id=data.team_id, password_hash=hash_pw(temp))
    db.add(x)
    audit(db, u, f"Invited {data.role}", data.email)
    db.commit()
    # TODO: send by email; for now show once to the admin
    return {**_user_out(x), "temp_password": temp}


@router.patch("/users/{user_id}")
def update_user(user_id: int, data: UserPatch, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    x = db.query(User).filter_by(id=user_id, company_id=u.company_id).first()
    if not x:
        raise HTTPException(404)
    if x.role == "owner" and u.role != "owner":
        raise HTTPException(403, "Only an owner can change an owner")
    if data.role:
        if data.role not in ROLES or (data.role == "owner" and u.role != "owner"):
            raise HTTPException(400, "Invalid role")
        if x.id == u.id and data.role != u.role:
            raise HTTPException(400, "You cannot change your own role")
        if x.role != data.role:
            x.token_version += 1  # force re-login with new permissions
        x.role = data.role
    if data.clear_team:
        x.team_id = None
    elif data.team_id:
        _check_team(db, u, data.team_id)
        x.team_id = data.team_id
    audit(db, u, "Updated user", f"{x.email} → {x.role}")
    db.commit()
    return _user_out(x)


@router.delete("/users/{user_id}")
def delete_user(user_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    x = db.query(User).filter_by(id=user_id, company_id=u.company_id).first()
    if not x or x.id == u.id:
        raise HTTPException(400, "Cannot remove this user")
    if x.role == "owner" and u.role != "owner":
        raise HTTPException(403, "Only an owner can remove an owner")
    audit(db, u, "Removed user", x.email)
    db.delete(x)
    db.commit()
    return {"ok": True}


# ---------- Teams ----------
class TeamIn(BaseModel):
    name: str


@router.get("/teams")
def teams(u: User = Depends(current_user), db: Session = Depends(get_db)):
    rows = db.query(Team).filter_by(company_id=u.company_id).order_by(Team.name).all()
    counts = dict(db.query(Device.team_id, func.count()).filter(Device.company_id == u.company_id)
                  .group_by(Device.team_id).all())
    return [{"id": t.id, "name": t.name, "devices": counts.get(t.id, 0)} for t in rows]


@router.post("/teams")
def add_team(data: TeamIn, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    t = Team(company_id=u.company_id, name=data.name.strip()[:100])
    db.add(t)
    audit(db, u, "Created team", t.name)
    db.commit()
    return {"id": t.id, "name": t.name}


@router.delete("/teams/{team_id}")
def del_team(team_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    t = db.query(Team).filter_by(id=team_id, company_id=u.company_id).first()
    if not t:
        raise HTTPException(404)
    db.query(Device).filter_by(team_id=t.id).update({"team_id": None})
    db.query(User).filter_by(team_id=t.id).update({"team_id": None})
    audit(db, u, "Deleted team", t.name)
    db.delete(t)
    db.commit()
    return {"ok": True}


class DevicePatch(BaseModel):
    employee_name: str | None = None
    team_id: int | None = None
    clear_team: bool = False


@router.patch("/devices/{device_id}")
def patch_device(device_id: int, data: DevicePatch, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    d = visible_device(db, u, device_id)
    if data.employee_name is not None:
        d.employee_name = data.employee_name[:200]
    if data.clear_team:
        d.team_id = None
    elif data.team_id:
        _check_team(db, u, data.team_id)
        d.team_id = data.team_id
    audit(db, u, "Updated device", d.hostname)
    db.commit()
    return {"ok": True}


# ---------- Overview analytics ----------
@router.get("/overview")
def overview(days: int = 1, tz_offset: int = 0, u: User = Depends(current_user), db: Session = Depends(get_db)):
    """tz_offset = minutes east of UTC (browser), so the hourly chart uses local hours."""
    days = max(1, min(days, 31))
    devs = device_query(db, u).all()
    ids = [d.id for d in devs]
    now = datetime.utcnow()
    since = now - timedelta(days=days)
    online = sum(1 for d in devs if d.last_seen and now - d.last_seen < timedelta(seconds=90))
    rows = db.query(Activity).filter(Activity.device_id.in_(ids or [-1]), Activity.started_at >= since).all() if ids else []

    hourly = [0] * 24
    by_cat = defaultdict(int)
    apps, sites, per_dev = defaultdict(int), defaultdict(int), defaultdict(lambda: defaultdict(int))
    idle_total = 0
    for a in rows:
        if a.idle:
            idle_total += a.seconds
            continue
        hourly[(a.started_at + timedelta(minutes=tz_offset)).hour] += a.seconds
        cat = classify(a.app, a.domain)
        by_cat[cat] += a.seconds
        per_dev[a.device_id][cat] += a.seconds
        apps[a.app] += a.seconds
        if a.domain:
            sites[a.domain] += a.seconds
    active = sum(by_cat.values())
    score = round(100 * by_cat["productive"] / max(1, by_cat["productive"] + by_cat["unproductive"])) if active else None
    names = {d.id: (d.employee_name or d.hostname) for d in devs}
    people = []
    for did, c in per_dev.items():
        tot = sum(c.values())
        p, un = c["productive"], c["unproductive"]
        people.append({"device_id": did, "name": names.get(did, "?"), "active_seconds": tot,
                       "score": round(100 * p / max(1, p + un))})
    people.sort(key=lambda x: -x["active_seconds"])
    top = lambda d: [{"name": k, "seconds": v, "category": classify(k, k)} for k, v in sorted(d.items(), key=lambda x: -x[1])[:8]]
    alerts_today = db.query(func.count(Alert.id)).filter(Alert.device_id.in_(ids or [-1]),
                                                        Alert.created_at >= now - timedelta(days=1)).scalar()
    return {"devices": len(devs), "online": online, "active_seconds": active, "idle_seconds": idle_total,
            "productivity": score, "categories": dict(by_cat), "hourly": hourly,
            "top_apps": top(apps), "top_sites": top(sites), "people": people[:10], "alerts_24h": alerts_today}


# ---------- Audit log & settings ----------
@router.get("/audit")
def audit_log(u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    rows = db.query(AuditLog).filter_by(company_id=u.company_id).order_by(AuditLog.created_at.desc()).limit(200)
    return [{"user": r.user_name, "action": r.action, "target": r.target, "created_at": r.created_at} for r in rows]


class SettingsIn(BaseModel):
    name: str | None = None
    retention_days: int | None = None


@router.patch("/company")
def company_settings(data: SettingsIn, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    c = u.company
    if data.name:
        c.name = data.name[:200]
    if data.retention_days:
        c.retention_days = max(1, min(data.retention_days, 365))
    audit(db, u, "Updated settings", f"retention {c.retention_days}d")
    db.commit()
    return {"name": c.name, "retention_days": c.retention_days}


class PasswordIn(BaseModel):
    current: str
    new: str


@router.post("/me/password")
def change_password(data: PasswordIn, req: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    from .auth import verify_pw
    from .security import limiter
    limiter.check(f"pw:{u.id}", 10, 900)
    if not verify_pw(data.current, u.password_hash):
        raise HTTPException(400, "Current password is wrong")
    from .main import check_password
    from .auth import make_token
    check_password(data.new)
    u.password_hash = hash_pw(data.new)
    u.token_version += 1  # sign out every other session
    db.commit()
    return {"ok": True, "token": make_token(u)}
