"""Request dependencies: who is calling, what may they see, audit trail."""
from fastapi import Depends, Header, HTTPException, Request
from fastapi.security import OAuth2PasswordBearer
from sqlalchemy.orm import Session

from ..models import AuditLog, Device, User
from .db import get_db
from .security import client_ip, decode_token, sha256

oauth2 = OAuth2PasswordBearer(tokenUrl="/api/auth/login")


def current_user(request: Request, token: str = Depends(oauth2), db: Session = Depends(get_db)) -> User:
    uid, ver = decode_token(token)
    user = db.get(User, uid)
    if not user or user.token_version != ver:
        raise HTTPException(401, "Session expired, please sign in again")
    request.state.user = user
    return user


def current_device(x_agent_key: str = Header(..., max_length=100), db: Session = Depends(get_db)) -> Device:
    dev = db.query(Device).filter_by(agent_key_hash=sha256(x_agent_key)).first()
    if not dev:
        raise HTTPException(401, "Unknown agent")
    return dev


def require(u: User, allowed: frozenset):
    if u.role not in allowed:
        raise HTTPException(403, "Your role does not allow this")


def device_query(db: Session, u: User):
    """Devices this user may see: managers/viewers with a team only see that team."""
    q = db.query(Device).filter(Device.company_id == u.company_id)
    if u.role in ("manager", "viewer") and u.team_id:
        q = q.filter(Device.team_id == u.team_id)
    return q


def visible_device(db: Session, u: User, device_id: int) -> Device:
    d = device_query(db, u).filter(Device.id == device_id).first()
    if not d:
        raise HTTPException(404, "Device not found")
    return d


def audit(db: Session, u: User, action: str, target: str = "", request: Request | None = None):
    db.add(AuditLog(company_id=u.company_id, user_name=u.name, action=action[:100], target=target[:300],
                    ip=client_ip(request) if request else ""))
