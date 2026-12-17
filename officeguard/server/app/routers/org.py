"""Organisation: users & roles, teams, company settings, audit log."""
from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy import func
from sqlalchemy.orm import Session

from ..core.config import CAN_ADMIN
from ..core.db import get_db
from ..core.deps import audit, current_user, require
from ..core.security import hash_password, new_secret
from ..models import AuditLog, Device, Team, User
from ..schemas import CompanyPatch, InviteIn, TeamIn, UserPatch

router = APIRouter(prefix="/api", tags=["organisation"])


def check_team(db: Session, u: User, team_id: int | None):
    if team_id and not db.query(Team).filter_by(id=team_id, company_id=u.company_id).first():
        raise HTTPException(400, "Unknown team")


def user_out(x: User) -> dict:
    return {"id": x.id, "name": x.name, "email": x.email, "role": x.role, "team_id": x.team_id,
            "must_change_password": x.must_change_password, "created_at": x.created_at}


def _get_user(db: Session, u: User, user_id: int) -> User:
    x = db.query(User).filter_by(id=user_id, company_id=u.company_id).first()
    if not x:
        raise HTTPException(404, "User not found")
    return x


# ---------- users ----------
@router.get("/users")
def list_users(u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    return [user_out(x) for x in db.query(User).filter_by(company_id=u.company_id).order_by(User.name)]


@router.post("/users")
def invite_user(data: InviteIn, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    if data.role == "owner" and u.role != "owner":
        raise HTTPException(403, "Only an owner can add an owner")
    if db.query(User).filter_by(email=data.email).first():
        raise HTTPException(400, "Email already registered")
    check_team(db, u, data.team_id)
    temp = new_secret(9) + "7a"
    x = User(company_id=u.company_id, name=data.name.strip(), email=data.email, role=data.role,
             team_id=data.team_id, password_hash=hash_password(temp), must_change_password=True)
    db.add(x)
    audit(db, u, f"Invited {data.role}", data.email, request)
    db.commit()
    return {**user_out(x), "temp_password": temp}


@router.patch("/users/{user_id}")
def update_user(user_id: int, data: UserPatch, request: Request, u: User = Depends(current_user),
                db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    x = _get_user(db, u, user_id)
    if x.role == "owner" and u.role != "owner":
        raise HTTPException(403, "Only an owner can change an owner")
    if data.role and data.role != x.role:
        if data.role == "owner" and u.role != "owner":
            raise HTTPException(403, "Only an owner can make someone an owner")
        if x.id == u.id:
            raise HTTPException(400, "You cannot change your own role")
        x.role = data.role
        x.token_version += 1  # re-login with new permissions
    if data.clear_team:
        x.team_id = None
    elif data.team_id:
        check_team(db, u, data.team_id)
        x.team_id = data.team_id
    audit(db, u, "Updated user", f"{x.email} → {x.role}", request)
    db.commit()
    return user_out(x)


@router.post("/users/{user_id}/reset-password")
def reset_password(user_id: int, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    x = _get_user(db, u, user_id)
    if x.role == "owner" and u.role != "owner":
        raise HTTPException(403, "Only an owner can reset an owner")
    temp = new_secret(9) + "7a"
    x.password_hash, x.must_change_password = hash_password(temp), True
    x.token_version += 1
    audit(db, u, "Reset password", x.email, request)
    db.commit()
    return {"temp_password": temp}


@router.delete("/users/{user_id}")
def delete_user(user_id: int, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    x = _get_user(db, u, user_id)
    if x.id == u.id:
        raise HTTPException(400, "You cannot remove yourself")
    if x.role == "owner" and u.role != "owner":
        raise HTTPException(403, "Only an owner can remove an owner")
    audit(db, u, "Removed user", x.email, request)
    db.delete(x)
    db.commit()
    return {"ok": True}


# ---------- teams ----------
@router.get("/teams")
def list_teams(u: User = Depends(current_user), db: Session = Depends(get_db)):
    counts = dict(db.query(Device.team_id, func.count()).filter(Device.company_id == u.company_id)
                  .group_by(Device.team_id).all())
    return [{"id": t.id, "name": t.name, "devices": counts.get(t.id, 0)}
            for t in db.query(Team).filter_by(company_id=u.company_id).order_by(Team.name)]


@router.post("/teams")
def create_team(data: TeamIn, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    name = data.name.strip()
    if db.query(Team).filter_by(company_id=u.company_id, name=name).first():
        raise HTTPException(400, "A team with this name already exists")
    t = Team(company_id=u.company_id, name=name)
    db.add(t)
    audit(db, u, "Created team", name, request)
    db.commit()
    return {"id": t.id, "name": t.name}


@router.delete("/teams/{team_id}")
def delete_team(team_id: int, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    t = db.query(Team).filter_by(id=team_id, company_id=u.company_id).first()
    if not t:
        raise HTTPException(404, "Team not found")
    db.query(Device).filter_by(team_id=t.id).update({"team_id": None})
    db.query(User).filter_by(team_id=t.id).update({"team_id": None})
    audit(db, u, "Deleted team", t.name, request)
    db.delete(t)
    db.commit()
    return {"ok": True}


# ---------- company & audit ----------
@router.patch("/company")
def update_company(data: CompanyPatch, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    c = u.company
    if data.name:
        c.name = data.name.strip()
    if data.retention_days:
        c.retention_days = data.retention_days
    audit(db, u, "Updated settings", f"{c.name}, retention {c.retention_days}d", request)
    db.commit()
    return {"name": c.name, "retention_days": c.retention_days}


@router.post("/company/rotate-enroll-token")
def rotate_token(request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    """New installs need the new token; already-installed agents keep working."""
    require(u, CAN_ADMIN)
    u.company.enroll_token = new_secret(24)
    audit(db, u, "Rotated enrollment token", "", request)
    db.commit()
    return {"enroll_token": u.company.enroll_token}


@router.get("/audit")
def audit_log(limit: int = 200, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    rows = db.query(AuditLog).filter_by(company_id=u.company_id).order_by(AuditLog.id.desc()).limit(min(limit, 1000))
    return [{"user": r.user_name, "action": r.action, "target": r.target, "ip": r.ip, "created_at": r.created_at}
            for r in rows]
