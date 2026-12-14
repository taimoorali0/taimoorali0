import os
from datetime import datetime, timedelta
from fastapi import Depends, HTTPException, Header
from fastapi.security import OAuth2PasswordBearer
from jose import jwt, JWTError
from passlib.context import CryptContext
from sqlalchemy.orm import Session
from .db import get_db
from .models import User, Device, AuditLog

from .security import PRODUCTION, sha256

SECRET = os.getenv("JWT_SECRET", "")
if not SECRET:
    if PRODUCTION:
        raise RuntimeError("JWT_SECRET must be set in production")
    SECRET = "dev-only-secret-do-not-use-in-production"
TOKEN_HOURS = int(os.getenv("TOKEN_HOURS", "24"))
pwd = CryptContext(schemes=["bcrypt"], deprecated="auto")
oauth2 = OAuth2PasswordBearer(tokenUrl="/api/auth/login")


def hash_pw(p: str) -> str:
    return pwd.hash(p)


def verify_pw(p: str, h: str) -> bool:
    return pwd.verify(p, h)


def make_token(user: User) -> str:
    exp = datetime.utcnow() + timedelta(hours=TOKEN_HOURS)
    return jwt.encode({"sub": str(user.id), "v": user.token_version, "exp": exp}, SECRET, algorithm="HS256")


def current_user(token: str = Depends(oauth2), db: Session = Depends(get_db)) -> User:
    try:
        claims = jwt.decode(token, SECRET, algorithms=["HS256"])
        uid, ver = int(claims["sub"]), int(claims.get("v", -1))
    except (JWTError, KeyError, ValueError):
        raise HTTPException(401, "Invalid token")
    user = db.get(User, uid)
    if not user or user.token_version != ver:
        raise HTTPException(401, "Session expired, please sign in again")
    return user


def current_device(x_agent_key: str = Header(...), db: Session = Depends(get_db)) -> Device:
    dev = db.query(Device).filter_by(agent_key_hash=sha256(x_agent_key)).first()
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
