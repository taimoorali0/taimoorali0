import os
from datetime import datetime, timedelta
from fastapi import Depends, HTTPException, Header
from fastapi.security import OAuth2PasswordBearer
from jose import jwt, JWTError
from passlib.context import CryptContext
from sqlalchemy.orm import Session
from .db import get_db
from .models import User, Device, AuditLog

SECRET = os.getenv("JWT_SECRET", "change-me-in-production")
pwd = CryptContext(schemes=["bcrypt"], deprecated="auto")
oauth2 = OAuth2PasswordBearer(tokenUrl="/api/auth/login")


def hash_pw(p: str) -> str:
    return pwd.hash(p)


def verify_pw(p: str, h: str) -> bool:
    return pwd.verify(p, h)


def make_token(user_id: int) -> str:
    exp = datetime.utcnow() + timedelta(days=7)
    return jwt.encode({"sub": str(user_id), "exp": exp}, SECRET, algorithm="HS256")


def current_user(token: str = Depends(oauth2), db: Session = Depends(get_db)) -> User:
    try:
        uid = int(jwt.decode(token, SECRET, algorithms=["HS256"])["sub"])
    except (JWTError, KeyError, ValueError):
        raise HTTPException(401, "Invalid token")
    user = db.get(User, uid)
    if not user:
        raise HTTPException(401, "User not found")
    return user


def current_device(x_agent_key: str = Header(...), db: Session = Depends(get_db)) -> Device:
    dev = db.query(Device).filter_by(agent_key=x_agent_key).first()
    if not dev:
        raise HTTPException(401, "Unknown agent")
    return dev


# ---------- Roles ----------
# owner   : everything, incl. billing & deleting company users
# admin   : everything except managing owners
# manager : only devices in their own team; can view, live, control
# viewer  : read-only reports for their team (or all, if no team)
ROLES = ("owner", "admin", "manager", "viewer")
CAN_CONTROL = {"owner", "admin", "manager"}
CAN_ADMIN = {"owner", "admin"}


def require(u: User, allowed: set[str]):
    if u.role not in allowed:
        raise HTTPException(403, "Your role does not allow this")


def device_query(db: Session, u: User):
    q = db.query(Device).filter(Device.company_id == u.company_id)
    if u.role in ("manager", "viewer") and u.team_id:
        q = q.filter(Device.team_id == u.team_id)
    return q


def visible_device(db: Session, u: User, device_id: int) -> Device:
    d = device_query(db, u).filter(Device.id == device_id).first()
    if not d:
        raise HTTPException(404, "Device not found")
    return d


def audit(db: Session, u: User, action: str, target: str = ""):
    db.add(AuditLog(company_id=u.company_id, user_name=u.name, action=action, target=target[:300]))
